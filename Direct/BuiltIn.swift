// SPDX-License-Identifier: GPL-3.0-only
import AVFoundation
import CoreAudio

// Leave the system output alone. Bind the second output to the built-in HAL
// device only, with the same clock rate as the process tap.
final class BuiltIn {
    let device: AudioObjectID
    let rate: Int
    let latency: Double
    let memory: OpaquePointer
    private var io: AudioDeviceIOProcID?
    private(set) var enabled = false
    private(set) var offset = 0
    var frames: UInt64 { monitor_frames(memory) }
    var misses: UInt64 { monitor_misses(memory) }

    init() throws {
        let id = caGet(systemObject,kAudioHardwarePropertyDefaultOutputDevice,UInt32(0))
        let streams = caList(id,kAudioDevicePropertyStreams,scope:kAudioDevicePropertyScopeOutput)
        guard caGet(id,kAudioDevicePropertyTransportType,UInt32(0)) == kAudioDeviceTransportTypeBuiltIn,
              streams.count == 1, let stream = streams.first else {
            throw BarError("请先让系统输出使用 Mac 内置扬声器。")
        }
        let fmt = try stream.read(kAudioStreamPropertyVirtualFormat,initialValue:AudioStreamBasicDescription())
        guard [44100,48000].contains(fmt.mSampleRate), fmt.mFormatID == kAudioFormatLinearPCM,
              fmt.mChannelsPerFrame == 2, fmt.mBytesPerFrame == 8, fmt.mBitsPerChannel == 32,
              fmt.mFormatFlags & (kAudioFormatFlagIsFloat | kAudioFormatFlagIsNonInterleaved | kAudioFormatFlagIsBigEndian) == kAudioFormatFlagIsFloat
        else { throw BarError("内置输出需要 44.1 或 48 kHz 双声道 Float32。") }
        device = id
        rate = Int(fmt.mSampleRate)
        let deviceDelay = caGet(id,kAudioDevicePropertyLatency,scope:kAudioDevicePropertyScopeOutput,UInt32(0))
        latency = (Double(deviceDelay) + Double(caGet(stream,kAudioStreamPropertyLatency,UInt32(0)))) / fmt.mSampleRate
        guard let buffer = monitor_create(UInt32(rate)) else { throw BarError("无法分配本机音频缓存。") }
        memory = buffer
    }

    func validate() throws {
        guard caGet(systemObject,kAudioHardwarePropertyDefaultOutputDevice,UInt32(0)) == device,
              caGet(device,kAudioDevicePropertyNominalSampleRate,Double(0)) == Double(rate)
        else { throw BarError("系统输出或采样率已变化，请重新开始。") }
    }

    func enable(_ on:Bool) throws {
        if !on { stop(); return }
        if enabled { return }
        try validate()
        let buffer = memory
        try check(AudioDeviceCreateIOProcIDWithBlock(&io,device,nil) { _,_,_,output,time in
            monitor_render(buffer,time.pointee.mHostTime,output)
        },"创建内置输出")
        do {
            try check(AudioDeviceStart(device,io),"启动内置输出")
            enabled = true
        } catch { stop(); throw error }
    }

    func follow(_ player:AVPlayer, offsetMS:Int) {
        offset = offsetMS
        guard enabled, let base = player.currentItem?.timebase, player.timeControlStatus == .playing,
              CMTimebaseGetEffectiveRate(base) > 0 else { monitor_pause(memory); return }
        let clock = CMClockGetHostTimeClock()
        let host = CMClockGetTime(clock)
        let media = CMSyncConvertTime(host,from:clock,to:base)
        monitor_anchor(memory,host.seconds,media.seconds+latency,Int32(offsetMS))
    }

    func stop() {
        monitor_pause(memory)
        if let io {
            AudioDeviceStop(device,io)
            AudioDeviceDestroyIOProcID(device,io)
            self.io = nil
        }
        enabled = false
    }

    deinit { stop(); monitor_free(memory) }
}
