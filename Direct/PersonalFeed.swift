// SPDX-License-Identifier: GPL-3.0-only
#if canImport(Sparkle)
import Foundation
import Network

// Sparkle accepts HTTP(S) enclosures. Serve one immutable, signed release
// on a random loopback port and path only for the lifetime of the check.
final class PersonalFeed {
    private let listener: NWListener
    private let prefix = "/" + UUID().uuidString + "/"
    private let files: [String:Data]
    private var connections = [NWConnection]()

    init(root: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Workspace/ProcessingRoot/native-airplay-bar/PersonalUpdates")) throws {
        let build = try String(contentsOf:root.appendingPathComponent("latest"),encoding:.utf8)
            .trimmingCharacters(in:.whitespacesAndNewlines)
        guard Int(build).map({ String($0) == build && $0 > 0 }) == true else { throw CocoaError(.fileReadCorruptFile) }
        let dir = root.appendingPathComponent(build)
        var assets = [String:Data]()
        for file in try FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil) {
            let name = file.lastPathComponent
            guard name == "appcast.xml" || name.range(of:#"\ANativePlayDirect(-[0-9]+\.[0-9]+\.[0-9]+\.zip|[0-9]+-[0-9]+\.delta)\z"#,options:.regularExpression) != nil else { continue }
            let attrs = try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
            guard attrs.isRegularFile == true, attrs.isSymbolicLink != true else { throw CocoaError(.fileReadCorruptFile) }
            assets[name] = try Data(contentsOf:file)
        }
        guard assets["appcast.xml"] != nil, assets.keys.contains(where:{$0.hasSuffix(".zip")}) else {
            throw CocoaError(.fileNoSuchFile)
        }
        files = assets
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host:.ipv4(.loopback),port:.any)
        params.requiredInterfaceType = .loopback
        listener = try NWListener(using:params)
    }

    func start(_ ready:@escaping (String?) -> Void) {
        var pending = true
        listener.stateUpdateHandler = { [weak self] state in
            guard let self, pending else { return }
            switch state {
            case .ready:
                pending = false
                ready(self.listener.port.map { "http://127.0.0.1:\($0.rawValue)\(self.prefix)appcast.xml" })
            case .failed:
                pending = false
                self.stop()
                ready(nil)
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] client in
            guard let self, self.connections.count < 8 else { client.cancel(); return }
            self.connections.append(client)
            client.start(queue:.main)
            self.receive(client,Data())
            DispatchQueue.main.asyncAfter(deadline:.now()+15) { [weak self, weak client] in
                if let client { self?.close(client) }
            }
        }
        listener.start(queue:.main)
    }

    private func receive(_ client:NWConnection,_ buffer:Data) {
        client.receive(minimumIncompleteLength:1,maximumLength:8192) { [weak self] part,_,done,error in
            guard let self, let part, error == nil else { self?.close(client); return }
            let data = buffer + part
            guard let end = data.range(of:Data("\r\n\r\n".utf8)) else {
                if done || data.count >= 8192 { self.close(client) }
                else { self.receive(client,data) }
                return
            }
            let request = String(decoding:data[..<end.lowerBound],as:UTF8.self)
            let words = request.prefix(while:{!$0.isNewline}).split(separator:" ")
            var asset:Data?
            if words.count == 3, words[0] == "GET" || words[0] == "HEAD", words[1].hasPrefix(self.prefix) {
                let name = words[1].dropFirst(self.prefix.count).prefix(while:{$0 != "?"})
                asset = self.files[String(name)]
            }
            let status = asset == nil ? "404 Not Found" : "200 OK"
            let type = asset == self.files["appcast.xml"] ? "application/xml" : "application/octet-stream"
            var reply = Data("HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\nContent-Length: \(asset?.count ?? 0)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n".utf8)
            if let asset, words.first == "GET" { reply.append(asset) }
            client.send(content:reply,completion:.contentProcessed { [weak self] _ in self?.close(client) })
        }
    }

    private func close(_ client:NWConnection) {
        connections.removeAll { $0 === client }
        client.cancel()
    }

    func stop() {
        listener.cancel()
        for client in connections { client.cancel() }
        connections.removeAll()
    }
}
#endif
