import AppKit
import Foundation
import Security

enum SignedApp {
    static let bundleID = "local.foldbar.mac"
    static let teamID = "HQ537XMLJY"
    static let requirementText = "anchor apple generic and identifier \"\(bundleID)\" and certificate leaf[subject.OU] = \"\(teamID)\""

    /// Ad-hoc development builds fail this check, so a local build never replaces itself
    /// with the GitHub release.
    static var runningIsTrusted: Bool {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return false }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return false }
        return signatureOK(staticCode)
    }

    static func trusted(_ url: URL, version: String) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
              signatureOK(code) else { return false }
        let bundle = Bundle(url: url)
        return bundle?.bundleIdentifier == bundleID
            && bundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version
    }

    private static func signatureOK(_ code: SecStaticCode) -> Bool {
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(requirementText as CFString, [], &requirement) == errSecSuccess,
              let requirement,
              SecStaticCodeCheckValidity(code, [], requirement) == errSecSuccess else { return false }
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &information) == errSecSuccess,
              let info = information as? [String: Any] else { return false }
        let flags = (info[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value
            ?? (info[kSecCodeInfoFlags as String] as? UInt32)
            ?? 0
        return (flags & SecCodeSignatureFlags.runtime.rawValue) != 0
    }
}

enum UpdateInstall {
    static func unarchive(_ zip: URL) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("foldbar-update-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        task.arguments = ["-x", "-k", zip.path, root.path]
        try task.run()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { throw UpdateFailure.archive }
        let app = root.appendingPathComponent("FoldBar.app")
        guard FileManager.default.fileExists(atPath: app.path) else { throw UpdateFailure.archive }
        stripQuarantine(app)
        return app
    }

    static func swapIn(_ staged: URL) throws {
        let current = Bundle.main.bundleURL.standardizedFileURL
        if current.path.contains("/AppTranslocation/") { throw UpdateFailure.translocated }
        let parent = current.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parent.path) else { throw UpdateFailure.unwritable }
        let backup = parent.appendingPathComponent(".FoldBar.previous.app")
        if FileManager.default.fileExists(atPath: backup.path) {
            try FileManager.default.removeItem(at: backup)
        }
        try FileManager.default.moveItem(at: current, to: backup)
        do {
            try FileManager.default.moveItem(at: staged, to: current)
        } catch {
            try? FileManager.default.moveItem(at: backup, to: current)
            throw error
        }
        relaunch(app: current, backup: backup)
    }

    static func removePrevious() {
        let backup = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(".FoldBar.previous.app")
        guard FileManager.default.fileExists(atPath: backup.path) else { return }
        try? FileManager.default.removeItem(at: backup)
    }

    private static func relaunch(app: URL, backup: URL) {
        let script = FileManager.default.temporaryDirectory.appendingPathComponent("foldbar-relaunch-\(ProcessInfo.processInfo.processIdentifier).sh")
        let body = """
        #!/bin/bash
        while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.1; done
        if ! /usr/bin/open \(quote(app.path)); then
          /bin/rm -rf \(quote(app.path))
          /bin/mv \(quote(backup.path)) \(quote(app.path))
          /usr/bin/open \(quote(app.path))
        fi
        """
        try? body.write(to: script, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/bash")
        task.arguments = ["-c", "nohup /bin/bash \(quote(script.path)) >/dev/null 2>&1 &"]
        try? task.run()
        task.waitUntilExit()
        NSApp.terminate(nil)
    }

    private static func quote(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func stripQuarantine(_ url: URL) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
        task.arguments = ["-dr", "com.apple.quarantine", url.path]
        try? task.run()
        task.waitUntilExit()
    }
}

final class AppUpdate: ObservableObject {
    enum Phase: Equatable {
        case idle, checking, current, downloading, available(String), ready(String), failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    private var staged: URL?
    private var generation = 0
    private let defaults: UserDefaults
    var prompt: ((String) -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    func check(interactive: Bool) {
        generation += 1
        let token = generation
        phase = .checking
        staged = nil
        Task {
            do {
                guard let offer = try await UpdateFeed.latest() else {
                    self.onMain(token) { self.phase = .current }
                    return
                }
                guard self.stillCurrent(token) else { return }
                guard SignedApp.runningIsTrusted else {
                    self.onMain(token) { self.phase = interactive ? .failed(L("开发构建不会被发布版替换。")) : .idle }
                    return
                }
                if !interactive, self.defaults.string(forKey: "skippedUpdateVersion") == offer.version {
                    self.onMain(token) { self.phase = .available(offer.version) }
                    return
                }
                try await self.download(offer, token: token, promptWhenReady: !interactive)
            } catch {
                let text = self.message(for: error)
                self.onMain(token) { self.phase = .failed(text) }
            }
        }
    }

    func installAvailable() {
        switch phase {
        case .ready:
            install()
        case .available:
            generation += 1
            let token = generation
            Task {
                do {
                    guard let offer = try await UpdateFeed.latest() else {
                        self.onMain(token) { self.phase = .current }
                        return
                    }
                    try await self.download(offer, token: token, promptWhenReady: false)
                    self.onMain(token) {
                        guard case .ready = self.phase else { return }
                        self.install()
                    }
                } catch {
                    let text = self.message(for: error)
                    self.onMain(token) { self.phase = .failed(text) }
                }
            }
        default:
            check(interactive: true)
        }
    }

    func skip() {
        if case .ready(let version) = phase { defaults.set(version, forKey: "skippedUpdateVersion") }
        else if case .available(let version) = phase { defaults.set(version, forKey: "skippedUpdateVersion") }
    }

    private func download(_ offer: UpdateFeed.Offer, token: Int, promptWhenReady: Bool) async throws {
        onMain(token) { self.phase = .downloading }
        var request = URLRequest(url: offer.zip)
        request.setValue("FoldBar", forHTTPHeaderField: "User-Agent")
        let (zip, response) = try await URLSession.shared.download(for: request)
        guard stillCurrent(token) else { return }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw UpdateFailure.network }
        let app = try UpdateInstall.unarchive(zip)
        guard stillCurrent(token) else { return }
        guard SignedApp.trusted(app, version: offer.version) else { throw UpdateFailure.signature }
        onMain(token) {
            self.staged = app
            self.phase = .ready(offer.version)
            if promptWhenReady { self.prompt?(offer.version) }
        }
    }

    private func stillCurrent(_ token: Int) -> Bool {
        if Thread.isMainThread { return token == generation }
        return DispatchQueue.main.sync { token == generation }
    }

    private func onMain(_ token: Int, _ body: @escaping () -> Void) {
        let run = {
            guard token == self.generation else { return }
            body()
        }
        if Thread.isMainThread { run() }
        else { DispatchQueue.main.sync(execute: run) }
    }

    private func install() {
        guard let staged else {
            phase = .failed(L("下载的更新未通过签名校验。"))
            return
        }
        do {
            try UpdateInstall.swapIn(staged)
        } catch {
            phase = .failed(message(for: error))
        }
    }

    private func message(for error: Error) -> String {
        switch error as? UpdateFailure {
        case .network: return L("无法检查更新。")
        case .archive: return L("无法解压更新。")
        case .signature: return L("下载的更新未通过签名校验。")
        case .unwritable: return L("无法写入折栏所在的文件夹。")
        case .translocated: return L("请先把折栏移到“应用程序”文件夹，再更新。")
        case .notReleaseBuild: return L("开发构建不会被发布版替换。")
        case nil: return L("无法检查更新。")
        }
    }
}
