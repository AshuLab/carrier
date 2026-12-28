import AVFoundation
import CarrierCore
import CarrierUI
import SwiftUI

/// What the calls with a host are like: who answers, the language, the voice and the message box. The host keeps it. Each choice is a row with the one in force and a screen of its own, as in Settings.
struct HostCallsPage: View {
    @State private var model: HostCallSettings

    init(_ record: ServerRecord) { _model = State(initialValue: HostCallSettings(ServerRegistry.shared.address(of: record, for: .call))) }

    var body: some View {
        ThemedList {
            if let settings = model.settings {
                CallProblem(model: model)
                rows(settings)
            } else if let problem = model.problem {
                state(EmptyStateView(icon: .warning, title: Copy.settingsPageCalls(), line: problem, action: (Copy.phoneTryAgain(), { Task { await model.load() } }), actionStyle: .glass))
            } else {
                state(ProgressView())
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, Tokens.Space.s8, for: .scrollContent)
        .navigationTitle(Copy.settingsPageCalls())
        .navigationBarTitleDisplayMode(.inline)
        .task { if model.settings == nil { await model.load() } }
        .refreshable { await model.load() }
    }

    private func state(_ view: some View) -> some View { Section { view.frame(maxWidth: .infinity) }.listRowBackground(Color.clear) }

    @ViewBuilder private func rows(_ settings: CallSettings) -> some View {
        Section {
            if settings.agents.isEmpty {
                Text(Copy.callsNoProviderNotice()).scaledFont(13).foregroundStyle(.secondary)
            } else {
                row(.agent, settings)
                row(.model, settings)
            }
        } header: {
            Text(Copy.callsGroupBrain()).scaledFont(13).foregroundStyle(.secondary).textCase(nil)
        }
        Section {
            row(.language, settings)
            NavigationLink { CallVoiceScreen(model: model) } label: { LabeledContent(Copy.callsVoice(), value: settings.voices.first { $0.id == settings.voice }?.name ?? "") }
            Toggle(isOn: Binding(get: { settings.messageBox }, set: { model.change(.init(messageBox: $0)) })) {
                Text(Copy.callsMessageBox())
                Text(Copy.phoneCallBoxDetail()).scaledFont(12).foregroundStyle(.secondary)
            }
        } footer: {
            Text(Copy.phoneCallSettingsNote())
        }
    }

    private func row(_ choice: CallChoice, _ settings: CallSettings) -> some View {
        NavigationLink { CallChoiceScreen(model: model, choice: choice) } label: { LabeledContent(choice.title, value: choice.shown(settings)) }
    }
}

/// What the host refused, on top of the screen where it was chosen.
private struct CallProblem: View {
    let model: HostCallSettings

    var body: some View {
        if let problem = model.problem { Section { Text(problem).scaledFont(13).foregroundStyle(.red) } }
    }
}

private enum CallChoice {
    case agent, model, language

    var title: String {
        switch self {
        case .agent: Copy.callsProvider()
        case .model: Copy.callsModel()
        case .language: Copy.callsLanguage()
        }
    }

    var footer: String {
        switch self {
        case .agent: Copy.callsProviderDetail()
        case .model: Copy.callsModelDetail()
        case .language: Copy.callsLanguageDetail()
        }
    }

    func chosen(_ settings: CallSettings) -> String {
        switch self {
        case .agent: settings.agent ?? ""
        case .model: settings.model
        case .language: settings.language
        }
    }

    func options(_ settings: CallSettings) -> [(id: String, words: String)] {
        switch self {
        case .agent: settings.agents.map { ($0, $0) }
        case .model: [("", Copy.callsAutomatic())] + settings.models.map { ($0.id, $0.label) }
        // what automatic is, is known only while it is the one chosen
        case .language: [("", settings.language.isEmpty ? "\(Copy.callsAutomatic()) (\(name(of: settings.spoken)))" : Copy.callsAutomatic())] + settings.languages.map { ($0, name(of: $0)) }
        }
    }

    func shown(_ settings: CallSettings) -> String {
        let chosen = chosen(settings)
        return options(settings).first { $0.id == chosen }?.words ?? chosen
    }

    func change(_ id: String) -> HostCallSettings.Change {
        switch self {
        case .agent: .init(agent: id)
        case .model: .init(model: id)
        case .language: .init(language: id)
        }
    }

