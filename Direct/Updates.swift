// SPDX-License-Identifier: GPL-3.0-only
import AppKit
#if canImport(Sparkle)
import Sparkle

// GitHub excludes prereleases from /latest. Only use versioned assets in
// this repository. Sparkle verifies signed archives and their delta patches.
final class Updates: NSObject, SPUUpdaterDelegate {
    private let repo = "othercat/native-airplay-bar"
    private var feed: String?
    private lazy var controller = SPUStandardUpdaterController(startingUpdater:true,updaterDelegate:self,userDriverDelegate:nil)

    func feedURLString(for updater: SPUUpdater) -> String? { feed }

    @objc func check(_ sender:NSButton) {
        sender.isEnabled = false
        let url = URL(string:"https://api.github.com/repos/\(repo)/releases?per_page=50")!
        URLSession.shared.dataTask(with:url) { data, response, _ in
            let items = data.flatMap { try? JSONSerialization.jsonObject(with:$0) as? [[String:Any]] } ?? []
            let tags = items.compactMap { release -> String? in
                guard (response as? HTTPURLResponse)?.statusCode == 200,
                      release["draft"] as? Bool == false, let tag = release["tag_name"] as? String,
                      tag.range(of:#"\Av[0-9]+\.[0-9]+\.[0-9]+\z"#,options:.regularExpression) != nil,
                      let assets = release["assets"] as? [[String:Any]],
                      assets.contains(where: { $0["name"] as? String == "appcast.xml" }) else { return nil }
                return tag
            }
            DispatchQueue.main.async {
                sender.isEnabled = true
                guard let tag = tags.max(by:{ $0.compare($1,options:.numeric) == .orderedAscending }) else {
                    let alert = NSAlert()
                    alert.messageText = "无法读取发布列表，请检查网络后重试。"
                    alert.runModal()
                    return
                }
                self.feed = "https://github.com/\(self.repo)/releases/download/\(tag)/appcast.xml"
                self.controller.checkForUpdates(sender)
            }
        }.resume()
    }
}
#endif
