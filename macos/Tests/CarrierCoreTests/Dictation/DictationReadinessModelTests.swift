import Testing
@testable import CarrierCore

private func readiness(
    enabled: Bool = true, microphone: MicrophonePermission = .allowed, trusted: Bool = true, global: Bool = true, model: DictationModelReadiness = .ready("Apple")
) -> DictationReadiness {
    dictationReadiness(enabled: enabled, microphone: microphone, accessibilityTrusted: trusted, globalOn: global, model: model,
        bundle: english.bundle, locale: english.locale
    )
}

@Test func everythingInPlaceIsReadyToDictateAndSaysNothingIsWrong() {
    let now = readiness()
    #expect(now.tone == .ready && now.title == "Ready to dictate" && now.notes.isEmpty)
    #expect(now.items.map(\.title) == ["Microphone", "Accessibility", "Apple"] && now.items.allSatisfy { $0.mark == .ok && $0.fix == nil })
}

@Test func withDictationOffNothingIsCheckedAndTheCardSaysItIsOff() {
    let off = readiness(enabled: false, microphone: .denied, trusted: false)
    #expect(off.tone == .off && off.title == "Dictation is off" && off.items.isEmpty && off.notes.count == 1)
}

@Test func accessibilityOnlyMattersWhileDictatingInAnyAppIsOn() {
    let missing = readiness(trusted: false)
    #expect(missing.tone == .attention && missing.title == "Ready, with one thing to fix")
    #expect(missing.items[1].mark == .attention && missing.items[1].fix == .openAccessibilitySettings)
    #expect(missing.notes == ["Without Accessibility the text goes to the clipboard instead of being pasted."])
    // with the shortcut off nothing is pasted into another app: the permission is shown, not asked for
    let notNeeded = readiness(trusted: false, global: false)
    #expect(notNeeded.tone == .ready && notNeeded.items[1].mark == .off && notNeeded.items[1].fix == nil && notNeeded.items[1].state == "Not allowed")
}

