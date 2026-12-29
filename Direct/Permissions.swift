// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import ApplicationServices

final class PermissionPanel: NSObject {
    private weak var app:DirectApp?
    private let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:454,height:328),
        styleMask:[.titled,.closable,.utilityWindow],backing:.buffered,defer:false)
    private let audio = NSTextField(labelWithString:"")
    private let ax = NSTextField(labelWithString:"")
    private let info = NSTextField(wrappingLabelWithString:"请先在主面板选择正在播放的应用，再点「申请 / 检测」。只测试系统音频，无需麦克风权限。")
    private var state = "notRequired"
    private var sourceName = "测试音"
    private var sourceID: String?
    private var last = ""
    private var checked = 0.0
    private(set) var testing = false
    var snapshot:JSON { ["audio":state,"source":sourceID ?? "test","accessibility":AXIsProcessTrusted()] }

    func attach(_ owner:DirectApp) {
        app = owner
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.title = "音源权限与本机控制"
        func put(_ v:NSView,_ x:Int,_ y:Int,_ w:Int,_ h:Int) {
            v.frame = NSRect(x:x,y:y,width:w,height:h)
            panel.contentView!.addSubview(v)
        }
        put(audio,18,285,285,24)
        put(NSButton(title:"申请 / 检测",target:self,action:#selector(test)),314,283,124,31)
        put(info,20,212,410,62)
        put(NSButton(title:"打开屏幕与系统录音设置",target:self,action:#selector(settings)),15,181,222,30)
        put(ax,18,135,285,24)
        put(NSButton(title:"引导授权",target:self,action:#selector(requestAX)),314,132,124,31)
        put(NSTextField(wrappingLabelWithString:"辅助功能仅用于 MCP 自动读取和切换本应用的系统选路面板。手选音箱、控制偏移和本机输出均无需此权限。"),20,80,410,48)
        put(NSTextField(wrappingLabelWithString:"勾选「允许本机 MCP」后，同一用户下的本机程序可控制音源和播放。退出即关闭。"),20,15,410,50)
        refresh()
    }
    func show() {
        checked = 0
        refresh()
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }
    func selectSource(probe:Bool = true) {
        guard let app else { return }
        sourceID = app.input.selectedItem?.representedObject as? String
        sourceName = sourceID == nil ? "测试音" : app.input.titleOfSelectedItem ?? "选定应用"
        state = sourceID == nil ? "notRequired" : "unknown"
        info.stringValue = sourceID == nil ? "测试音无需取音权限。" : "同播需要录制「\(sourceName)」的系统音频。无需麦克风。"
        checked = 0
        refresh()
        if probe && sourceID != nil { test() }
    }
    func verified() {
        guard state != "verified" else { return }
        state = "verified"
        info.stringValue = "本次运行已从选定应用收到声音。更改系统设置后，可停止播放并重新检测。"
        checked = 0
    }
    func refresh() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now-checked > 1 else { return }
        checked = now
        let trusted = AXIsProcessTrusted()
        let mark = state == "notRequired" ? "⚪️" : state == "verified" ? "🟢" : state == "failed" ? "🔴" : "🟡"
        let label = state == "notRequired" ? "无需录音" : state == "verified" ? "取音已验证" : state == "failed" ? "检测失败" : testing ? "检测中" : "待验证"
        let other = trusted ? "🟢" : "🔴"
        let summary = "权限  \(mark)  \(other)"
        guard last != summary + label + sourceName else { return }
        last = summary + label + sourceName
        audio.stringValue = "\(mark) \(sourceName.prefix(17)) · \(label)"
        ax.stringValue = "\(other) 辅助功能 · " + (trusted ? "已允许" : "未允许（可选）")
        app?.access.title = summary
        app?.access.toolTip = audio.stringValue + "\n" + ax.stringValue
    }
    @objc private func settings() {
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }
    @objc private func requestAX() {
        if !AXIsProcessTrusted() {
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary)
        } else {
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
    }
    @objc private func test() {
        guard let app, !testing else { return }
        guard app.session == nil else {
            info.stringValue = "正在播放时自动检查取音。需要单独检测时请先停止播放。"; return
        }
        guard let id = app.input.selectedItem?.representedObject as? String else {
            info.stringValue = "请在主面板刷新并选择正在发声的应用。内置测试音无需取音权限。"; return
        }
        let ids = audioProcesses().filter{$0.appID == id}.map(\.object)
        guard !ids.isEmpty, let q = np_create() else { info.stringValue = "音源未就绪，请刷新并选择正在发声的应用。"; return }
        testing = true
        app.input.isEnabled = false
        app.refreshButton.isEnabled = false
        app.go.isEnabled = false
        app.status.stringValue = "正在检查「\(sourceName)」取音权限，请按系统提示操作…"
        state = "unknown"
        info.stringValue = "正在检测 2 秒，不静音、不保存音频。如出现系统弹窗，请自行确认。"
        checked = 0
        refresh()
        let tap = ProcessTap(ids)
        do {
            _ = try tap.start(queue:q,mute:false)
            DispatchQueue.main.asyncAfter(deadline:.now()+2) {
                tap.stop()
                self.testing = false
                app.input.isEnabled = true
                app.refreshButton.isEnabled = true
                app.go.isEnabled = true
                if np_signal(q) != 0 { self.verified() }
                else { self.info.stringValue = "未收到声音。请确认音源正在播放，或在系统设置中核对录音权限。静音也会导致无法验证。" }
                np_free(q)
                app.status.stringValue = self.state == "verified" ? "「\(self.sourceName)」取音已验证，可以开始播放。" : "未检测到「\(self.sourceName)」的声音。请先播放音源，点「权限」重新检测。"
                self.checked = 0
                self.refresh()
            }
        } catch {
            tap.stop()
            np_free(q)
            testing = false
            app.input.isEnabled = true
            app.refreshButton.isEnabled = true
            app.go.isEnabled = true
            app.status.stringValue = "取音检查失败，请点「权限」查看引导。"
            state = "failed"
            info.stringValue = "检测未成功，请检查音源与系统录音设置。\(error.localizedDescription)"
            checked = 0
            refresh()
        }
    }
}
