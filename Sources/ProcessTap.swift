// SPDX-License-Identifier: MIT
// Adapted from jgarms/airlift. Copyright (c) 2026 Jess Garms. MIT, see Licenses/airlift.txt.
import AudioToolbox
import AVFoundation
import CoreAudio
import Foundation

final class ProcessTap {
    private let processObjects: [AudioObjectID]
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    init(_ ids: [AudioObjectID]) { processObjects = ids }

    func start(queue: OpaquePointer) throws -> Int {
        guard !processObjects.isEmpty else { throw BarError("请先在网易云 App 播放，再刷新音源。") }
        let tapDescription = CATapDescription(stereoMixdownOfProcesses:processObjects)
        tapDescription.uuid = UUID()
        tapDescription.muteBehavior = .mutedWhenTapped
        tapDescription.name = "NativePlayBar"
        tapDescription.isPrivate = true

        try check(AudioHardwareCreateProcessTap(tapDescription, &tapID), "AudioHardwareCreateProcessTap")

        var streamDescription = try tapID.read(
            kAudioTapPropertyFormat,
            initialValue: AudioStreamBasicDescription()
        )
        let rate = Int(streamDescription.mSampleRate.rounded())
        guard streamDescription.mFormatID == kAudioFormatLinearPCM,
              (streamDescription.mFormatFlags & kAudioFormatFlagIsFloat) != 0,
              streamDescription.mBitsPerChannel == 32,
              streamDescription.mChannelsPerFrame == 2,
              rate >= 8000 && rate <= 192000 else {
            throw BarError("取音格式不兼容。请先将系统输出切回内置扬声器。")
        }
        let output = try AudioObjectID.system.read(kAudioHardwarePropertyDefaultOutputDevice,
                                                   initialValue: AudioObjectID(kAudioObjectUnknown))
        let outputUID = try output.readString(kAudioDevicePropertyDeviceUID)
        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: "NativePlayBar Input",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [
                [kAudioSubDeviceUIDKey: outputUID]
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapDriftCompensationKey: true,
                    kAudioSubTapUIDKey: tapDescription.uuid.uuidString,
                ]
            ],
        ]
        try check(
            AudioHardwareCreateAggregateDevice(description as CFDictionary, &aggregateID),
            "AudioHardwareCreateAggregateDevice"
        )

        try check(
            AudioDeviceCreateIOProcIDWithBlock(&ioProcID, aggregateID, nil) { _, input, _, _, _ in
                np_receive(queue, input)
            },
            "AudioDeviceCreateIOProcIDWithBlock"
        )
        try check(AudioDeviceStart(aggregateID, ioProcID), "AudioDeviceStart")
        return rate
    }

    func stop() {
        if aggregateID != kAudioObjectUnknown, let ioProcID {
            AudioDeviceStop(aggregateID, ioProcID)
            AudioDeviceDestroyIOProcID(aggregateID, ioProcID)
            self.ioProcID = nil
        }
        if aggregateID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregateID)
            aggregateID = .init(kAudioObjectUnknown)
        }
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = .init(kAudioObjectUnknown)
        }
    }

    deinit {
        stop()
    }
}
