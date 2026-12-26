import CarrierCore
import CarrierUI
import SwiftUI

/// The models of a call, with how far each one is from being ready: the one that hears, and the ones that can speak, where choosing one downloads it and loads it.
struct CallModelGroups: View {
    let language: String
    @AppStorage(Preference.callVoiceModel) private var saved
    @State private var deleting: (part: CallModelPart, name: String, size: String)?
    @State private var problem: String?
    private let models = CallModels.shared
    private static let ears = "Parakeet Ultra"

    var body: some View {
        SettingsGroup(id: "voice-model", title: Copy.callsVoiceModel(), footer: Copy.callsVoiceFooter()) {
            ForEach(CallVoiceModel.allCases, id: \.self) { model in
                let state = models.state(model, language)
                SettingsTabRow(
                    title: model.name, detail: Copy.callsVoiceModelDetail(model: model == .kokoro ? .kokoro : .other, count: "\(model.voices(language).count)"), first: model == CallVoiceModel.allCases.first, problem: failure(state), wrapsDetail: true,
                    leading: AnyView(RadioButton(name: Copy.dictationUseModel(model: model.name), on: model.rawValue == saved) { choose(model) })
                ) { status(state, .voice(model), model.name) { choose(model) } }
                .contentShape(Rectangle()).onTapGesture { choose(model) }
            }
        }
        SettingsGroup(id: "listening-model", title: Copy.callsListeningModel()) {
            SettingsTabRow(title: Self.ears, detail: Copy.callsListeningModelDetail(), first: true, problem: failure(models.earsState), wrapsDetail: true) {
                status(models.earsState, .ears, Self.ears) { Task { _ = try? await models.ears() } }
            }
        }
        .problem(problem)
        .alert(Copy.dictationDeleteModelTitle(model: deleting?.name ?? ""), isPresented: Binding(get: { deleting != nil }, set: { if $0 == false { deleting = nil } }), presenting: deleting) { one in
            Button(Copy.dictationCancel(), role: .cancel) {}
            Button(Copy.dictationDelete(), role: .destructive) { delete(one.part) }
        } message: { Text(Copy.callsDeleteModelMessage(size: $0.size)) }
    }

    private func failure(_ state: CallModels.State) -> String? {
        if case .failed(let reason) = state { Copy.callsVoiceModelFailed(reason: reason) } else { nil }
    }

    private func status(_ state: CallModels.State, _ part: CallModelPart, _ name: String, get: @escaping () -> Void) -> some View {
        HStack(spacing: Tokens.Space.s8) {
            switch state {
            case .absent: Button(Copy.dictationDownload(), action: get).buttonStyle(CarrierButtonStyle())
            case .downloading(let part):
                ProgressLine(part, Copy.callsVoiceDownloading(percent: "\(Int(part * 100))")).frame(width: 210)
            case .activating(let loading):
                TickingTimeline(every: 0.2) { ProgressLine(loading.part(at: $0.date), Copy.callsVoiceActivating()).frame(width: 210) }
            case .ready: Badge(Copy.callsVoiceReady(), tone: .success, dot: true)
            case .onDisk: Badge(Copy.callsVoiceOnDisk())
            case .failed: Button(Copy.dictationRetry(), action: get).buttonStyle(CarrierButtonStyle())
            }
            if models.canDelete(part) {
                IconButton(icon: .trash, name: Copy.dictationDeleteModel(model: name), enabled: models.busy == false, why: Copy.callsDeleteBusy()) {
                    deleting = (part, name, part.bytes().formatted(.byteCount(style: .file)))
                }
            }
        }
        .fixedSize()
    }

    private func delete(_ part: CallModelPart) {
        problem = nil
        do { try models.delete(part) } catch { problem = error.localizedDescription }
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

    private var kind: String {
        let kind = Copy.callsVoiceKind(kind: voice.female ? .female : .other)
        return voice.trait == .other ? kind : Copy.callsVoiceDescribed(kind: kind, trait: Copy.callsVoiceTrait(trait: voice.trait))
    }

    var body: some View {
        let mine = sample.voice == voice.id
        let sounding = mine && sample.sounding
        HoverRow(action: choose, fill: chosen ? theme.accent.opacity(0.14) : nil) { _ in card(mine: mine, sounding: sounding) }
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.control).strokeBorder(chosen ? theme.accent.opacity(0.6) : Color.secondary.opacity(0.2), lineWidth: 1))
            .accessibilityLabel(voice.name + ", " + kind).accessibilityAddTraits(chosen ? .isSelected : [])
            // over the card and not in it: a button inside another takes no keys
            .overlay(alignment: .trailing) {
                ZStack {
                    if mine, sounding == false { ProgressView().controlSize(.small) } else {
                        IconButton(
                            icon: mine ? .stopFilled : .playFilled, name: mine ? Copy.callsListenStop() : Copy.callsListen(name: voice.name), enabled: CallController.shared.active == false,
                            why: Copy.callsListenInCall(), filled: true, action: listen)
                    }
                }
                .frame(width: 28, height: 28).padding(.trailing, Tokens.Space.s10)
            }
            .animation(.smooth(duration: 0.2), value: sounding).animation(.smooth(duration: 0.2), value: chosen)
    }

    private func card(mine: Bool, sounding: Bool) -> some View {
        HStack(spacing: Tokens.Space.s10) {
            // the card is the button: this one only shows which is in use
            RadioButton(name: voice.name, on: chosen, action: choose).allowsHitTesting(false).accessibilityHidden(true)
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
            Color.clear.frame(width: 28, height: 28)
        }
        .padding(Tokens.Space.s10)
    }
}
