// SPDX-License-Identifier: GPL-3.0-only
import AppKit

extension DirectApp {
    @objc func showPermissions() { permissions.show() }
    @objc func changedSource() { permissions.selectSource() }

    func restoreControl() {
        if UserDefaults.standard.bool(forKey:MCP.enabledKey) {
            control.state = .on
            changeControl()
        }
    }
    @objc func changeControl() {
        if control.state == .off {
            closeControl()
        } else if controlPort == nil {
            controlPort = MCP.listen(self)
            if controlPort == nil {
                control.state = .off
                status.stringValue = "无法启动本机 MCP，已关闭。请重新勾选。"
            }
        }
        UserDefaults.standard.set(controlPort != nil,forKey:MCP.enabledKey)
    }
    func closeControl() {
        if let controlPort {
            let name = CFMessagePortGetName(controlPort) as String?
            CFMessagePortInvalidate(controlPort)
            if let name, UserDefaults.standard.string(forKey:MCP.portKey) == name {
                UserDefaults.standard.removeObject(forKey:MCP.portKey)
            }
        }
        controlPort = nil
    }
    func applyMac(_ on:Bool) throws {
        try session?.local.enable(on)
        mirror.state = on ? .on : .off
        UserDefaults.standard.set(on,forKey:mirrorKey)
    }
    func report() -> JSON {
        ["running":session != nil,"source":input.selectedItem?.representedObject as? String ?? "test",
         "mac":mirror.state == .on,"macActive":session?.local.enabled == true,
         "offsetMs":offset,"presets":presets.values,"permissions":permissions.snapshot,
         "lastConfigured":configured,"players":players.count,
         "playing":players.map{$0.timeControlStatus == .playing},
         "frames":session?.local.frames ?? 0,"missingBlocks":session?.local.misses ?? 0]
    }
    func command(_ tool:String,_ args:JSON) throws -> JSON {
        let invalid = BarError("参数不符合工具定义。请刷新列表后重试。")
        guard let schema = MCP.tools.first(where:{$0["name"] as? String == tool})?["inputSchema"] as? JSON,
              let fields = schema["properties"] as? JSON, let required = schema["required"] as? [String],
              Set(args.keys).isSubset(of:fields.keys), Set(required).isSubset(of:args.keys) else { throw invalid }
        func bool(_ key:String) throws -> Bool {
            guard let v = args[key] as? NSNumber, CFGetTypeID(v) == CFBooleanGetTypeID() else { throw invalid }
            return v.boolValue
        }
        if tool == "list_speakers" { return try routes(nil,mac:nil) }
        if tool == "set_speakers" {
            guard let ids = args["ids"] as? [String] else { throw invalid }
            return try routes(ids,mac:args["mac"] == nil ? nil : bool("mac"))
        }
        return try DispatchQueue.main.sync {
            guard controlPort != nil else { throw BarError("本机 MCP 已关闭。") }
            switch tool {
            case "get_status": break
            case "list_sources":
                let apps = audioApps(selected:[]).filter { $0.id != "com.apple.Music" && $0.id != "io.github.othercat.native-airplay-bar" }
                return ["sources":apps.map{ ["id":$0.id,"name":$0.name,"playing":$0.playing] as JSON }]
            case "set_mac": try applyMac(bool("enabled"))
            case "set_offset":
                guard let v = args["ms"] as? NSNumber, CFGetTypeID(v) != CFBooleanGetTypeID(),
                      v.doubleValue == Double(v.intValue), Presets.bounds.contains(v.intValue) else { throw invalid }
                if args["saveAs"] != nil {
                    guard let key = (args["saveAs"] as? String)?.trimmingCharacters(in:.whitespacesAndNewlines),
                          !key.isEmpty, key.count <= 64 else { throw invalid }
                    name.stringValue = key
                    delay.integerValue = v.intValue
                    savePreset()
                } else { setOffset(v.intValue) }
            case "load_preset":
                guard let key = args["name"] as? String, presets.values[key] != nil else { throw invalid }
                preset.selectItem(at:preset.indexOfItem(withRepresentedObject:key))
                loadPreset()
            case "start":
                guard session == nil,!permissions.testing else { throw BarError("正在播放或检测，请稍后重试。") }
                guard let source = args["source"] as? String else { throw invalid }
                refresh()
                let idx = source == "test" ? 0 : input.indexOfItem(withRepresentedObject:source)
                guard idx >= 0 else { throw BarError("音源不可用，请先 list_sources。") }
                input.selectItem(at:idx)
                permissions.selectSource(probe:false)
                try start()
            case "stop": stop("已停止")
            default: throw invalid
            }
            return report()
        }
    }
}