    private func name(of language: String) -> String { Locale.current.localizedString(forLanguageCode: language)?.localizedCapitalized ?? language }
}

/// The options of one choice, the one in force ticked, as `SettingsChoiceScreen` shows the app's own.
private struct CallChoiceScreen: View {
    let model: HostCallSettings
    let choice: CallChoice

    var body: some View {
        ThemedList {
            CallProblem(model: model)
            if let settings = model.settings {
                Section {
                    Picker(choice.title, selection: Binding(get: { choice.chosen(settings) }, set: { model.change(choice.change($0)) })) {
                        ForEach(choice.options(settings), id: \.id) { Text($0.words).tag($0.id) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                } footer: {
                    Text(choice.footer)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(choice.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The voices, the women's and the men's, each with what it is like and a button that says a phrase in it.
private struct CallVoiceScreen: View {
    let model: HostCallSettings
    @State private var sample: VoiceSample

    init(model: HostCallSettings) {
        self.model = model
        _sample = State(initialValue: VoiceSample(model))
    }

    var body: some View {
        ThemedList {
            if let problem = sample.problem { Section { Text(problem).scaledFont(13).foregroundStyle(.red) } }
            CallProblem(model: model)
            if let settings = model.settings {
                if settings.canSample == false { Section { Text(Copy.phoneCallVoiceNotThere()).scaledFont(13).foregroundStyle(.secondary) } }
                ForEach([true, false], id: \.self) { female in
                    let voices = settings.voices.filter { $0.female == female }
                    if voices.isEmpty == false {
                        Section {
                            ForEach(voices) { row($0, settings) }
                        } header: {
                            Text(Copy.callsVoiceFilter(kind: female ? .female : .male)).scaledFont(13).foregroundStyle(.secondary).textCase(nil)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(Copy.callsVoice())
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { sample.stop() }
    }

    private func row(_ voice: CallSettings.Voice, _ settings: CallSettings) -> some View {
        let isChosen = voice.id == settings.voice, sounds = sample.playing == voice.id
        return HStack(spacing: Tokens.Space.s12) {
            Button { model.change(.init(voice: voice.id)) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                        Text(voice.name)
                        if voice.trait != nil { Text(Copy.callsVoiceTrait(trait: callVoiceTrait(voice.trait))).scaledFont(13).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    if isChosen { Glyph(.check, size: 16, bold: true).foregroundStyle(Color.accentColor).accessibilityHidden(true) }
                }
                .contentShape(Rectangle())
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isChosen ? .isSelected : [])
            if settings.canSample {
                Button { sample.play(voice.id) } label: {
                    Group { if sounds && sample.isLoading { ProgressView() } else { Image(systemName: sounds ? "stop.fill" : "play.fill") } }
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .foregroundStyle(Color.accentColor)
                .accessibilityLabel(sounds ? Copy.callsListenStop() : Copy.callsListen(name: voice.name))
            }
        }
        .buttonStyle(.plain)
    }
}

/// Plays a phrase in a voice, one at a time.
@MainActor @Observable private final class VoiceSample {
    private(set) var playing: String?
    private(set) var isLoading = false
    private(set) var problem: String?
    @ObservationIgnored private let model: HostCallSettings
    @ObservationIgnored private var work: Task<Void, Never>?

    init(_ model: HostCallSettings) { self.model = model }

    /// Asked again for the one that sounds, stops it.
    func play(_ voice: String) {
        let isAgain = playing == voice
        stop()
        guard isAgain == false else { return }
        (playing, isLoading, problem) = (voice, true, nil)
        work = Task {
            do {
                let sound = await model.sample(voice)
                try Task.checkCancellation()
                guard let sound else { return stop() }
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playback, mode: .spokenAudio)
                try session.setActive(true)
                defer { try? session.setActive(false, options: .notifyOthersOnDeactivation) }
                let player = try AVAudioPlayer(data: sound)
                defer { player.stop() }
                isLoading = false
                player.play()
                try await Task.sleep(for: .seconds(player.duration))
                playing = nil
            } catch {
                guard Task.isCancelled == false else { return }
                (playing, isLoading) = (nil, false)
                problem = error.localizedDescription
            }
        }
    }

    func stop() {
        work?.cancel()
        (playing, isLoading) = (nil, false)
    }
}
