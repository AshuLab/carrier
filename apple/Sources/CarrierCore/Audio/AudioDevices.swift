import Foundation

public enum AudioSide: Sendable { case input, output }
public enum AudioUse: Sendable { case dictation, call }

/// A microphone or a speaker: `id` is the system's for now, `uid` the one that lasts between connections.
public struct AudioDevice: Equatable, Sendable {
    public let id: UInt32
    public let uid: String
    public let name: String
    public init(id: UInt32, uid: String, name: String) { (self.id, self.uid, self.name) = (id, uid, name) }
}

/// The device the person picked, with its name to say which one is missing when it is not connected. Kept as `uid`, a line break and the name; an empty text is Automatic.
public struct AudioChoice: Equatable, Sendable {
    public let uid: String
    public let name: String

    public init(_ device: AudioDevice) { (uid, name) = (device.uid, device.name) }
    public init?(_ text: String) {
        let parts = text.split(separator: "\n", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        (uid, name) = (parts[0], parts[1])
    }
    public var text: String { uid + "\n" + name }
}

/// What is connected, and what the system uses.
public struct AudioDevices: Equatable, Sendable {
    public var inputs: [AudioDevice]
    public var outputs: [AudioDevice]
    public var systemInput: UInt32
    public var systemOutput: UInt32

    public init(inputs: [AudioDevice] = [], outputs: [AudioDevice] = [], systemInput: UInt32 = 0, systemOutput: UInt32 = 0) {
        (self.inputs, self.outputs, self.systemInput, self.systemOutput) = (inputs, outputs, systemInput, systemOutput)
    }

    public func all(_ side: AudioSide) -> [AudioDevice] { side == .input ? inputs : outputs }
    public func system(_ side: AudioSide) -> AudioDevice? { all(side).first { $0.id == (side == .input ? systemInput : systemOutput) } }
    /// The picked one; nil for Automatic and while it is not connected, when the system's is used.
    public func picked(_ side: AudioSide, _ choice: AudioChoice?) -> AudioDevice? { choice.flatMap { choice in all(side).first { $0.uid == choice.uid } } }
}

extension AppPreferences {
    /// What the person picked for a use: the shared device, or the use's own once they are apart, which is the shared one until it is picked.
    public func audioChoice(_ side: AudioSide, for use: AudioUse) -> AudioChoice? {
        let shared = value(side == .input ? Preference.audioInput : Preference.audioOutput)
        guard value(Preference.audioShared) == false else { return AudioChoice(shared) }
        let own = switch (use, side) {
        case (.dictation, .input): Preference.audioDictationInput
        case (.dictation, .output): Preference.audioDictationOutput
        case (.call, .input): Preference.audioCallInput
        case (.call, .output): Preference.audioCallOutput
        }
        return AudioChoice(value(own) ?? shared)
    }
}
