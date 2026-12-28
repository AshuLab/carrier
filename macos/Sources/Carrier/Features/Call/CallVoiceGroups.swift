import CarrierCore
import CarrierUI
import SwiftUI

/// The models of a call, in the table of dictation's: the ones that can speak, and the ones that can hear, which are dictation's own files.
struct CallModelGroups: View {
    @AppStorage(Preference.callLanguage) private var savedLanguage
    @AppStorage(Preference.callVoiceModel) private var saved
    // the chosen one is read through `CallModels.ear`; this makes the table redraw when it changes, Reset included
    @AppStorage(Preference.callListeningModel) private var savedEar
    @State private var deleting: Deleting?
    @State private var problem: String?
    private let models = CallModels.shared
    private let dictation = DictationController.shared

    private enum Deleting {
        case voice(CallVoiceModel), ear(SpeechModel)
        var name: String { switch self { case .voice(let model): model.name; case .ear(let model): model.name } }
        var message: String {
            switch self {
            case .voice(let model): Copy.callsDeleteModelMessage(size: model.bytes().formatted(.byteCount(style: .file)))
            case .ear(let model): Copy.callsDeleteSharedMessage(size: formatModelSize(model.bytes ?? 0))
            }
        }
    }

    @ViewBuilder var body: some View {
        let _ = savedEar
        SettingsGroup(id: "voice-model", title: Copy.callsVoiceModel(), footer: Copy.callsVoiceModelFooter()) {
            SpeechModelsTable(
                rows: CallVoiceModel.allCases.map { callVoiceRow($0, state: models.state($0, $0.language(savedLanguage)), chosen: $0.rawValue == saved, deletes: models.canDelete($0) && models.busy == false, language: $0.language(savedLanguage), onDisk: models.hasLoaded($0)) },
                titles: (Copy.callsColumnVoices(), Copy.callsColumnBest()), choose: { voice($0, choose) }, download: { voice($0, get) }, delete: { voice($0) { deleting = .voice($0) } })
        }
        .problem(problem)
        .alert(Copy.dictationDeleteModelTitle(model: deleting?.name ?? ""), isPresented: Binding(get: { deleting != nil }, set: { if $0 == false { deleting = nil } }), presenting: deleting) { one in
            Button(Copy.dictationCancel(), role: .cancel) {}
            Button(Copy.dictationDelete(), role: .destructive) { delete(one) }
        } message: { Text($0.message) }
        SettingsGroup(id: "listening-model", title: Copy.callsListeningModel(), footer: Copy.callsListeningModelFooter()) {
            SpeechModelsTable(
                rows: callEarRows(state: dictation.store.state(of:), chosen: CallModels.ear.id, dictations: dictation.chosenModel?.id, busy: models.busy, failure: models.earFailure),
                titles: (Copy.dictationColumnLanguages(), Copy.callsColumnBest()), choose: { savedEar = $0 }, download: { id in if models.earFailure(id) == nil { dictation.store.download(id) } else { Task { _ = try? await models.ears() } } }, cancel: dictation.store.cancel,
                delete: { id in deleting = hearingModels.first { $0.id == id }.map { .ear($0) } })
        }
    }

    private func voice(_ id: String, _ run: (CallVoiceModel) -> Void) { CallVoiceModel(rawValue: id).map(run) }

    private func choose(_ model: CallVoiceModel) {
        saved = model.rawValue
        get(model)
    }

    /// The row says how it ends.
    private func get(_ model: CallVoiceModel) { Task { _ = try? await models.mouth(model.language(savedLanguage), of: model) } }

    private func delete(_ one: Deleting) {
        problem = nil
        switch one {
        case .voice(let model): Task { do { try await models.delete(model) } catch { problem = error.localizedDescription } }
        case .ear(let model): models.delete(model)
        }
    }
}

