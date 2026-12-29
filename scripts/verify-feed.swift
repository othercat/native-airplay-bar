// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import CryptoKit

let args = CommandLine.arguments
let info = NSDictionary(contentsOfFile:args[1])!
let key = try Curve25519.Signing.PublicKey(rawRepresentation:Data(base64Encoded:info["SUPublicEDKey"] as! String)!)
let directory = URL(fileURLWithPath:args[2])
let xml = try XMLDocument(contentsOf:directory.appendingPathComponent("appcast.xml"),options:[])
let items = try xml.nodes(forXPath:"/rss/channel/item")
precondition(items.count == 1)
let build = info["CFBundleVersion"] as! String
let version = info["CFBundleShortVersionString"] as! String
let versions = try items[0].nodes(forXPath:"./*[local-name()='version']")
precondition(versions.first?.stringValue == build)
let files = try items[0].nodes(forXPath:".//enclosure")
precondition(files.count == (args[4].isEmpty ? 1 : 2))
var found = Set<String>()
for case let file as XMLElement in files {
    let url = file.attribute(forName:"url")!.stringValue!
    let name = URL(string:url)!.lastPathComponent
    precondition(url == args[3] + name)
    if name.hasSuffix(".delta") {
        precondition(!args[4].isEmpty && file.attribute(forName:"sparkle:deltaFrom")?.stringValue == args[4])
    } else { precondition(name == "NativePlayDirect-\(version).zip") }
    precondition(found.insert(name).inserted)
    let data = try Data(contentsOf:directory.appendingPathComponent(name))
    let signature = Data(base64Encoded:file.attribute(forName:"sparkle:edSignature")!.stringValue!)!
    precondition(file.attribute(forName:"length")?.stringValue == String(data.count))
    precondition(key.isValidSignature(signature,for:data))
}
print("Verified signed update enclosures:",found.count)
