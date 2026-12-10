import CarrierCore
import CarrierUI
import SwiftUI

/// The Sounds group of the page: a start and an end sound of the global dictation, each one of macOS's own, a play button next to it and a switch, and one
/// volume for both. Moving the volume plays the Start sound at the new level, at most every 0.15 s and always at the last one. With Dictation off the group
/// is drawn at 40%.
struct SoundsGroup: View {
    @AppStorage(Preference.dictationSoundStartOn) private var startOn
    @AppStorage(Preference.dictationSoundStart) private var start
    @AppStorage(Preference.dictationSoundEndOn) private var endOn
    @AppStorage(Preference.dictationSoundEnd) private var end
    @AppStorage(Preference.dictationSoundVolume) private var volume
    @State private var sample = VolumeSample()

    var body: some View {
        SettingsGroup(id: "sounds", title: Copy.dictationGroupSounds(), footer: Copy.dictationSoundsFooter()) {
            soundRow(id: "start-sound", Copy.dictationStartSound(), detail: Copy.dictationStartSoundDetail(), on: $startOn, name: $start, first: true)
            soundRow(id: "end-sound", Copy.dictationEndSound(), detail: Copy.dictationEndSoundDetail(), on: $endOn, name: $end)
            SettingsTabRow(id: "volume", title: Copy.dictationVolume(), detail: Copy.dictationVolumeDetail()) {
                ValueSlider(
                    value: Binding(get: { Double(volume) }, set: { moveVolume(to: Int($0.rounded())) }), range: 0...100, step: 1,
                    shown: Copy.terminalLookPercent(percent: String(volume)), name: Copy.dictationVolume(), spoken: Copy.dictationVolumePercent(volume: volume)
                )
                .frame(width: settingsSliderWidth)
            }
        }
    }

    private func moveVolume(to new: Int) {
        guard new != volume else { return }
        volume = new
        sample.play(start, volume: new)
    }

    private func soundRow(id: String, _ title: String, detail: String, on: Binding<Bool>, name: Binding<String>, first: Bool = false) -> some View {
        SettingsTabRow(id: id, title: title, detail: detail, first: first) {
            HStack(spacing: Tokens.Space.s8) {
                ChoicePopUp(label: title, options: dictationSoundChoices.map { (value: $0, title: $0) }, selection: name)
                IconButton(icon: .playFilled, name: Copy.dictationPlay(title: title)) { DictationSoundPlayer.play(SoundToPlay(name: name.wrappedValue, volume: Double(volume) / 100)) }
                Toggle(title, isOn: on).labelsHidden().toggleStyle(.switch)
            }
        }
    }
}

/// The sample heard while the volume slider moves: it plays at once if the last one was 0.15 s ago or more, else when that time is up, so the last level
/// is always heard and a drag is not a buzz.
@MainActor final class VolumeSample {
    static let interval: Duration = .milliseconds(150)
    private var lastPlayed: ContinuousClock.Instant?
    private var pending: Task<Void, Never>?

    func play(_ name: String, volume: Int) {
        pending?.cancel()
        let clock = ContinuousClock()
        let wait = lastPlayed.map { Self.interval - $0.duration(to: clock.now) } ?? .zero
        let sound = SoundToPlay(name: name, volume: Double(volume) / 100)
        guard wait > .zero else { return fire(sound) }
        pending = Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard Task.isCancelled == false else { return }
            self?.fire(sound)
        }
    }

    private func fire(_ sound: SoundToPlay) {
        lastPlayed = ContinuousClock.now
        DictationSoundPlayer.play(sound)
    }
}
