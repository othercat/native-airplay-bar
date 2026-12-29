// SPDX-License-Identifier: GPL-3.0-only
import AppKit
#if canImport(Sparkle)
import Sparkle

// Personal builds never fall back to public releases.
final class Updates: NSObject, SPUUpdaterDelegate {
    static let personal = Bundle.main.object(forInfoDictionaryKey:"NPBPersonalUpdates") as? Bool == true
    private var server: PersonalFeed?
    private let repo = "othercat/native-airplay-bar"
    private var feed: String?
    private lazy var controller = SPUStandardUpdaterController(startingUpdater:true,updaterDelegate:self,userDriverDelegate:nil)

    func feedURLString(for updater: SPUUpdater) -> String? { feed }

    func updater(_ updater:SPUUpdater, didFinishUpdateCycleFor updateCheck:SPUUpdateCheck, error:Error?) {
        server?.stop()
        server = nil
    }

    func updater(_ updater:SPUUpdater, didDownloadUpdate item:SUAppcastItem) {
        guard Self.personal else { return }
        UserDefaults.standard.set(["build":item.versionString,"kind":item.isDeltaUpdate ? "delta" : "full",
                                   "bytes":String(item.contentLength)],forKey:"personalLastDownload")
    }

    @objc func check(_ sender:NSButton) {
        if Self.personal {
            guard server == nil else { return }
            sender.isEnabled = false
            do {
                let local = try PersonalFeed()
                server = local
                local.start { [weak self] address in
                    sender.isEnabled = true
                    guard let self else { return }
                    guard let address else {
                        self.server = nil
                        self.showError("无法启动本机更新服务。")
                        return
                    }
                    self.feed = address
                    self.controller.checkForUpdates(sender)
                }
            } catch {
                sender.isEnabled = true
                showError("本机个人更新包尚未就绪，请先完成个人版发布。")
            }
            return
        }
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
    private func showError(_ message:String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.runModal()
    }
}
#endif
