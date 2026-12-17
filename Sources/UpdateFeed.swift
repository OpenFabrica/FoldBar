import Foundation

struct AppVersion: Comparable, Equatable {
    let parts: [Int]

    static func == (lhs: AppVersion, rhs: AppVersion) -> Bool {
        !(lhs < rhs) && !(rhs < lhs)
    }

    init?(_ raw: String) {
        var text = raw
        if text.hasPrefix("v") || text.hasPrefix("V") { text.removeFirst() }
        let pieces = text.split(separator: ".", omittingEmptySubsequences: false)
        guard !pieces.isEmpty, pieces.allSatisfy({ $0.allSatisfy(\.isNumber) && !$0.isEmpty }) else { return nil }
        parts = pieces.map { Int($0) ?? 0 }
    }

    var dotted: String { parts.map(String.init).joined(separator: ".") }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        let count = max(lhs.parts.count, rhs.parts.count)
        for index in 0..<count {
            let left = index < lhs.parts.count ? lhs.parts[index] : 0
            let right = index < rhs.parts.count ? rhs.parts[index] : 0
            if left != right { return left < right }
        }
        return false
    }
}

enum UpdateFeed {
    static let latest = URL(string: "https://api.github.com/repos/OpenFabrica/FoldBar/releases/latest")!

    struct Offer: Equatable {
        let version: String
        let zip: URL
    }

    /// The asset name is part of the contract. A release that does not contain
    /// `FoldBar-<version>.zip` is not an update, even if some other zip is attached.
    static func offer(current: String, json: Data) -> Offer? {
        guard let currentVersion = AppVersion(current),
              let release = try? JSONDecoder().decode(Release.self, from: json),
              let remote = AppVersion(release.tagName),
              currentVersion < remote,
              let zip = release.assets.first(where: { $0.name == "FoldBar-\(remote.dotted).zip" })?.browserDownloadURL
        else { return nil }
        return Offer(version: remote.dotted, zip: zip)
    }

    static func latest(session: URLSession = .shared) async throws -> Offer? {
        var request = URLRequest(url: latest)
        request.setValue("FoldBar", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw UpdateFailure.network }
        let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        return offer(current: current, json: data)
    }

    private struct Release: Decodable {
        let tagName: String
        let assets: [Asset]
        struct Asset: Decodable {
            let name: String
            let browserDownloadURL: URL
            enum CodingKeys: String, CodingKey {
                case name
                case browserDownloadURL = "browser_download_url"
            }
        }
        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case assets
        }
    }
}

enum UpdateFailure: Error {
    case network, archive, signature, unwritable, translocated, notReleaseBuild
}
