import CarrierCore
import CarrierUI
import SwiftUI

/// The Audio page: the microphone and the speaker of dictation and calls, the same for both or each its own.
struct AudioTabView: View {
    @AppStorage(Preference.audioShared) private var shared
    @AppStorage(Preference.audioInput) private var input
    @AppStorage(Preference.audioOutput) private var output
    @AppStorage(Preference.audioDictationInput) private var dictationInput
    @AppStorage(Preference.audioDictationOutput) private var dictationOutput
    @AppStorage(Preference.audioCallInput) private var callInput
    @AppStorage(Preference.audioCallOutput) private var callOutput
    @State private var devices = AudioHardware.read()
    @State private var test = MicrophoneTest()

    var body: some View {
        SettingsPageBody(reset: { AppPreferences().reset(.audio) }) {
            SettingsGroup(id: "audio-devices", title: Copy.audioGroupDevices(), footer: Copy.audioFooter()) {
                SettingsTabRow(id: "audio-shared", title: Copy.audioShared(), detail: Copy.audioSharedDetail(), first: true) {
                    Toggle(Copy.audioShared(), isOn: $shared).labelsHidden().toggleStyle(.switch)
                }
                if shared {
                    row(id: "audio-input", .input, $input, .dictation, Copy.audioInputDetail())
                    row(id: "audio-output", .output, $output, .dictation, Copy.audioOutputDetail())
                }
            }
            if shared == false {
                SettingsGroup(title: Copy.settingsPageDictation()) {
                    row(id: "audio-input", .input, own($dictationInput, input), .dictation, Copy.audioInputDetail(), first: true)
                    row(id: "audio-output", .output, own($dictationOutput, output), .dictation, Copy.audioOutputDictationDetail())
                }
                SettingsGroup(title: Copy.settingsPageCalls()) {
                    row(.input, own($callInput, input), .call, Copy.audioInputDetail(), first: true)
                    row(.output, own($callOutput, output), .call, Copy.audioOutputCallsDetail())
                }
            }
        }
        .onAppear { AudioHardware.watch() }
        .onReceive(NotificationCenter.default.publisher(for: AudioHardware.changed)) { _ in devices = AudioHardware.read() }
        // the test goes on with the microphone it began with
        .onChange(of: [input, dictationInput, callInput, shared.description]) { test.stop() }
        .onDisappear { test.stop() }
    }

    /// The use's own device, which is the shared one until it is picked.
    private func own(_ mine: Binding<String?>, _ shared: String) -> Binding<String> {
        Binding(get: { mine.wrappedValue ?? shared }, set: { mine.wrappedValue = $0 })
    }

    private func row(id: String? = nil, _ side: AudioSide, _ saved: Binding<String>, _ use: AudioUse, _ detail: String, first: Bool = false) -> some View {
        let testing = side == .input && test.use == use
        let failure = side == .input && test.failed == use ? test.problem : nil
        return SettingsTabRow(
            id: id, title: title(side), detail: testing ? Copy.audioTestDetail() : detail, first: first, problem: failure ?? missing(side, saved.wrappedValue)
        ) {
            HStack(spacing: Tokens.Space.s8) {
                if testing { ProgressLine(Double(test.level), "").frame(width: 90).accessibilityHidden(true) }
                choice(side, saved)
                if side == .output {
                    IconButton(icon: .playFilled, name: Copy.audioPlay()) { DictationSoundPlayer.play(SoundToPlay(name: "Glass", volume: 1), for: use) }
                } else {
                    IconButton(
                        icon: testing ? .stopFilled : .microphone, name: testing ? Copy.audioTestStop() : Copy.audioTest(),
                        enabled: testing || (CallController.shared.active == false && DictationController.shared.session.state == .idle), why: Copy.audioTestBusy()
                    ) { testing ? test.stop() : test.start(use) }
                }
            }
        }
    }

    private func title(_ side: AudioSide) -> String { side == .input ? Copy.dictationItemMicrophone() : Copy.audioOutput() }

    private func choice(_ side: AudioSide, _ saved: Binding<String>) -> some View {
        let connected = devices.all(side)
        let picked = AudioChoice(saved.wrappedValue)
        let gone = picked.flatMap { picked in connected.contains { $0.uid == picked.uid } ? nil : picked }
        let automatic = devices.system(side).map { Copy.audioAutomatic(name: $0.name) } ?? Copy.callsAutomatic()
        return ChoicePopUp(
            label: title(side),
            options: [(value: "", title: automatic)] + connected.map { (value: $0.uid, title: $0.name) } + (gone.map { [(value: $0.uid, title: $0.name)] } ?? []), groups: [1],
            selection: Binding(
                get: { picked?.uid ?? "" },
                set: { uid in
                    if uid.isEmpty { saved.wrappedValue = "" } else if let device = connected.first(where: { $0.uid == uid }) { saved.wrappedValue = AudioChoice(device).text }
                }))
    }

    private func missing(_ side: AudioSide, _ saved: String) -> String? {
        guard let choice = AudioChoice(saved), devices.picked(side, choice) == nil else { return nil }
        return devices.system(side).map { Copy.audioMissing(name: choice.name, used: $0.name) } ?? Copy.audioMissingAll(name: choice.name)
    }
}

/// The microphone open only to see that it hears: the audio is dropped as it comes.
@MainActor @Observable final class MicrophoneTest {
    private(set) var use: AudioUse?
    private(set) var level: Float = 0
    private(set) var failed: AudioUse?
    private(set) var problem: String?
    @ObservationIgnored private var work: Task<Void, Never>?

    func start(_ use: AudioUse) {
        stop()
        self.use = use
        work = Task { [weak self] in
            let capture = MicrophoneCapture(use: use)
            capture.onLevel = { levels in Task { @MainActor in if self?.use == use { self?.level = levels.overall } } }
            defer { capture.stop() }
            do {
                guard await MicrophoneAccess.system.request() else { throw DictationFailure(.microphoneBlocked) }
                try Task.checkCancellation()
                for await _ in try capture.start() {}
            } catch is CancellationError {
            } catch {
                self?.failed = use
                self?.problem = (error as? DictationFailure)?.shown() ?? error.localizedDescription
            }
            // stopped by hand, `stop` has done it, and another test may have begun
            guard Task.isCancelled == false else { return }
            self?.use = nil
            self?.level = 0
        }
    }

    func stop() {
        work?.cancel()
        (work, use, level, failed, problem) = (nil, nil, 0, nil, nil)
    }
}
