// SPDX-License-Identifier: GPL-3.0-only

struct PermissionLights {
    let audio: String
    let accessibility: String

    init(state: String, trusted: Bool) {
        switch state {
        case "verified": audio = "🟢"
        case "failed": audio = "🔴"
        case "notRequired": audio = "⚪️"
        default: audio = "🟡"
        }
        accessibility = trusted ? "🟢" : "🔴"
    }

    var summary: String {
        audio == accessibility ? accessibility : "🟡"
    }
}
