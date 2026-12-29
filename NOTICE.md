# Third-party notices

NativePlayBar as a combined work is distributed under GNU GPL version 3 only. See [LICENSE](LICENSE). Files derived from the two projects listed below retain their MIT notices and may also be used separately under their respective MIT licenses.

| Upstream | Incorporated source | Local changes |
| --- | --- | --- |
| [bymaer/airsync v0.4.13](https://github.com/bymaer/airsync/tree/v0.4.13) · [MIT notice](Licenses/airsync.txt) | Sources/Apps.swift, property readers from Sources/CoreAudioHelpers.swift, Sources/Stream.swift | Combined process discovery in Applications.swift, removed unused helpers and adapted the in-memory URL scheme in Direct/Stream.swift. |
| [jgarms/airlift](https://github.com/jgarms/airlift/tree/1dddddcde6c489b084416af35b38298b107107c0) · [MIT notice](Licenses/airlift.txt) | Parts of Sources/airlift/CoreAudioHelpers.swift and ProcessTap.swift | Kept property helpers in TapHelpers.swift. Adapted ProcessTap.swift to multiple process IDs and a C capture queue. No private routing code is used. |

Preview packages include [Sparkle](https://github.com/sparkle-project/Sparkle) 2.11.1. The upstream copyright and license text is included in Contents/Resources/Licenses/Sparkle.txt.

Apple, AirPlay, HomePod, macOS and NetEase Cloud Music are names of their respective owners. This independent experiment is unaffiliated with Apple or NetEase.
