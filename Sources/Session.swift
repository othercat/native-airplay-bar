// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import CoreAudio

/// One producer, one native player. No second local output or delay correction.
final class Session {
    private let work = DispatchQueue(label:"bar.feed",qos:.userInitiated)
    private let fifo: OpaquePointer
    private var tap: ProcessTap?
    private var timer: DispatchSourceTimer?
    private var radio: Radio?
    private var rate = 48000
    private var frame: UInt64 = 0
    private var begin: TimeInterval = 0
    private var lastRead: TimeInterval = 0
    private var lastMessage: TimeInterval = 0
    private var lastSignal: TimeInterval = 0
    private var test = false
    private var listener = false
    private var closed = false
    private var samples = [Int16](repeating:0,count:16384)
    var status: ((String,Bool)->Void)?
    var url: String? { radio?.url }

    init() throws {
        guard let q = np_create() else { throw BarError("内存不足。") }
        fifo = q
    }

    func start(appID: String?) throws {
        test = appID == nil
        if let id = appID {
            guard id != Bundle.main.bundleIdentifier, id != "com.apple.Music" else {
                throw BarError("音源不能是当前播放器。")
            }
            let ids = audioProcesses().filter { $0.appID == id }.map(\.object)
            let source = ProcessTap(ids)
            tap = source
            rate = try source.start(queue:fifo)
        }
        radio = try Radio(rate:rate)
        begin = ProcessInfo.processInfo.systemUptime
        lastRead = begin
        let t = DispatchSource.makeTimerSource(queue:work)
        timer = t
        t.schedule(deadline:.now(), repeating:.milliseconds(10), leeway:.milliseconds(2))
        t.setEventHandler { [weak self] in self?.feed() }
        t.resume()
    }

    private func feed() {
        guard !closed else {return}
        let now = ProcessInfo.processInfo.systemUptime
        if let radio { listener = radio.hasListener() }
        if np_signal(fifo) != 0 { lastSignal = now }
        if np_overrun(fifo) != 0 {
            notify("音频输入积压，已停止取音。",failed:true)
            return
        }
        let n: Int
        if test {
            let due = Int((now-begin) * Double(rate)) - Int(frame)
            n = max(0,min(8192,due))
            np_ticks(&samples,UInt32(n),UInt32(rate),frame)
        } else {
            let read = Int(np_pull(fifo,&samples,8192))
            if read > 0 {
                lastRead = now
                n = read
            } else if now-lastRead > 0.12 {
                // Keep the player alive through gaps between tracks.
                n = rate / 100
                samples.withUnsafeMutableBufferPointer { $0.baseAddress?.update(repeating:0,count:2*n) }
            } else { n = 0 }
        }
        if n > 0 {
            frame += UInt64(n)
            if let relay = radio, listener {
                do {
                    try samples.withUnsafeBufferPointer { p in
                        if let ptr = p.baseAddress { try relay.append(ptr,count:n) }
                    }
                } catch { notify(error.localizedDescription,failed:true); return }
            }
        }
        if now - lastMessage > 0.75 {
            lastMessage = now
            let source = test ? "每秒一次测试音" : (now-lastSignal < 2 ? "已收到应用声音" : "等待应用发声或录音授权")
            let target = listener ? "本机客户端已连接" : "等待“音乐”打开流"
            let format = rate == 44100 ? "44.1" : "48"
            notify("\(source) · \(target) · \(format) kHz",failed:false)
        }
    }

    private func notify(_ text:String,failed:Bool) {
        if failed { closed = true }
        DispatchQueue.main.async { [weak self] in self?.status?(text,failed) }
    }

    func stop(){
        status = nil
        tap?.stop()
        tap = nil
        timer?.cancel()
        timer = nil
        work.sync {
            closed = true
            radio = nil
        }
    }

    deinit { np_free(fifo) }
}
