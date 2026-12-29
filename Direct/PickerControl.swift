// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import AVKit
import CryptoKit

// The system picker presents an out-of-process view inside our window.
// Traverse only our own application's native AirPlay popover, never other apps.
enum PickerControl {
    struct Row {
        let name:String
        let kind:String
        let button:AXUIElement?
        let selected:Bool
        let enabled:Bool
        var local:Bool { name == Host.current().localizedName }
        var id:String { SHA256.hash(data:Data(name.utf8)).prefix(12).map{String(format:"%02x",$0)}.joined() }
    }

    static func value(_ element:AXUIElement,_ key:String) -> Any? {
        var result:CFTypeRef?
        guard AXUIElementCopyAttributeValue(element,key as CFString,&result) == .success else { return nil }
        return result
    }
    static func nodes(_ element:AXUIElement, depth:Int=0) -> [AXUIElement] {
        guard depth < 14, let role = value(element,kAXRoleAttribute) as? String, role != "AXMenuBar" else { return [] }
        let children = value(element,kAXChildrenAttribute) as? [AXUIElement] ?? []
        return [element] + children.flatMap { nodes($0,depth:depth+1) }
    }
    static func popovers() -> [AXUIElement] {
        nodes(AXUIElementCreateApplication(getpid())).filter { value($0,kAXRoleAttribute) as? String == "AXPopover" }
    }
    static func read() throws -> [Row] {
        let views = popovers()
        guard views.count <= 1 else { throw BarError("请先关闭其他弹出面板。") }
        guard let view = views.first else { return [] }
        return nodes(view).compactMap { cell in
            guard value(cell,kAXRoleAttribute) as? String == "AXCell",
                  let label = value(cell,kAXDescriptionAttribute) as? String,!label.isEmpty else { return nil }
            let content = nodes(cell)
            let box = content.first { value($0,kAXRoleAttribute) as? String == "AXCheckBox" }
            let icon = content.first { value($0,kAXRoleAttribute) as? String == "AXImage" }
            return Row(name:label,kind:icon.flatMap { value($0,kAXDescriptionAttribute) as? String } ?? "",
                button:box,selected:box.flatMap { value($0,kAXValueAttribute) as? Bool } == true,
                enabled:box.flatMap { value($0,kAXEnabledAttribute) as? Bool } == true)
        }
    }

    static func press(_ picker:AVRoutePickerView) {
        let buttons = (picker.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityProtocol }
        if let button = buttons.last(where:{ $0.accessibilityRole() == .button }) {
            _ = button.accessibilityPerformPress()
        } else { _ = picker.accessibilityPerformPress() }
    }

    static func visit(_ picker:AVRoutePickerView, choose id:String? = nil) throws -> [Row] {
        guard popovers().isEmpty else { throw BarError("请先关闭已打开的选路面板。") }
        DispatchQueue.main.sync { press(picker) }
        defer {
            if !popovers().isEmpty { DispatchQueue.main.sync { press(picker) } }
            Thread.sleep(forTimeInterval:0.25)
        }
        let start = ProcessInfo.processInfo.systemUptime
        var pressed = false
        while ProcessInfo.processInfo.systemUptime-start < 13 {
            Thread.sleep(forTimeInterval:0.25)
            let rows = try read()
            let elapsed = ProcessInfo.processInfo.systemUptime-start
            if rows.isEmpty {
                if elapsed > 3 { throw BarError("无法读取系统选路面板，请检查辅助功能权限及面板是否可见。") }
                continue
            }
            if elapsed < 2 { continue }
            guard let id else { return rows }
            let matches = rows.filter { $0.id == id }
            if matches.count > 1 { throw BarError("存在同名音箱，无法安全选择。请在家庭 App 中区分名称。") }
            guard let row = matches.first, !row.local else { continue }
            if row.selected && rows.filter(\.selected).count == 1 { return rows }
            if !pressed, row.enabled, let button = row.button {
                guard AXUIElementPerformAction(button,kAXPressAction as CFString) == .success else {
                    throw BarError("系统没有接受选路请求。")
                }
                pressed = true
            }
        }
        throw BarError("音箱未连接或选择没有保留，请重新列出设备。")
    }

    static func inventory(_ rows:[Row]) -> [JSON] {
        rows.enumerated().map { index,row in
            let unique = rows.filter { $0.id == row.id }.count == 1
            return ["id":row.id,"name":row.name,"position":index+1,"kind":row.kind,"local":row.local,
                    "selected":row.selected,"selectable":unique && !row.local && (row.enabled || row.selected)]
        }
    }
}

extension DirectApp {
    // This serial transaction stages one AVPlayer per receiver. Keep the
    // current group untouched until every picker has read back its selection.
    func routes(_ ids:[String]?,mac:Bool?) throws -> JSON {
        let requested = ids ?? []
        try DispatchQueue.main.sync {
            guard controlPort != nil, !routing, ids == nil || session == nil else {
                throw BarError("请停止播放后再配置远端音箱。")
            }
            routing = true
            go.isEnabled = false
            show()
        }
        defer { DispatchQueue.main.sync { routing = false; go.isEnabled = true } }
        let initial = try PickerControl.visit(picker)
        let inventory = PickerControl.inventory(initial)
        guard ids != nil else { return ["speakers":inventory,"player":"primary"] }
        guard !requested.isEmpty, Set(requested).count == requested.count,
              requested.allSatisfy({ id in inventory.contains { $0["id"] as? String == id && $0["selectable"] as? Bool == true } })
        else { throw BarError("目标无效、离线、重名或重复，请重新列出设备。Mac 请用 mac 开关。") }
        var group = [AVPlayer]()
        var names = [String]()
        for id in requested {
            let pair = try DispatchQueue.main.sync { () throws -> (AVPlayer,AVRoutePickerView) in
                guard controlPort != nil else { throw BarError("本机 MCP 已关闭。") }
                let p = AVPlayer()
                let view = AVRoutePickerView(frame:picker.frame)
                view.player = p
                view.isRoutePickerButtonBordered = true
                picker.isHidden = true
                panel.contentView!.addSubview(view)
                return (p,view)
            }
            defer { DispatchQueue.main.sync { pair.1.removeFromSuperview(); picker.isHidden = false } }
            let rows = try PickerControl.visit(pair.1,choose:id)
            guard let receiver = rows.first(where:{$0.id == id && $0.selected}) else { throw BarError("未确认目标音箱") }
            names.append(receiver.name)
            group.append(pair.0)
        }
        return try DispatchQueue.main.sync {
            guard controlPort != nil, session == nil else { throw BarError("状态已变化，未应用。") }
            players = group
            configured = names
            picker.player = player
            if let mac { try applyMac(mac) }
            status.stringValue = "已确认 \(names.count) 个播放端。原生按钮显示第一台。"
            return ["configured":names,"mac":mirror.state == .on,"verified":"picker selection only"]
        }
    }
}
