import CarrierCore
import CarrierUI
import SwiftUI

/// The models that can speak, with how far each one is from being ready: choosing one downloads it and loads it.
struct CallVoiceModelGroup: View {
    let language: String
    @AppStorage(Preference.callVoiceModel) private var saved
    private let models = CallModels.shared

    var body: some View {
        SettingsGroup(id: "voice-model", title: Copy.callsVoiceModel(), footer: Copy.callsVoiceFooter()) {
            ForEach(CallVoiceModel.allCases, id: \.self) { model in
                let chosen = model.rawValue == saved
                // the chosen one is not ready until the ears are here too
                let state = chosen ? models.downloading(language).map { .downloading($0) } ?? models.state(model, language) : models.state(model, language)
                SettingsTabRow(
                    title: model.name, detail: Copy.callsVoiceModelDetail(model: model == .kokoro ? .kokoro : .other, count: "\(model.voices(language).count)"), first: model == CallVoiceModel.allCases.first, problem: failure(state), wrapsDetail: true,
                    leading: AnyView(
                        Button { choose(model) } label: { RadioMark(on: chosen).contentShape(Rectangle()) }
                            .buttonStyle(.plain).accessibilityLabel(model.name).accessibilityAddTraits(chosen ? .isSelected : []))
                ) { status(model, state) }
                .contentShape(Rectangle()).onTapGesture { choose(model) }
            }
        }
    }

    private func failure(_ state: CallModels.State) -> String? {
        if case .failed(let reason) = state { Copy.callsVoiceModelFailed(reason: reason) } else { nil }
    }

    @ViewBuilder private func status(_ model: CallVoiceModel, _ state: CallModels.State) -> some View {
        Group {
            switch state {
            case .absent: Button(Copy.dictationDownload()) { choose(model) }.buttonStyle(CarrierButtonStyle())
            case .downloading(let part):
                progress(Copy.callsVoiceDownloading(percent: "\(Int(part * 100))"), part)
            case .activating(let loading):
                TickingTimeline(every: 0.2) { progress(Copy.callsVoiceActivating(), loading.part(at: $0.date)) }
            case .ready: Badge(Copy.callsVoiceReady(), tone: .success, dot: true)
            case .onDisk: Badge(Copy.callsVoiceOnDisk())
            case .failed: Button(Copy.dictationRetry()) { choose(model) }.buttonStyle(CarrierButtonStyle())
            }
        }
        .fixedSize()
    }

    private func progress(_ words: String, _ part: Double) -> some View {
        HStack(spacing: Tokens.Space.s8) {
            Text(words).scaledFont(11, weight: .medium).monospacedDigit()
            ProgressView(value: part).progressViewStyle(.linear).frame(width: 110).animation(.linear(duration: 0.2), value: part)
        }
    }

    private func choose(_ model: CallVoiceModel) {
        saved = model.rawValue
        // the row says how it ends
        Task { await models.fetch(language) }
    }
}

/// The voices of the chosen model as tiles, with a button that says a phrase in each.
struct CallVoicesGroup: View {
    let language: String
    @AppStorage(Preference.callVoiceModel) private var saved
    @AppStorage(Preference.callVoice) private var voice
    @State private var female: Bool?
    @State private var problem: String?

    var body: some View {
        // the page draws again when the model changes
        let model = CallVoiceModel(rawValue: saved) ?? .kokoro
        let chosen = model.voice(voice, language: language)
        SettingsGroup(id: "call-voice", title: Copy.callsVoice(), card: false) {
            SegmentedChoice(
                options: [(value: nil, title: Copy.callsVoiceFilter(kind: .other), icon: nil), (value: true, title: Copy.callsVoiceFilter(kind: .female), icon: nil), (value: false, title: Copy.callsVoiceFilter(kind: .male), icon: nil)],
                selection: $female)
        } content: {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: Tokens.Space.s8)], spacing: Tokens.Space.s8) {
                ForEach(model.voices(language).filter { female == nil || $0.female == female }) { one in
                    CallVoiceTile(voice: one, chosen: one == chosen, choose: { voice = one.id }, listen: { listen(one.id) })
                }
            }
            .animation(.smooth(duration: 0.25), value: female)
        }
        .problem(problem)
        .onChange(of: saved) { problem = nil }
    }

    private func listen(_ id: String) {
        problem = nil
        Task { do { try await CallSample.shared.play(id, language: language) } catch { problem = error.localizedDescription } }
    }
}

struct CallVoiceTile: View {
    let voice: CallVoiceModel.Voice
    let chosen: Bool
    let choose: () -> Void
    let listen: () -> Void
    private let sample = CallSample.shared
    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    private var kind: String {
        let kind = Copy.callsVoiceKind(kind: voice.female ? .female : .other)
        return voice.trait == .other ? kind : Copy.callsVoiceDescribed(kind: kind, trait: Copy.callsVoiceTrait(trait: voice.trait))
    }

    var body: some View {
        let mine = sample.voice == voice.id
        let sounding = mine && sample.sounding
        Button(action: choose) { card(mine: mine, sounding: sounding) }
            .buttonStyle(.plain).accessibilityLabel(voice.name + ", " + kind).accessibilityAddTraits(chosen ? .isSelected : [])
            // over the card and not in it: a button inside another takes no keys
            .overlay(alignment: .leading) {
                ZStack {
                    if mine, sounding == false { ProgressView().controlSize(.small) } else {
                        IconButton(
                            icon: mine ? .stopFilled : .playFilled, name: mine ? Copy.callsListenStop() : Copy.callsListen(name: voice.name), enabled: CallController.shared.active == false,
                            why: Copy.callsListenInCall(), filled: true, action: listen)
                    }
                }
                .frame(width: 28, height: 28).padding(.leading, Tokens.Space.s10)
            }
            .onHover { hovered = $0 }
            .animation(.smooth(duration: 0.2), value: sounding).animation(.smooth(duration: 0.2), value: chosen)
    }

    private func card(mine: Bool, sounding: Bool) -> some View {
        HStack(spacing: Tokens.Space.s10) {
            Color.clear.frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(voice.name).scaledFont(13, weight: .medium)
                ZStack(alignment: .leading) {
                    Text(mine && sounding == false ? Copy.callsVoiceActivating() : kind).scaledFont(11).foregroundStyle(.secondary).lineLimit(1).opacity(sounding && reduceMotion == false ? 0 : 1)
                    if sounding, reduceMotion == false {
                        VoiceWave(sound: { sample.sound(at: $0) }) {}.frame(height: 14).transition(.opacity).accessibilityHidden(true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if chosen { ChosenMark() }
        }
        .padding(Tokens.Space.s10)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(chosen ? theme.accent.opacity(0.14) : Color.primary.opacity(hovered ? 0.09 : 0.05)))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.card).strokeBorder(chosen ? theme.accent.opacity(0.7) : .clear, lineWidth: 1))
        .contentShape(Rectangle())
    }
}
