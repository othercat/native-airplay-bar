// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import CoreAudio

struct BarError: LocalizedError {
    let message: String
    init(_ message:String){ self.message = message }
    var errorDescription: String? { message }
}
