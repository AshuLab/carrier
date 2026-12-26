import Foundation
import Testing
@testable import CarrierCore

private let webcam = AudioDevice(id: 1, uid: "webcam", name: "Webcam")
private let airPods = AudioDevice(id: 2, uid: "pods", name: "AirPods")

@Test func aPickedDeviceIsUsedWhileItIsConnectedAndTheSystemsOtherwise() {
    var devices = AudioDevices(inputs: [webcam, airPods], systemInput: 1)
    #expect(devices.picked(.input, AudioChoice(airPods)) == airPods && devices.system(.input) == webcam)
    #expect(devices.picked(.input, nil) == nil && devices.picked(.output, AudioChoice(airPods)) == nil)
    devices.inputs = [webcam]
    #expect(devices.picked(.input, AudioChoice(airPods)) == nil)
    // connected again, the system gives it another number
    devices.inputs.append(AudioDevice(id: 9, uid: "pods", name: "AirPods"))
    #expect(devices.picked(.input, AudioChoice(airPods))?.id == 9)
}

@Test func aChoiceIsReadBackAndAnEmptyOneIsAutomatic() {
    #expect(AudioChoice(AudioChoice(airPods).text) == AudioChoice(airPods))
    #expect(AudioChoice("") == nil && AudioChoice("pods") == nil)
}

@Test func eachUseHasItsOwnDeviceOnlyWhenTheyAreApart() {
    let suite = "audio-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = AppPreferences(defaults: defaults)
    #expect(preferences.audioChoice(.input, for: .call) == nil)
    preferences.store(AudioChoice(webcam).text, for: Preference.audioInput)
    #expect(preferences.audioChoice(.input, for: .call)?.uid == "webcam" && preferences.audioChoice(.output, for: .call) == nil)
    // apart, both start on the shared one
    preferences.store(false, for: Preference.audioShared)
    #expect(preferences.audioChoice(.input, for: .dictation)?.uid == "webcam")
    preferences.store(AudioChoice(airPods).text, for: Preference.audioCallInput)
    preferences.store("", for: Preference.audioDictationInput)
    #expect(preferences.audioChoice(.input, for: .call)?.uid == "pods" && preferences.audioChoice(.input, for: .dictation) == nil)
    // together again, the shared one, and what each had is kept
    preferences.store(true, for: Preference.audioShared)
    #expect(preferences.audioChoice(.input, for: .call)?.uid == "webcam" && preferences.value(Preference.audioCallInput) != nil)
}
