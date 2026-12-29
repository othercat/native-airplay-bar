// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import AVKit
import AVFoundation
import CoreAudio

final class MenuApp: NSObject, NSApplicationDelegate {
    private let player = AVPlayer()
    private var session: Session?
    private var panel: NSPanel!
    private var item: NSStatusItem!
    private let source = NSPopUpButton(frame: .zero, pullsDown: false)
    private let target = NSSegmentedControl()
    private let info = NSTextField(wrappingLabelWithString: "")
    private let detail = NSTextField(wrappingLabelWithString: "")
    private let picker = AVRoutePickerView(frame:NSRect(x:0,y:0,width:80,height:34))
    private var go: NSButton!
    private var refreshButton: NSButton!
    private var copyButton: NSButton!
    private var musicButton: NSButton!
    private var watch: Timer?
    private var sourceID: String?
    private var clipboardVersion: Int?
    private var usingMusic: Bool { target.selectedSegment == 1 }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName:"airplayaudio",accessibilityDescription:"同播")
        if item.button?.image == nil {item.button?.title = "播"}
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        item.button?.toolTip = "同播 · NativePlayBar"
        buildPanel()
        refresh()
        modeChanged()
        showPanel()
    }

    private func buildPanel() {
        panel = NSPanel(contentRect:NSRect(x:0,y:0,width:382,height:337),
                        styleMask:[.titled,.closable,.utilityWindow], backing:.buffered,defer:false)
        panel.isReleasedWhenClosed = false
        panel.title = "同播"
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
        assemble()
    }

    // Construct both panel states without showing the picker, tapping an app or opening Music.
    func verifyInterface() throws {
        buildPanel()
        modeChanged()
        guard picker.player === player, !picker.isHidden, copyButton.isHidden, musicButton.isHidden,
              panel.contentView?.bounds.contains(picker.frame) == true else {
            throw BarError("Independent player picker is missing or unbound")
        }
        target.selectedSegment = 1
        modeChanged()
        guard picker.isHidden, !copyButton.isHidden, !musicButton.isHidden,
              !copyButton.isEnabled, !musicButton.isEnabled,
              !copyButton.frame.intersects(musicButton.frame) else {
            throw BarError("Music handoff controls are inconsistent")
        }
        print("PASS  AppKit panel, AVRoutePickerView.player binding and idle Music controls.")
    }

    private func put(_ view:NSView,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat){
        view.frame = NSRect(x:x,y:y,width:w,height:h)
        panel.contentView?.addSubview(view)
    }

    private func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ strong:Bool = false){
        let l = NSTextField(labelWithString:text)
        l.font = .systemFont(ofSize:size,weight:strong ? .semibold : .medium)
        l.textColor = strong ? .labelColor : .secondaryLabelColor
        put(l,x,y,336,size+7)
    }

    private func button(_ title:String,_ action:Selector) -> NSButton {
        let b = NSButton(title:title,target:self,action:action)
        b.bezelStyle = .rounded
        return b
    }

    private func assemble(){
        label("选择要一起播放的声音",20,292,18,true)
        label("音源",20,251,13)
        put(source,72,244,213,30)
        refreshButton = button("刷新",#selector(refresh))
        put(refreshButton,289,243,78,32)
        label("播放端",20,209,13)
        target.segmentCount = 2
        target.setLabel("独立播放器",forSegment:0)
        target.setLabel("“音乐” App",forSegment:1)
        target.setWidth(136,forSegment:0)
        target.setWidth(136,forSegment:1)
        target.trackingMode = .selectOne
        target.selectedSegment = 0
        target.target = self
        target.action = #selector(modeChanged)
        put(target,73,202,289,31)
        let divider = NSBox()
        divider.boxType = .separator
        put(divider,20,186,342,1)
        info.font = .systemFont(ofSize:13)
        info.textColor = .secondaryLabelColor
        info.maximumNumberOfLines = 4
        put(info,20,92,240,82)
        picker.player = player
        picker.isRoutePickerButtonBordered = true
        picker.toolTip = "选择隔空播放扬声器"
        put(picker,275,123,86,36)
        copyButton = button("复制地址",#selector(copyURL))
        put(copyButton,267,98,100,34)
        musicButton = button("交给音乐",#selector(openInMusic))
        musicButton.toolTip = "请系统“音乐”App 打开本机音频流，会替换其中正在播放的内容。"
        put(musicButton,267,135,100,34)
        detail.font = .systemFont(ofSize:12,weight:.medium)
        detail.maximumNumberOfLines = 2
        put(detail,20,51,343,39)
        go = button("开始播放",#selector(toggleSession))
        go.keyEquivalent = "\r"
        put(go,260,10,109,35)
        put(button("退出",#selector(quit)),12,10,70,35)
        put(button("隐藏面板",#selector(hidePanel)),84,10,100,35)
    }

    @objc private func togglePanel(){
        if panel.isVisible { hidePanel() } else { showPanel() }
    }

    @objc private func hidePanel(){ panel.orderOut(nil) }
    private func showPanel(){
        if let w = item.button?.window, let screen = w.screen {
            let rect = screen.visibleFrame
            let x = min(rect.maxX - panel.frame.width - 5,max(rect.minX+5,w.frame.midX-panel.frame.width/2))
            panel.setFrameTopLeftPoint(NSPoint(x:x,y:rect.maxY-5))
        } else { panel.center() }
        NSApplication.shared.activate(ignoringOtherApps:true)
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func refresh() {
        guard session == nil else {return}
        let previous = source.selectedItem?.representedObject as? String
        source.removeAllItems()
        source.addItem(withTitle:"测试音 · 每秒一次")
        var choices = audioApps(selected:[]).filter { $0.id != "com.apple.Music" && $0.id != Bundle.main.bundleIdentifier }
        func netease(_ a:AudioApp) -> Bool {
            let t = (a.name + a.id).lowercased()
            return t.contains("网易云") || t.contains("netease") || t.contains("cloudmusic")
        }
        choices.sort { a,b in
            if netease(a) != netease(b) { return netease(a) }
            if a.playing != b.playing {return a.playing}
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        for app in choices {
            let entry = NSMenuItem(title:(app.playing ? "●  " : "") + app.name,action:nil,keyEquivalent:"")
            entry.representedObject = app.id
            entry.toolTip = app.id
            source.menu?.addItem(entry)
            if previous == app.id {source.select(entry)}
        }
        if previous == nil { source.selectItem(at:0) }
    }

    @objc private func modeChanged(){
        picker.isHidden = usingMusic
        musicButton.isHidden = !usingMusic
        musicButton.isEnabled = usingMusic && session != nil
        copyButton.isHidden = !usingMusic
        copyButton.isEnabled = usingMusic && session != nil
        info.stringValue = usingMusic
            ? "开始后点「交给音乐」，再用“音乐”的隔空播放按钮选两端。也可以复制地址，在“音乐”按 ⌘U 打开流。"
            : "先点开始，再点右侧隔空播放。尝试同时勾选这台 Mac 和 HomePod。若只能单选，停止并换用“音乐” App。"
        detail.textColor = .secondaryLabelColor
        detail.stringValue = "先调低音量。网易云开始播放后，点刷新即可选取。"
    }

    @objc private func openInMusic() {
        guard let address = session?.url, usingMusic,
              address.range(of: #"^http://127\.0\.0\.1:[0-9]{1,5}/[a-f0-9-]{36}\.aac$"#,
                            options:.regularExpression) != nil else { return }
        // Only a fresh app-generated loopback address is accepted. No external URLs.
        let script = NSAppleScript(source:"""
        with timeout of 10 seconds
            tell application id "com.apple.Music"
                activate
                open location "\(address)"
            end tell
        end timeout
        """)
        var error: NSDictionary?
        _ = script?.executeAndReturnError(&error)
        if script == nil || error != nil {
            info.stringValue = "未能自动打开。可点「复制地址」，在“音乐”按 ⌘U 并粘贴，随后用它的隔空播放按钮选两端。"
        }
    }

    @objc private func copyURL(){
        guard let url = session?.url else {return}
        let pb = NSPasteboard.general
        pb.clearContents()
        if pb.setString(url,forType:.string){
            clipboardVersion = pb.changeCount
            copyButton.title = "已复制"
        }
    }

    @objc private func toggleSession(){
        if session != nil { stop(); return }
        let id = source.selectedItem?.representedObject as? String
        do {
            let s = try Session()
            session = s
            sourceID = id
            s.status = { [weak self, weak s] text, failed in
                guard let self, let s, self.session === s else {return}
                if failed { self.stop(text); return }
                self.detail.textColor = .labelColor
                self.detail.stringValue = text
            }
            try s.start(appID:id,music:usingMusic,player:player)
            go.title = "停止播放"
            source.isEnabled = false
            target.isEnabled = false
            refreshButton.isEnabled = false
            musicButton.isEnabled = usingMusic
            copyButton.isEnabled = usingMusic
            item.button?.image = NSImage(systemSymbolName:"waveform.circle.fill",accessibilityDescription:"同播运行中")
            watch = Timer.scheduledTimer(withTimeInterval:2,repeats:true) { [weak self] _ in
                self?.checkState()
            }
        } catch {
            stop((error as? BarError)?.message ?? String(describing:error))
        }
    }

    private func checkState() {
        guard session != nil else {return}
        if let id = sourceID, NSRunningApplication.runningApplications(withBundleIdentifier:id).isEmpty {
            stop("音源已退出，取音已结束。");return
        }
        if !usingMusic {
            if player.status == .failed || player.currentItem?.status == .failed {
                stop(player.currentItem?.error?.localizedDescription ?? "播放器无法打开音频流。请试用“音乐”入口。")
            } else if player.timeControlStatus == .paused {
                player.playImmediately(atRate:1)
            }
        }
    }

    private func stop(_ error:String? = nil) {
        watch?.invalidate()
        watch = nil
        session?.stop()
        session = nil
        sourceID = nil
        player.pause()
        player.replaceCurrentItem(with:nil)
        if let old = clipboardVersion, NSPasteboard.general.changeCount == old {
            NSPasteboard.general.clearContents()
        }
        clipboardVersion = nil
        go.title = "开始播放"
        item.button?.image = NSImage(systemSymbolName:"airplayaudio",accessibilityDescription:"同播")
        source.isEnabled = true
        target.isEnabled = true
        refreshButton.isEnabled = true
        copyButton.title = "复制地址"
        modeChanged()
        if let error {
            detail.stringValue = error
            detail.toolTip = error
            detail.textColor = .systemOrange
        } else { detail.stringValue = "已停止。原应用恢复直接播放。" }
    }

    @objc private func quit() { NSApplication.shared.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { stop() }
}

if CommandLine.arguments.contains("--self-test") {
    DispatchQueue.global().asyncAfter(deadline:.now()+45) {
        fputs("FAIL  Offline check timed out.\n",stderr)
        exit(1)
    }
    Task {
        do {
            try runChecks()
            try await checkAsset()
            exit(0)
        } catch {
            fputs("FAIL  \(error)\n",stderr)
            exit(1)
        }
    }
    RunLoop.main.run()
    exit(1)
}

let app = NSApplication.shared
let menu = MenuApp()
app.setActivationPolicy(.accessory)
if CommandLine.arguments.contains("--check-ui") {
    do {
        try menu.verifyInterface()
        exit(0)
    } catch {
        fputs("FAIL  \(error)\n",stderr)
        exit(1)
    }
}
app.delegate = menu
app.run()
