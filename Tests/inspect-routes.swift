// SPDX-License-Identifier: GPL-3.0-only
// Read-only HAL inventory. No device names, identifiers or route changes.
import CoreAudio
import Foundation

func list(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
          _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) throws -> [AudioObjectID] {
    var address = AudioObjectPropertyAddress(mSelector:selector,mScope:scope,mElement:kAudioObjectPropertyElementMain)
    var size: UInt32 = 0
    let status = AudioObjectGetPropertyDataSize(object,&address,0,nil,&size)
    guard status == noErr else { throw NSError(domain:NSOSStatusErrorDomain,code:Int(status)) }
    if size == 0 { return [] }
    var values = [UInt32](repeating:0,count:Int(size)/MemoryLayout<UInt32>.size)
    let read = AudioObjectGetPropertyData(object,&address,0,nil,&size,&values)
    guard read == noErr else { throw NSError(domain:NSOSStatusErrorDomain,code:Int(read)) }
    return Array(values.prefix(Int(size)/MemoryLayout<UInt32>.size))
}

let system = AudioObjectID(kAudioObjectSystemObject)
let outputs = try list(system,kAudioHardwarePropertyDevices).filter {
    try !list($0,kAudioDevicePropertyStreams,kAudioDevicePropertyScopeOutput).isEmpty
}
let transports = try outputs.map { try list($0,kAudioDevicePropertyTransportType).first }
print("HAL outputs",outputs.count,"built-in",transports.filter{$0==kAudioDeviceTransportTypeBuiltIn}.count,
      "AirPlay",transports.filter{$0==kAudioDeviceTransportTypeAirPlay}.count)
let managers = try list(system,kAudioHardwarePropertyTransportManagerList)
let airplay = try managers.filter {
    try list($0,kAudioTransportManagerPropertyTransportType).first == kAudioDeviceTransportTypeAirPlay
}
let endpoints = try airplay.flatMap { try list($0,kAudioTransportManagerPropertyEndPointList) }
print("Transport managers",managers.count,"AirPlay managers",airplay.count,"AirPlay endpoints",endpoints.count)
