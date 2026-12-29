// SPDX-License-Identifier: GPL-3.0-only
import Foundation

@main
struct DirectChecks {
    static func main() throws {
        for trusted in [false,true] {
            for (state,expected) in [("verified",trusted ? "🟢" : "🟡"),
                                     ("failed",trusted ? "🟡" : "🔴"),
                                     ("unknown","🟡"),("notRequired","🟡")] {
                precondition(PermissionLights(state:state,trusted:trusted).summary == expected)
            }
        }
        print("PASS  All eight permission light combinations")
        var presets = Presets(["bad":4001,"":0])
        precondition(presets.values.isEmpty)
        precondition(presets.save("A",90) && presets.save("B",-30))
        precondition(!presets.save("A",4001) && !presets.save("C",-1501))
        let saved = try PropertyListEncoder().encode(presets.values)
        let restored = Presets(try PropertyListDecoder().decode([String:Int].self,from:saved))
        precondition(restored.values == ["A":90,"B":-30])
        for rate in [44100,48000] {
            let stream = Stream(rate:rate)
            defer { stream.close() }
            let header = stream.read(0,44)
            precondition(header.count == 44 && header.prefix(4) == Data("RIFF".utf8))
            let format = header.withUnsafeBytes { raw in
                [16,20,22,24,28,32,34].map { i -> Int in
                    if [16,24,28].contains(i) { return Int(raw.loadUnaligned(fromByteOffset:i,as:UInt32.self)) }
                    return Int(raw.loadUnaligned(fromByteOffset:i,as:UInt16.self))
                }
            }
            precondition(format == [16,1,2,rate,rate*4,4,16])
            stream.writePCM(nil,count:rate*4)
            let marker = Data([3,4,5,6])
            stream.append(marker)
            precondition(stream.read(44+rate*4,48+rate*4) == marker)
            stream.writePCM(nil,count:stream.buffer.count-8)
            let last = stream.end
            stream.append(marker)
            stream.append(marker)
            precondition(stream.read(last,last+4) == marker && stream.read(last+4,last+8) == marker)
            precondition(stream.read(stream.end,stream.end+4).isEmpty)
            precondition(stream.read(44,48) == Data(count:4) && stream.lost == 1)
        }
        print("PASS  Named offsets and in-memory stereo WAVE at 44.1/48 kHz")
    }
}
