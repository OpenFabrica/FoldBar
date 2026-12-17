import Foundation

@main
struct UpdateCheck {
    static func main() {
        precondition(AppVersion("1.0.0")! < AppVersion("1.0.1")!)
        precondition(AppVersion("v1.2")! == AppVersion("1.2.0")!)
        precondition(AppVersion("1.10")! > AppVersion("1.9")!)
        precondition(AppVersion("1.0.0-dev") == nil)
        precondition(AppVersion("") == nil)

        let current = """
        {"tag_name":"v1.0.1","assets":[{"name":"FoldBar-1.0.1.zip","browser_download_url":"https://example.com/FoldBar-1.0.1.zip"}]}
        """
        precondition(UpdateFeed.offer(current: "1.0.1", json: Data(current.utf8)) == nil)
        let newer = UpdateFeed.offer(current: "1.0.0", json: Data(current.utf8))
        precondition(newer?.version == "1.0.1")
        precondition(newer?.zip.absoluteString == "https://example.com/FoldBar-1.0.1.zip")

        let wrongName = """
        {"tag_name":"v1.0.2","assets":[{"name":"Other.zip","browser_download_url":"https://example.com/Other.zip"}]}
        """
        precondition(UpdateFeed.offer(current: "1.0.1", json: Data(wrongName.utf8)) == nil)
        precondition(SignedApp.requirementText.contains("HQ537XMLJY"))
        precondition(SignedApp.requirementText.contains("local.foldbar.mac"))
        print("更新检查通过：版本比较、精确资源名、签名要求")
    }
}
