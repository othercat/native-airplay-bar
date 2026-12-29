// SPDX-License-Identifier: GPL-3.0-only
struct Presets {
    static let bounds = -1500...4000
    private(set) var values: [String:Int]
    init(_ saved:[String:Int]) {
        values = saved.filter { !$0.key.isEmpty && Self.bounds.contains($0.value) }
    }
    mutating func save(_ name:String, _ ms:Int) -> Bool {
        guard !name.isEmpty, name.count <= 64, Self.bounds.contains(ms) else { return false }
        values[name] = ms
        return true
    }
}
