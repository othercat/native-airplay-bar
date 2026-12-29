// SPDX-License-Identifier: GPL-3.0-only
import AppKit

private final class SpeakerRows: NSView {
    override var isFlipped: Bool { true }
}

final class MenuApp: NSObject, NSApplicationDelegate {
    private var session: Session?
    private var panel: NSPanel!
    private var item: NSStatusItem!
    private let source = NSPopUpButton(frame: .zero, pullsDown: false)
    private let speakerList = NSScrollView()
    private let rows = SpeakerRows()
    private var selection = SpeakerSelection()
    private var deviceRefresh: NSButton!
    private var followMusic: Timer?
    private var canRead = false
    private var checking = false
    private var lastFailure: String?
    private let info = NSTextField(wrappingLabelWithString: "")
    private let detail = NSTextField(wrappingLabelWithString: "")
    private var go: NSButton!
    private var refreshButton: NSButton!
    private var copyButton: NSButton!
    private var musicButton: NSButton!
    private var watch: Timer?
    private var sourceID: String?
    private var clipboardVersion: Int?

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName:"airplayaudio",accessibilityDescription:"同播")
        if item.button?.image == nil {item.button?.title = "播"}
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        item.button?.toolTip = "同播 · NativePlayBar"
        buildPanel()
        refresh()
        showPanel()
        followMusic = Timer.scheduledTimer(withTimeInterval:4,repeats:true) { [weak self] _ in
            guard let self, self.panel.isVisible, self.canRead else { return }
            self.loadSpeakers()
        }
    }

    private func buildPanel() {
        panel = NSPanel(contentRect:NSRect(x:0,y:0,width:414,height:458),
                        styleMask:[.titled,.closable,.utilityWindow], backing:.buffered,defer:false)
        panel.isReleasedWhenClosed = false
        panel.title = "同播"
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
        assemble()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    // Uses synthetic rows only. Does not send Apple events or start playback.
    func verifyInterface() throws {
        buildPanel()
        let rows = (0..<16).map { n in
            Speaker(id:String(format:"%016X",n),name:"Speaker",kind:n == 0 ? "computer" : "HomePod",
                    available:n != 15, selected:n == 0)
        }
        canRead = true
        selection.update(rows)
        renderSpeakers()
        guard self.rows.subviews.count == rows.count, self.rows.frame.height > speakerList.contentSize.height,
              let first = self.rows.subviews.first as? NSButton, first.state == .on,
              let second = self.rows.subviews[1] as? NSButton, second.state == .off,
              let offline = self.rows.subviews.last as? NSButton, !offline.isEnabled,
              !copyButton.isEnabled, musicButton.isEnabled else { throw BarError("Invalid speaker list") }
        second.performClick(nil)
        let pair = Set([rows[0].id,rows[1].id])
        selection.update(rows.reversed())
        guard selection.chosen == pair, selection.canApply else { throw BarError("Changed selection on refresh") }
        selection.update(Array(rows.dropFirst()))
        guard !selection.canApply else { throw BarError("Missing speaker silently dropped") }
        selection = SpeakerSelection()
        selection.update(rows)
        selection.toggle(rows[0].id,on:false)
        renderSpeakers()
        guard !musicButton.isEnabled else { throw BarError("Empty handoff was enabled") }
        let script = try MusicRoutes.handoffScript(pair,address:"http://127.0.0.1:10000/\(UUID().uuidString.lowercased()).aac")
        var error: NSDictionary?
        guard script.compileAndReturnError(&error) else { throw BarError("Invalid Music handoff script: \(error ?? [:])") }
        print("PASS  Music script compilation, scrollable list, duplicate names, selection, reordering, offline and missing speakers.")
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
        label("选择要一起播放的声音",20,417,18,true)
        label("音源",20,379,13)
        put(source,70,373,239,30)
        refreshButton = button("刷新",#selector(refresh))
        put(refreshButton,315,373,82,31)
        label("播放端 · 音乐的隔空播放扬声器",20,338,13,true)
        deviceRefresh = button("读取扬声器",#selector(reloadSpeakers))
        put(deviceRefresh,286,332,111,32)
        speakerList.borderType = .bezelBorder
        speakerList.hasVerticalScroller = true
        speakerList.autohidesScrollers = true
        speakerList.drawsBackground = false
        put(speakerList,20,157,374,167)
        speakerList.documentView = rows
        rows.autoresizingMask = [.width]
        info.font = .systemFont(ofSize:12)
        info.textColor = .secondaryLabelColor
        info.maximumNumberOfLines = 3
        put(info,20,102,374,49)
        detail.font = .systemFont(ofSize:12,weight:.medium)
        detail.stringValue = "选好音源和播放端，再交给“音乐”播放。"
        put(detail,20,77,374,22)
        copyButton = button("复制地址",#selector(copyURL))
        copyButton.isEnabled = false
        put(copyButton,14,41,106,33)
        go = button("仅启动流",#selector(toggleSession))
        put(go,119,41,112,33)
        musicButton = button("交给音乐",#selector(openInMusic))
        musicButton.toolTip = "应用勾选的扬声器，并替换“音乐”当前播放的内容。"
        musicButton.keyEquivalent = "\r"
        put(musicButton,254,41,145,33)
        put(button("退出",#selector(quit)),12,5,70,32)
        put(button("隐藏面板",#selector(hidePanel)),298,5,102,32)
        renderSpeakers()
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
        if MusicRoutes.isRunning {
            let target = NSAppleEventDescriptor(bundleIdentifier:"com.apple.Music")
            if AEDeterminePermissionToAutomateTarget(target.aeDesc,typeWildCard,typeWildCard,false) == noErr {
                loadSpeakers()
            }
        }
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

    @objc private func reloadSpeakers() {
        selection = SpeakerSelection()
        lastFailure = nil
        loadSpeakers(explicit:true)
    }

    private func loadSpeakers(explicit: Bool = false) {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        do {
            guard explicit || MusicRoutes.isRunning else { throw BarError("“音乐”已退出。点「读取扬声器」重新打开。") }
            let current = try MusicRoutes.read()
            let changed = current != selection.devices
            selection.update(current)
            let redraw = changed || !canRead || explicit
            canRead = true
            if redraw { renderSpeakers() }
        } catch {
            canRead = false
            lastFailure = error.localizedDescription
            renderSpeakers()
        }
    }

    private func renderSpeakers() {
        rows.subviews.forEach { $0.removeFromSuperview() }
        let speakers = canRead ? selection.devices : []
        let width = speakerList.contentSize.width
        rows.frame = NSRect(x:0,y:0,width:width,height:max(speakerList.contentSize.height,CGFloat(speakers.count)*32+6))
        if speakers.isEmpty {
            let placeholder = NSTextField(wrappingLabelWithString:canRead
                ? "“音乐”暂未发现可用的音频设备。"
                : "点「读取扬声器」，允许同播读取和设置“音乐”的隔空播放设备。")
            placeholder.textColor = .secondaryLabelColor
            placeholder.frame = NSRect(x:18,y:58,width:width-36,height:50)
            rows.addSubview(placeholder)
        }
        let chosen = selection.chosen
        let duplicates = Dictionary(grouping:speakers,by:\.title)
        for (index,d) in speakers.enumerated() {
            var title = d.title
            if let group = duplicates[title], group.count > 1 {
                // Stable numbering even when Music changes the display order.
                let ordinal = group.filter { $0.id < d.id }.count + 1
                title += " (\(ordinal))"
            }
            if !d.available { title += " · 离线" }
            let box = NSButton(checkboxWithTitle:title,target:self,action:#selector(changeSpeaker(_:)))
            box.identifier = NSUserInterfaceItemIdentifier(d.id)
            box.state = chosen.contains(d.id) ? .on : .off
            box.isEnabled = d.available || box.state == .on
            box.toolTip = title
            box.cell?.lineBreakMode = .byTruncatingTail
            box.frame = NSRect(x:10,y:CGFloat(index)*32+4,width:width-28,height:28)
            box.autoresizingMask = [.width]
            rows.addSubview(box)
        }
        updateControls()
    }

    private func updateControls() {
        deviceRefresh.title = canRead ? "重新读取" : "读取扬声器"
        musicButton.isEnabled = canRead && selection.canApply
        if let lastFailure {
            info.stringValue = lastFailure
        } else if !canRead {
            info.stringValue = "也可以点「仅启动流」，复制地址后在“音乐”按 ⌘U 手动打开。"
        } else if selection.chosen.isEmpty {
            info.stringValue = "请至少勾选一个播放端。"
        } else if !selection.canApply {
            info.stringValue = "已勾选的设备不在线。请重新读取或取消离线设备。"
        } else {
            let state = selection.pending == nil ? "“音乐”已选" : "待应用"
            info.stringValue = "\(state) \(selection.chosen.count) 台。交给音乐会应用勾选并替换当前播放。重新读取可恢复“音乐”当前的选择。"
        }
    }

    @objc private func changeSpeaker(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        lastFailure = nil
        selection.toggle(id,on:sender.state == .on)
        if sender.state == .off && selection.devices.contains(where:{ $0.id == id && !$0.available }) {
            sender.isEnabled = false
        }
        updateControls()
    }

    @objc private func openInMusic() {
        guard !checking, canRead, selection.canApply else { return }
        let wanted = selection.chosen
        let startedHere = session == nil
        if startedHere { toggleSession() }
        guard let address = session?.url else { return }
        checking = true
        musicButton.isEnabled = false
        do {
            try MusicRoutes.handoff(wanted,address:address)
            lastFailure = nil
            selection = SpeakerSelection()
        } catch {
            if startedHere { stop() }
            lastFailure = error.localizedDescription
        }
        checking = false
        loadSpeakers(explicit:true)
        if selection.actual != wanted && lastFailure == nil {
            lastFailure = "“音乐”的实际勾选与请求不符，请检查设备连接。"
        }
        updateControls()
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
            try s.start(appID:id)
            go.title = "停止播放"
            source.isEnabled = false
            refreshButton.isEnabled = false
            copyButton.isEnabled = true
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
    }

    private func stop(_ error:String? = nil) {
        watch?.invalidate()
        watch = nil
        session?.stop()
        session = nil
        sourceID = nil
        if let old = clipboardVersion, NSPasteboard.general.changeCount == old {
            NSPasteboard.general.clearContents()
        }
        clipboardVersion = nil
        item.button?.image = NSImage(systemSymbolName:"airplayaudio",accessibilityDescription:"同播")
        source.isEnabled = true
        refreshButton.isEnabled = true
        copyButton.title = "复制地址"
        copyButton.isEnabled = false
        go.title = "仅启动流"
        lastFailure = nil
        updateControls()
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
    do {
        try runChecks()
        exit(0)
    } catch {
        fputs("FAIL  \(error)\n",stderr)
        exit(1)
    }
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
