import AudioToolbox
import CarrierCore
import CoreAudio
import Foundation

/// The audio devices of the Mac, read from Core Audio on any thread.
enum AudioHardware {
    /// Posted when a device comes or goes, or the system changes the one it uses. Whoever listens calls `watch` first.
    static let changed = Notification.Name("carrier.audioDevicesChanged")

    static func watch() { _ = watching }
    private static let watching: Void = {
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDefaultOutputDevice] {
            var address = address(selector)
            AudioObjectAddPropertyListenerBlock(system, &address, DispatchQueue.main) { @Sendable _, _ in NotificationCenter.default.post(name: changed, object: nil) }
        }
    }()

    static func read() -> AudioDevices {
        var address = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return AudioDevices() }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return AudioDevices() }
        var found = AudioDevices(systemInput: number(system, kAudioHardwarePropertyDefaultInputDevice), systemOutput: number(system, kAudioHardwarePropertyDefaultOutputDevice))
        for id in ids where number(id, kAudioDevicePropertyIsHidden) == 0 {
            guard let uid = text(id, kAudioDevicePropertyDeviceUID), let name = text(id, kAudioObjectPropertyName) else { continue }
            // what the system makes for a running engine, which only this process sees
            if name.hasPrefix("CADefaultDeviceAggregate") || name.hasPrefix("VPAUAggregateAudioDevice") { continue }
            let device = AudioDevice(id: id, uid: uid, name: name)
            if hasStreams(id, kAudioObjectPropertyScopeInput) { found.inputs.append(device) }
            if hasStreams(id, kAudioObjectPropertyScopeOutput) { found.outputs.append(device) }
        }
        return found
    }

    /// The device picked for a use; nil for Automatic and while it is not connected.
    static func picked(_ side: AudioSide, for use: AudioUse) -> AudioDevice? {
        AppPreferences().audioChoice(side, for: use).flatMap { read().picked(side, $0) }
    }

    /// Puts an engine's unit on a device. `element` is 1 for the microphone of a unit with voice processing, which holds both, and 0 otherwise.
    static func use(_ device: UInt32, on unit: AudioUnit?, element: AudioUnitElement = 0) throws {
        guard let unit else { throw DictationFailure(.noAudioInput) }
        var device = device
        let status = AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, element, &device, UInt32(MemoryLayout<AudioObjectID>.size))
        guard status == noErr else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    private static let system = AudioObjectID(kAudioObjectSystemObject)

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func number(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32 {
        var address = address(selector), value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : 0
    }

    private static func text(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector), value: Unmanaged<CFString>?, size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private static func hasStreams(_ id: AudioObjectID, _ scope: AudioObjectPropertyScope) -> Bool {
        var address = address(kAudioDevicePropertyStreams, scope), size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }
}
