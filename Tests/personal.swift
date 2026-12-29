// SPDX-License-Identifier: GPL-3.0-only
// An information-only Sparkle cycle. Never download or install in the host app.
import AppKit
import Sparkle

@main
final class PersonalCheck: NSObject, SPUUpdaterDelegate {
    var address = ""
    var updater:SPUUpdater!
    var feed:PersonalFeed!
    let host = Bundle(path:CommandLine.arguments[1])!
    let expected = CommandLine.arguments[3]

    func feedURLString(for updater: SPUUpdater) -> String? { address }

    func updater(_ updater:SPUUpdater,didFindValidUpdate item:SUAppcastItem) {
        let build = host.object(forInfoDictionaryKey:"CFBundleVersion") as! String
        guard item.versionString == expected, item.isDeltaUpdate,
              let url = item.fileURL?.absoluteURL, url.host == "127.0.0.1",
              url.lastPathComponent == "NativePlayDirect\(expected)-\(build).delta" else {
            print("unexpected release or missing delta",item.versionString,item.isDeltaUpdate)
            exit(2)
        }
        print("Signed feed matched host. Sparkle selected delta:",build,"->",expected,item.contentLength)
        URLSession.shared.dataTask(with:url) { data,response,_ in
            let file = URL(fileURLWithPath:CommandLine.arguments[2]).appendingPathComponent(self.expected).appendingPathComponent(url.lastPathComponent)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let data, data == (try? Data(contentsOf:file)) else { exit(3) }
            print("PASS  loopback patch matches the published file")
            exit(0)
        }.resume()
    }
    func updater(_ updater:SPUUpdater,didAbortWithError error:Error) {
        print("Sparkle rejected the feed:",error.localizedDescription)
        exit(4)
    }
    static func main() throws {
        _ = NSApplication.shared
        let probe = PersonalCheck()
        probe.feed = try PersonalFeed(root:URL(fileURLWithPath:CommandLine.arguments[2]))
        probe.feed.start { address in
            guard let address else { exit(5) }
            probe.address = address
            let driver = SPUStandardUserDriver(hostBundle:probe.host,delegate:nil)
            probe.updater = SPUUpdater(hostBundle:probe.host,applicationBundle:probe.host,userDriver:driver,delegate:probe)
            do { try probe.updater.start() } catch { print(error.localizedDescription); exit(6) }
            probe.updater.checkForUpdateInformation()
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+20) { print("Sparkle probe timed out"); exit(7) }
        RunLoop.main.run()
    }
}
