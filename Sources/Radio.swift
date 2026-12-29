// SPDX-License-Identifier: GPL-3.0-only
import AVFoundation
import Foundation

/// Loopback-only path to macOS Music's own speaker picker.
/// All use except setup/destruction runs on the audio worker's serial queue.
final class Radio {
    let url: String
    private let server: OpaquePointer
    private let converter: AVAudioConverter
    private let input: AVAudioPCMBuffer
    private let output: AVAudioCompressedBuffer
    private let rate: UInt32
    private var pending = 0
    private(set) var frameCount = 0
    var bitRate: Int { converter.bitRate }
    var bitRateStrategy: String? { converter.bitRateStrategy }

    init(rate: Int) throws {
        guard rate == 44100 || rate == 48000 else {
            throw BarError("“音乐”入口只支持 44.1 和 48 kHz，请先切回内置扬声器。")
        }
        let settings: [String:Any] = [AVFormatIDKey:kAudioFormatMPEG4AAC,
            AVSampleRateKey:Double(rate), AVNumberOfChannelsKey:2]
        guard let source = AVAudioFormat(standardFormatWithSampleRate:Double(rate), channels:2),
              let dest = AVAudioFormat(settings:settings),
              let encoder = AVAudioConverter(from:source,to:dest),
              let buffer = AVAudioPCMBuffer(pcmFormat:source,frameCapacity:1024) else {
            throw BarError("系统未能建立 AAC 编码器。")
        }
        // AVAudioFormat alone does not configure the AAC encoder's bit rate.
        encoder.bitRateStrategy = AVAudioBitRateStrategy_Constant
        encoder.bitRate = 256000
        let key = UUID().uuidString.lowercased()
        guard let socket = key.withCString({np_local_open($0)}) else {
            throw BarError("无法建立仅限本机访问的临时音频流。")
        }
        self.server = socket
        self.url = "http://127.0.0.1:\(np_local_port(socket))/\(key).aac"
        self.converter = encoder
        self.input = buffer
        self.rate = UInt32(rate)
        self.output = AVAudioCompressedBuffer(format:dest,packetCapacity:4,maximumPacketSize:8192)
    }

    func hasListener() -> Bool { np_local_poll(server) > 0 }

    func append(_ p: UnsafePointer<Int16>, count: Int) throws {
        guard let data = input.floatChannelData else { throw BarError("无法分配音频缓冲。") }
        var i = 0
        while i < count {
            let n = min(1024-pending,count-i)
            for j in 0..<n {
                data[0][pending+j] = Float(p[2*(i+j)]) / 32768
                data[1][pending+j] = Float(p[2*(i+j)+1]) / 32768
            }
            pending += n
            i += n
            if pending < 1024 { break }
            input.frameLength = 1024
            pending = 0
            var used = false
            var error: NSError?
            output.packetCount = 0
            output.byteLength = 0
            let result = converter.convert(to: output, error: &error) { [input] _, status in
                if used {
                    status.pointee = .noDataNow
                    return nil
                }
                used = true
                status.pointee = .haveData
                return input
            }
            if result == .error { throw BarError(error?.localizedDescription ?? "AAC 转换失败") }
            let bytes = output.data.assumingMemoryBound(to: UInt8.self)
            if let packets = output.packetDescriptions {
                for k in 0..<Int(output.packetCount) {
                    let desc = packets[k]
                    let pos = Int(desc.mStartOffset)
                    if pos >= 0 && pos + Int(desc.mDataByteSize) <= Int(output.byteLength) {
                        frameCount += 1
                        np_local_packet(server,bytes.advanced(by:pos),desc.mDataByteSize,rate)
                    }
                }
            } else if output.packetCount == 1 {
                frameCount += 1
                np_local_packet(server,bytes,output.byteLength,rate)
            }
        }
    }

    deinit { np_local_close(server) }
}
