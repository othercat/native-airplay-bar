// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import AVKit
import CoreAudio

final class DirectApp: NSObject, NSApplicationDelegate {
    var players = [AVPlayer]()
    var player:AVPlayer { players[0] }
    var configured = [String]()
    var routing = false
    var scheduled = false
    var controlPort: CFMessagePort?
    let permissions = PermissionPanel()
    let access = NSButton(title:"权限",target:nil,action:nil)
    let control = NSButton(checkboxWithTitle:"允许本机 MCP",target:nil,action:nil)
    static let routeHint = "只选远端音箱，本机用下方开关"
    let groupLabel = NSTextField(labelWithString:DirectApp.routeHint)
    #if canImport(Sparkle)
    let updates = Updates()
    #endif
    let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:436,height:444),styleMask:[.titled,.closable,.utilityWindow],backing:.buffered,defer:false)
    let picker = AVRoutePickerView()
    let status = NSTextField(wrappingLabelWithString:"先开始播放，再从隔空播放面板选择目标音箱。")
    let meter = NSTextField(wrappingLabelWithString:"")
    let input = NSPopUpButton()
    let mirror = NSButton(checkboxWithTitle:"同时播放 Mac 内置扬声器",target:nil,action:nil)
    let mirrorKey = "playBuiltInSpeakers"
    let preset = NSPopUpButton()
    let name = NSTextField(string:"")
    let delay = NSTextField(string:"0")
    let step = NSStepper()
    let hint = NSTextField(labelWithString:"正值让 Mac 更晚响，负值让 Mac 更早响。")
    let refreshButton = NSButton(title:"刷新",target:nil,action:nil)
    var presets = Presets(UserDefaults.standard.dictionary(forKey:"deviceOffsets") as? [String:Int] ?? [:])
    var session: Session?
    var item: NSStatusItem!
    var go: NSButton!
    var offset = 0
    var lastWatch = 0.0
    var lastPlaying = 0.0
    func put(_ view:NSView,_ x:Int,_ y:Int,_ w:Int,_ h:Int) {
        view.frame = NSRect(x:x,y:y,width:w,height:h)
        panel.contentView!.addSubview(view)
    }
    func applicationDidFinishLaunching(_ n:Notification) {
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName:"airplayaudio",accessibilityDescription:"同播")
        item.button?.toolTip = "同播 · NativePlayDirect"
        item.button?.target = self
        item.button?.action = #selector(show)
        panel.title = "同播 · 独立版"
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.isReleasedWhenClosed = false
        players = [AVPlayer()]
        picker.player = player
        access.target = self
        access.action = #selector(showPermissions)
        put(access,16,400,134,32)
        control.target = self
        control.action = #selector(changeControl)
        control.toolTip = "记住这项选择。开启时，同一用户下的本机程序可以控制音源和播放。"
        put(control,159,401,147,28)
        #if canImport(Sparkle)
        if Updates.personal {
            let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
            panel.title = "同播 · 个人版 " + version
        }
        let updateButton = NSButton(title:"检查更新",target:updates,action:#selector(Updates.check(_:)))
        if Updates.personal, let last = UserDefaults.standard.dictionary(forKey:"personalLastDownload") as? [String:String],
           last["build"] == Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String,
           let bytes = last["bytes"] {
            let kind = last["kind"] == "delta" ? "增量包" : "完整包"
            updateButton.toolTip = "此版本上次下载了\(kind)，共 \(bytes) 字节。"
        }
        put(updateButton,319,400,101,32)
        #endif
        let separator = NSBox()
        separator.boxType = .separator
        put(separator,18,389,400,1)
        input.target = self
        input.action = #selector(changedSource)
        picker.isRoutePickerButtonBordered = true
        picker.toolTip = "只选远端音箱。选本机会把主播放切回 Mac，同时开启内置扬声器可能出现重音。"
        put(input,16,350,314,30)
        refreshButton.target = self
        refreshButton.action = #selector(refresh)
        put(refreshButton,338,350,82,30)
        put(groupLabel,20,310,298,22)
        put(picker,338,305,82,34)
        mirror.target = self
        mirror.action = #selector(changeOutput)
        mirror.state = UserDefaults.standard.bool(forKey:mirrorKey) ? .on : .off
        mirror.toolTip = "始终保留此选择。若隔空播放也选了本机，可能听到重音。"
        put(mirror,18,269,400,26)
        preset.target = self
        preset.action = #selector(loadPreset)
        put(preset,16,221,146,30)
        name.placeholderString = "自定设备名称"
        name.setAccessibilityLabel("设备预设名称")
        put(name,170,225,155,24)
        put(NSButton(title:"保存预设",target:self,action:#selector(savePreset)),331,221,89,30)
        updatePresets()
        put(NSTextField(labelWithString:"Mac 偏移 (ms)"),20,184,112,22)
        delay.alignment = .right
        delay.setAccessibilityLabel("本机偏移毫秒")
        delay.target = self
        delay.action = #selector(applyOffset)
        put(delay,139,183,78,24)
        step.minValue = Double(Presets.bounds.lowerBound)
        step.maxValue = Double(Presets.bounds.upperBound)
        step.valueWraps = false
        step.target = self
        step.action = #selector(nudge)
        put(step,219,179,25,30)
        put(NSButton(title:"应用",target:self,action:#selector(applyOffset)),250,179,80,30)
        put(NSButton(title:"归零",target:self,action:#selector(zero)),338,179,82,30)
        hint.font = .systemFont(ofSize:12)
        hint.textColor = .secondaryLabelColor
        put(hint,20,148,395,22)
        put(status,20,102,396,40)
        meter.font = .monospacedDigitSystemFont(ofSize:12,weight:.regular)
        put(meter,20,50,396,48)
        go = NSButton(title:"开始播放",target:self,action:#selector(toggle))
        put(go,16,12,124,32)
        put(NSButton(title:"隐藏",target:panel,action:#selector(NSWindow.orderOut(_:))),250,12,80,32)
        put(NSButton(title:"退出",target:NSApp,action:#selector(NSApplication.terminate(_:))),338,12,82,32)
        refresh()
        permissions.attach(self)
        restoreControl()
        panel.center()
        show()
        let timer = Timer(timeInterval:0.1,repeats:true) { [weak self] _ in self?.observe() }
        RunLoop.main.add(timer,forMode:.common)
    }

    @objc func show() { panel.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true) }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        show()
        return true
    }
    func updatePresets() {
        preset.removeAllItems()
        preset.addItem(withTitle:"自定偏移")
        for key in presets.values.keys.sorted() {
            preset.menu!.addItem(withTitle:key,action:nil,keyEquivalent:"").representedObject = key
        }
    }
    @objc func loadPreset() {
        let key = preset.selectedItem?.representedObject as? String ?? ""
        name.stringValue = key
        setOffset(presets.values[key] ?? 0)
    }
    @objc func savePreset() {
        let key = name.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
        guard let value = Int(delay.stringValue), presets.save(key,value) else {
            hint.stringValue = "名称需为 1–64 个字符，偏移范围为 −1500 到 4000 ms。"; return
        }
        UserDefaults.standard.set(presets.values,forKey:"deviceOffsets")
        updatePresets()
        preset.selectItem(at:preset.indexOfItem(withRepresentedObject:key))
        setOffset(value)
        hint.stringValue = "已保存。切换音箱后请手动选择相应预设。"
    }
    func setOffset(_ value:Int) {
        offset = value
        delay.integerValue = value
        step.integerValue = value
        hint.stringValue = "正值让 Mac 更晚响，负值让 Mac 更早响。"
    }
    @objc func nudge() { setOffset(step.integerValue) }
    @objc func zero() { setOffset(0) }
    @objc func applyOffset() {
        guard let value = Int(delay.stringValue), Presets.bounds.contains(value) else {
            hint.stringValue = "请填写 −1500 到 4000 之间的整数。"
            delay.integerValue = offset
            return
        }
        setOffset(value)
    }
    @objc func changeOutput() {
        // Remote routing and session teardown must not change this preference.
        UserDefaults.standard.set(mirror.state == .on,forKey:mirrorKey)
        guard let s = session else { return }
        do { try s.local.enable(mirror.state == .on) }
        catch { stop("内置输出无法启动，已保留勾选。\(error.localizedDescription)") }
    }
    @objc func refresh() {
        let old = input.selectedItem?.representedObject as? String
        input.removeAllItems()
        input.addItem(withTitle:"测试音 · 每秒一次")
        for app in audioApps(selected:[]) where app.id != "io.github.othercat.native-airplay-bar" && app.id != "com.apple.Music" {
            input.menu!.addItem(withTitle:app.name,action:nil,keyEquivalent:"").representedObject = app.id
            if old == app.id { input.select(input.lastItem) }
        }
        if old != input.selectedItem?.representedObject as? String { permissions.selectSource(probe:false) }
    }
    @objc func toggle() {
        if session != nil { stop("已停止"); return }
        do { try start() } catch { stop(error.localizedDescription) }
    }
    func start() throws {
        guard !routing, !permissions.testing, session == nil else { throw BarError("请等当前操作完成。") }
        do {
            let s = try Session()
            session = s
            s.status = { [weak self] message,failed in
                if failed { self?.stop(message) } else { self?.status.stringValue = message }
            }
            scheduled = false
            try s.start(appID:input.selectedItem?.representedObject as? String,players:players)
            if mirror.state == .on { try s.local.enable(true) }
            lastPlaying = ProcessInfo.processInfo.systemUptime
            go.title = "停止播放"
            input.isEnabled = false
            refreshButton.isEnabled = false
        } catch { stop(error.localizedDescription); throw error }
    }
    func observe() {
        permissions.refresh()
        let prefix = players.count == 1 ? "" : "第 1/\(players.count) 路 · "
        groupLabel.stringValue = prefix + Self.routeHint
        guard let s = session else { return }
        if s.appID != nil && s.receivedAudio { permissions.verified() }
        if players.count > 1 && !scheduled && players.allSatisfy({$0.currentItem?.status == .readyToPlay}) {
            let when = CMClockGetTime(CMClockGetHostTimeClock()) + CMTime(seconds:3,preferredTimescale:600)
            for p in players { p.setRate(1,time:.zero,atHostTime:when) }
            scheduled = true
        }
        s.local.follow(player,offsetMS:offset)
        let now = ProcessInfo.processInfo.systemUptime
        guard now-lastWatch > 0.5 else { return }
        lastWatch = now
        if players.contains(where: { $0.currentItem?.status == .failed || $0.status == .failed }) {
            stop(player.currentItem?.error?.localizedDescription ?? "播放失败"); return
        }
        do { try s.local.validate() } catch { stop(error.localizedDescription); return }
        if let id = s.appID, NSRunningApplication.runningApplications(withBundleIdentifier:id).isEmpty {
            stop("音源已退出，取音已结束。"); return
        }
        if players.allSatisfy({$0.timeControlStatus == .playing}) { lastPlaying = now }
        if now-lastPlaying > 15 { stop("播放器停滞，已恢复直放。请检查路由后重试。"); return }
        let t = player.currentTime().seconds
        let local = s.local.enabled ? "Mac \(offset) ms · 已送 \(s.local.frames) 帧 · 缺帧块 \(s.local.misses)" : "内置扬声器附加输出已关闭。勾选即可开启。"
        meter.stringValue = String(format:"播放器 %.1f s · 缓冲 %.2f s · %.1fx\n",t,s.head-t,player.rate) + local
    }
    func stop(_ message:String) {
        session?.local.stop()
        for p in players { p.pause(); p.replaceCurrentItem(with:nil) }
        session?.stop()
        session = nil
        input.isEnabled = true
        refreshButton.isEnabled = true
        go.title = "开始播放"
        meter.stringValue = ""
        status.stringValue = message
    }
    func applicationWillTerminate(_ n:Notification) { closeControl(); stop("") }
}
if CommandLine.arguments.dropFirst().first == "--mcp" { MCP.serve(); exit(0) }
let app = NSApplication.shared
let delegate = DirectApp()
app.delegate = delegate
app.run()
