// SPDX-License-Identifier: GPL-3.0-only
import AppKit

struct Speaker: Equatable {
    let id: String
    let name: String
    let kind: String
    let available: Bool
    let selected: Bool

    var title: String {
        if kind == "computer" { return "这台 Mac" }
        return kind == "HomePod" ? "\(name) · HomePod" : name
    }
}

// Preserve a pending edit across discovery/reordering. With no edit, follow Music.
struct SpeakerSelection {
    private(set) var devices: [Speaker] = []
    private(set) var pending: Set<String>?
    var actual: Set<String> { Set(devices.filter(\.selected).map(\.id)) }
    var chosen: Set<String> { pending ?? actual }
    var canApply: Bool {
        !chosen.isEmpty && chosen.isSubset(of:Set(devices.filter(\.available).map(\.id)))
    }

    mutating func update(_ rows: [Speaker]) {
        devices = rows
        if pending == actual { pending = nil }
    }

    mutating func toggle(_ id: String, on: Bool) {
        var next = chosen
        if on { next.insert(id) } else { next.remove(id) }
        pending = next == actual ? nil : next
    }
}

// Music's public scripting dictionary. Never use device names as script source.
// NSAppleScript is confined to AppKit's main thread.
enum MusicRoutes {
    static var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.Music").isEmpty
    }

    private static func run(_ script: NSAppleScript?) throws -> NSAppleEventDescriptor {
        precondition(Thread.isMainThread)
        var error: NSDictionary?
        guard let reply = script?.executeAndReturnError(&error), error == nil else {
            let code = error?[NSAppleScript.errorNumber] as? Int
            switch code {
            case -1743, -1744:
                throw BarError("请在系统设置 › 隐私与安全性 › 自动化中允许同播控制“音乐”，或仅启动流。")
            case -2701:
                throw BarError("扬声器已离线或列表有变化。请刷新后重新勾选。")
            case -2702:
                throw BarError("“音乐”未保留全部勾选，请检查扬声器连接或配对。")
            case -1712:
                throw BarError("“音乐”没有及时响应，请检查连接后刷新。")
            default:
                throw BarError("无法控制“音乐”（\(code ?? -1)）。请刷新，或仅启动流并手动打开。")
            }
        }
        return reply
    }

    private static let discover = NSAppleScript(source:"""
    with timeout of 4 seconds
        tell application id "com.apple.Music"
            set rows to {}
            repeat with d in (get properties of AirPlay devices)
                if supports audio of d then
                    set end of rows to {(persistent ID of d as text), (name of d as text), (kind of d as text), available of d, selected of d}
                end if
            end repeat
            return rows
        end tell
    end timeout
    """)

    static func read() throws -> [Speaker] {
        let reply = try run(discover)
        var ids = Set<String>()
        return try (0..<reply.numberOfItems).map { i in
            guard let row = reply.atIndex(i+1), row.numberOfItems == 5,
                  let id = row.atIndex(1)?.stringValue, validID(id), ids.insert(id).inserted,
                  let name = row.atIndex(2)?.stringValue, let kind = row.atIndex(3)?.stringValue,
                  let available = row.atIndex(4)?.booleanValue, let selected = row.atIndex(5)?.booleanValue
            else { throw BarError("无法区分“音乐”中的扬声器，请刷新后重试。") }
            return Speaker(id:id,name:name,kind:kind,available:available,selected:selected)
        }
    }

    private static func validID(_ id: String) -> Bool {
        (1...16).contains(id.utf8.count) && id.utf8.allSatisfy { (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }
    }

    static func handoffScript(_ ids: Set<String>, address: String) throws -> NSAppleScript {
        guard !ids.isEmpty, ids.allSatisfy(validID),
              address.range(of:#"\Ahttp://127\.0\.0\.1:[0-9]{1,5}/[a-f0-9-]{36}\.aac\z"#,options:.regularExpression) != nil
        else { throw BarError("扬声器或本机流地址无效。") }
        let keys = ids.sorted().map { "\"\($0)\"" }.joined(separator:",")
        // Resolve the entire requested set before changing anything. Check the
        // per-device flags: 'current AirPlay devices' can read back as empty.
        guard let script = NSAppleScript(source:"""
        with timeout of 10 seconds
            tell application id "com.apple.Music"
                set wanted to {\(keys)}
                set targets to {}
                set resolvedKeys to {}
                repeat with d in (get properties of AirPlay devices)
                    set speakerKey to persistent ID of d as text
                    if speakerKey is in wanted and available of d and supports audio of d then
                        if speakerKey is in resolvedKeys then error number -2701
                        set end of resolvedKeys to speakerKey
                        set keyID to id of d
                        set end of targets to (get AirPlay device id keyID)
                    end if
                end repeat
                if (count of targets) is not (count of wanted) then error number -2701
                set previousIDs to persistent ID of (every AirPlay device whose selected is true)
                set needsChange to ((count of previousIDs) is not (count of wanted))
                repeat with k in wanted
                    if (contents of k) is not in previousIDs then set needsChange to true
                end repeat
                if needsChange then set current AirPlay devices to targets
                set actualIDs to persistent ID of (every AirPlay device whose selected is true)
                if (count of actualIDs) is not (count of wanted) then error number -2702
                repeat with k in wanted
                    if (contents of k) is not in actualIDs then error number -2702
                end repeat
                if (player state is not playing) or ((current stream URL as text) is not "\(address)") then
                    open location "\(address)"
                end if
                return true
            end tell
        end timeout
        """) else { throw BarError("无法建立“音乐”控制请求。") }
        return script
    }

    static func handoff(_ ids: Set<String>, address: String) throws {
        _ = try run(handoffScript(ids,address:address))
    }
}
