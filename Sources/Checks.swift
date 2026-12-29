// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import AVFoundation

/// No device selection, no process tap, no microphone and no external audio.
func runChecks() throws {
    for rate in [44100,48000] {
        var buf = [Int16](repeating:0,count:2048)
        np_ticks(&buf,1024,UInt32(rate),0)
        guard buf.contains(where:{ $0 != 0 }), buf.suffix(128).allSatisfy({$0==0}) else {
            throw BarError("Test pulse failed")
        }
        let live = Stream(rate:rate)
        let bytes = buf.withUnsafeBytes { Data($0) }
        live.append(bytes)
        guard live.read(0,4)==Data("RIFF".utf8), live.read(44,44+bytes.count)==bytes else {
            throw BarError("PCM to in-memory WAVE failed")
        }
        live.close()
        let radio = try Radio(rate:rate)
        guard radio.url.hasPrefix("http://127.0.0.1:"), !radio.hasListener() else {
            throw BarError("Temporary endpoint failed")
        }
        for i in 0..<50 {
            np_ticks(&buf,1024,UInt32(rate),UInt64(i*1024))
            try buf.withUnsafeBufferPointer { try radio.append($0.baseAddress!,count:1024) }
        }
        guard radio.frameCount > 32 else { throw BarError("No usable AAC frames") }
        print("PASS  \(rate) Hz, PCM, WAVE and \(radio.frameCount) system AAC packets")
    }
    print("NOT TESTED  Hardware routing, acoustic sync, per-app capture, Music URL handling.")
}

/// Use the actual AVFoundation asset loader. No playback device is opened.
func checkAsset() async throws {
    let q = DispatchQueue(label:"bar.test.asset")
    let rate = 48000
    let source = Stream(rate:rate,queue:q)
    defer { q.sync { source.close() } }
    let expected = q.sync { () -> Data in
        var audio = [Int16](repeating:0,count:2*rate*6)
        np_ticks(&audio,UInt32(rate*6),UInt32(rate),0)
        let pcm = audio.withUnsafeBytes { Data($0) }
        source.append(pcm)
        return pcm
    }
    let asset: AVURLAsset = source.asset
    let playable = try await asset.load(.isPlayable)
    guard playable, let track = try await asset.loadTracks(withMediaType:.audio).first else {
        throw BarError("AVFoundation could not open the live WAVE asset.")
    }
    let reader = try AVAssetReader(asset:asset)
    let output = AVAssetReaderTrackOutput(track:track,outputSettings:nil)
    guard reader.canAdd(output) else {throw BarError("Cannot read the WAVE track.")}
    reader.add(output)
    reader.timeRange = CMTimeRange(start:.zero,duration:CMTime(value:1,timescale:2))
    guard reader.startReading() else {throw BarError("AVAssetReader failed to start.")}
    defer {reader.cancelReading()}
    guard let buffer = output.copyNextSampleBuffer(),
          let block = CMSampleBufferGetDataBuffer(buffer) else {
        throw BarError("No PCM returned by AVAssetReader.")
    }
    let n = min(512, CMBlockBufferGetDataLength(block))
    var bytes = Data(count:n)
    let result = bytes.withUnsafeMutableBytes { (ptr:UnsafeMutableRawBufferPointer) -> OSStatus in
        guard let base = ptr.baseAddress else { return -1 }
        return CMBlockBufferCopyDataBytes(block,atOffset:0,dataLength:n,destination:base)
    }
    guard n > 0, result == 0, bytes == expected.prefix(n) else {
        throw BarError("PCM input and decoded AVFoundation audio differ.")
    }
    print("PASS  AVFoundation recognizes the in-memory stream and reads the original PCM.")
}
