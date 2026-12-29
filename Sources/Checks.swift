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
        let radio = try Radio(rate:rate)
        guard radio.url.hasPrefix("http://127.0.0.1:"), !radio.hasListener() else {
            throw BarError("Temporary endpoint failed")
        }
        for i in 0..<50 {
            np_ticks(&buf,1024,UInt32(rate),UInt64(i*1024))
            try buf.withUnsafeBufferPointer { try radio.append($0.baseAddress!,count:1024) }
        }
        guard radio.bitRate == 256000, radio.bitRateStrategy == AVAudioBitRateStrategy_Constant,
              radio.frameCount > 32 else {
            throw BarError("AAC did not produce the expected 256 kbps stream")
        }
        print("PASS  \(rate) Hz, PCM and \(radio.frameCount) system AAC packets")
    }
    print("NOT TESTED  Hardware routing, acoustic sync, per-app capture, Music URL handling.")
}
