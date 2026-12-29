// SPDX-License-Identifier: GPL-3.0-only
import Foundation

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