/// A voice model as a row of the table.
@MainActor func callVoiceRow(_ model: CallVoiceModel, state: CallModels.State, chosen: Bool, deletes: Bool, language: CallLanguage, onDisk: Bool = false) -> SpeechModelRow {
    let (size, voices) = (formatModelSize(model.download), Copy.callsVoiceCount(count: model.voices(language).count))
    let best = Copy.callsBestFor(what: model == .qwen ? .natural : .speed)
    let (action, status): (SpeechModelRow.Action, String) = switch state {
    case .absent: (.download, Copy.dictationStatusNotDownloaded())
    case .downloading(let part): (.downloading(percent: Int(part * 100)), Copy.dictationStatusDownloading(percent: Int(part * 10) * 10))
    case .activating: (.activating, Copy.callsVoiceActivating())
    case .failed(let cause): (.failed(cause: cause), Copy.dictationStatusFailed(cause: cause))
    case .ready, .onDisk: (deletes ? .delete : .none, chosen ? Copy.dictationStatusInUse() : Copy.dictationStatusDownloaded())
    }
    let there = switch state { case .ready, .onDisk, .activating: true; default: false }
    return SpeechModelRow(
        id: model.rawValue, name: model.name, recognizer: model.maker, licence: model.licence, card: model.card, size: size, languages: voices, detectsLanguage: false, text: best, live: model != .qwen,
        // the chosen one stays marked when only the voice of this language is missing
        radio: there || (chosen && onDisk) ? chosen : nil, action: action,
        label: Copy.dictationRowLabel(model: model.name, recognizer: model.maker, size: size, languages: voices, text: best, status: status))
}

/// The models that hear, as dictation's table has them, with what each is good at in a call. The one in use can go too, unless it is dictation's: the next call downloads it.
@MainActor func callEarRows(state: (SpeechModel) -> ModelState, chosen: String, dictations: String?, busy: Bool, failure: (String) -> String? = { _ in nil }) -> [SpeechModelRow] {
    speechModelRows(models: hearingModels, filter: nil, state: state, inUse: chosen).map { row in
        var row = row
        let first = row.id.hasSuffix(".parakeet-ultra")
        // the core's two take the same space
        let second: Copy.CallsBestFor = row.id.hasPrefix("carrier.") ? .alternative : .other
        (row.text, row.live) = (Copy.callsBestFor(what: first ? .noise : second), first)
        if row.radio != nil { row.action = busy || row.id == dictations ? .none : .delete }
        if row.id == chosen, let cause = failure(row.id) { row.action = .failed(cause: cause) }
        return row
    }
}

/// The voices of the chosen model as tiles, with a button that says a phrase in each.
struct CallVoicesGroup: View {
    let language: CallLanguage
    @AppStorage(Preference.callVoiceModel) private var saved
    @AppStorage(Preference.callVoice) private var voice
    @State private var female: Bool?
    @State private var problem: String?

    var body: some View {
        // the page draws again when the model changes
        let model = CallVoiceModel(rawValue: saved) ?? .kokoro
        let chosen = model.voice(voice, language: language)
        let voices = model.voices(language)
        // hearing a voice never starts a download nobody asked for
        let downloaded = switch CallModels.shared.state(model, language) { case .absent, .downloading: false; default: true }
        SettingsGroup(id: "call-voice", title: Copy.callsVoice(), card: false) {
            // voices of one kind only leave nothing to filter
            if Set(voices.map(\.female)).count > 1 {
                SegmentedChoice(
                    options: [(value: nil, title: Copy.callsVoiceFilter(kind: .other), icon: nil), (value: true, title: Copy.callsVoiceFilter(kind: .female), icon: nil), (value: false, title: Copy.callsVoiceFilter(kind: .male), icon: nil)],
                    selection: $female)
            }
        } content: {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: Tokens.Space.s8)], spacing: Tokens.Space.s8) {
                ForEach(voices.filter { female == nil || $0.female == female }) { one in
                    CallVoiceTile(voice: one, chosen: one == chosen, downloaded: downloaded, choose: { voice = one.id }, listen: { listen(one.id) })
                }
            }
            .animation(.smooth(duration: 0.25), value: female)
        }
        .problem(problem)
        // a filter left on could show none of the new voices
        .onChange(of: saved) { (problem, female) = (nil, nil) }
        .onChange(of: language) { (problem, female) = (nil, nil) }
    }

    private func listen(_ id: String) {
        problem = nil
        Task { do { try await CallSample.shared.play(id, language: language) } catch { problem = error.localizedDescription } }
    }
}

struct CallVoiceTile: View {
    let voice: CallVoiceModel.Voice
    let chosen: Bool
    let downloaded: Bool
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
                            icon: mine ? .stopFilled : .playFilled, name: mine ? Copy.callsListenStop() : Copy.callsListen(name: voice.name), enabled: downloaded && CallController.shared.active == false,
                            why: downloaded ? Copy.callsListenInCall() : Copy.callsListenNeedsDownload(), filled: true, action: listen)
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
