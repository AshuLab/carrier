import CarrierCore
import CarrierUI
import SwiftUI

/// The Calls page: who answers a call, and the language and the voice it is held in. The sidebar only starts and ends it.
struct CallsTabView: View {
    /// Where the page is: nothing for the first screen, or the history.
    var place = SettingsPlace(.calls)
    var go: (SettingsPlace) -> Void = { _ in }
    private let call = CallController.shared
    private let catalog = ReferenceCatalog.of(HostConnections.shared.thisMac.id)
    @AppStorage(Preference.callProvider) private var provider
    @AppStorage(Preference.callModel) private var model
    @AppStorage(Preference.callLanguage) private var language
    // the rows read the keys themselves; these make the page redraw when they change, Reset included
    @AppStorage(Preference.callShortcutCall) private var callKeys
    @AppStorage(Preference.callShortcutMute) private var muteKeys
    @AppStorage(Preference.callShortcutHangUp) private var hangUpKeys
    @AppStorage(Preference.callVoiceModel) private var voiceModel
    @AppStorage(Preference.callMessageBox) private var messageBox
    @AppStorage(Preference.callVoice) private var voice
    @AppStorage(Preference.callListeningModel) private var listeningModel

    private var agent: String { CallController.agents.first { $0.name == provider }?.name ?? CallController.agents.first?.name ?? "" }
    private var families: [[ModelOption]] { modelFamilies(modelOptions(catalog.offers[agent]).filter { $0.local != true }) }

    private var speaks: CallVoiceModel { CallVoiceModel(rawValue: voiceModel) ?? .kokoro }
    /// The language of the next call: one under way keeps its own.
    private var next: CallLanguage { speaks.language(language) }

    /// What the Voice and models row says is inside.
    private var voices: String {
        [dictationLanguageName(next.rawValue), speaks.voice(voice, language: next).name, speaks.name, CallModels.ear.name].joined(separator: " · ")
    }

    var body: some View {
        // the Voice and models summary reads it through `CallModels.ear`
        let _ = listeningModel
        switch place.path.first {
        case "history":
            SettingsPageBody { CallHistoryGroup() }.id("history")
                .preference(key: SettingsTitleKey.self, value: SettingsTitle(text: Copy.callsHistory(), subtitle: callsSummary(call.log.count)))
        case "voice":
            SettingsPageBody {
                languageGroup
                missingModels
                CallVoicesGroup(language: next)
                CallModelGroups()
            }
            .id("voice")
            .onDisappear { CallSample.shared.stop() }
            .onChange(of: voiceModel) { CallSample.shared.stop() }
            .onChange(of: language) { CallSample.shared.stop() }
            .preference(key: SettingsTitleKey.self, value: SettingsTitle(text: Copy.callsVoiceAndModels(), subtitle: voices))
        default: first
        }
    }

    /// The languages of the voice model; a saved one it lacks shows as Automatic and comes back with a model that has it.
    private var languageGroup: some View {
        let languages = speaks.languages
        return SettingsGroup(id: "call-language", title: "", footer: Copy.callsLanguageFooter()) {
            SettingsTabRow(id: "language", title: Copy.callsLanguage(), detail: Copy.callsLanguageDetail(), first: true) {
                ChoicePopUp(
                    label: Copy.callsLanguage(), options: [(value: "", title: Copy.callsAutomatic())] + languages.map { (value: $0.rawValue, title: dictationLanguageName($0.rawValue)) },
                    selection: Binding(get: { languages.contains { $0.rawValue == language } ? language : "" }, set: { language = $0 }))
            }
        }
    }

    /// What a call still needs; nothing when it can be made.
    @ViewBuilder private var needs: some View {
        if CallController.agents.isEmpty {
            SettingsGroup(title: "", card: false) {
                AlertView(.warning, line: Copy.callsNoProviderNotice(), action: (Copy.fleetSetupOpenProviders(), { go(SettingsPlace(.providers)) }))
            }
        } else {
            missingModels
        }
    }

    /// What is left to download of the models, on the first screen and where the language and the voice are chosen.
    @ViewBuilder private var missingModels: some View {
        let models = CallModels.shared
        if let part = models.downloading(next) {
            SettingsGroup(title: "") { ProgressLine(part, Copy.callsVoiceDownloading(percent: "\(Int(part * 100))")).padding(.vertical, Tokens.Space.s14) }
        } else if let cause = models.failure(next) {
            SettingsGroup(title: "", card: false) {
                AlertView(.error, line: Copy.callsModelsFailed(cause: cause), action: (Copy.dictationRetry(), { Task { await models.fetch(next) } }))
            }
        } else if case let missing = models.missing(next), missing.isEmpty == false {
            SettingsGroup(title: "", card: false) {
                AlertView(
                    .neutral, icon: .download, line: Copy.callsModelsMissing(size: formatModelSize(missing.reduce(0) { $0 + $1.bytes })),
                    action: (Copy.dictationDownload(), { Task { await models.fetch(next) } }))
            }
        }
    }

    private var first: some View {
        SettingsPageBody(reset: { AppPreferences().reset(.calls) }) {
            needs
            SettingsGroup(id: "brain", title: Copy.callsGroupBrain(), footer: Copy.callsBrainFooter()) {
                SettingsTabRow(id: "provider", title: Copy.callsProvider(), detail: Copy.callsProviderDetail(), first: true) {
                    ChoicePopUp(
                        label: Copy.callsProvider(), options: CallController.agents.map { (value: $0.name, title: $0.name) },
                        selection: Binding(get: { agent }, set: { (provider, model) = ($0, "") }))
                }
                SettingsTabRow(id: "model", title: Copy.callsModel(), detail: Copy.callsModelDetail()) {
                    ChoicePopUp(
                        label: Copy.callsModel(), options: [(value: "", title: Copy.callsAutomatic())] + families.joined().map { (value: $0.id, title: $0.label) },
                        // a line between a family and the next, and after Automatic
                        groups: Set(families.indices.map { 1 + families[..<$0].joined().count }), selection: $model)
                }
            }
            SettingsGroup(id: "call-voices", title: Copy.callsVoice()) {
                NavigationRow(id: "voice-and-models", title: Copy.callsVoiceAndModels(), detail: Copy.callsVoiceAndModelsDetail(), first: true, action: { go(SettingsPlace(.calls, path: ["voice"])) }) {
                    Text(voices).scaledFont(12).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.trailing)
                }
                NavigationRow(title: Copy.settingsPageAudio(), detail: Copy.settingsPageAudioDetail(), action: { go(SettingsPlace(.audio)) }) { EmptyView() }
            }
            CallWidgetGroup()
            SettingsGroup(id: "call-shortcuts", title: Copy.callsGroupShortcuts(), footer: Copy.callsShortcutsFooter()) {
                ShortcutRecorderRow(
                    id: "shortcut-call", shortcutText: callKeys, title: Copy.callsCall(), detail: Copy.callsShortcutCallDetail(), name: Copy.callsShortcutName(action: Copy.callsCall()), emptyText: Copy.awakeShortcutNone(),
                    problem: CallShortcuts.shared.problems[.call], current: { AppPreferences().callShortcut(.call) }, save: { AppPreferences().setCallShortcut(.call, $0) }, taken: { taken($0, .call) })
                ShortcutRecorderRow(
                    id: "shortcut-mute", shortcutText: muteKeys, title: Copy.callsShortcutMute(), detail: Copy.callsShortcutMuteDetail(), name: Copy.callsShortcutName(action: Copy.callsShortcutMute()), emptyText: Copy.awakeShortcutNone(),
                    problem: CallShortcuts.shared.problems[.mute], current: { AppPreferences().callShortcut(.mute) }, save: { AppPreferences().setCallShortcut(.mute, $0) }, taken: { taken($0, .mute) })
                ShortcutRecorderRow(
                    id: "shortcut-hang-up", shortcutText: hangUpKeys, title: Copy.callsHangUp(), detail: Copy.callsShortcutHangUpDetail(), name: Copy.callsShortcutName(action: Copy.callsHangUp()), emptyText: Copy.awakeShortcutNone(),
                    problem: CallShortcuts.shared.problems[.hangUp], current: { AppPreferences().callShortcut(.hangUp) }, save: { AppPreferences().setCallShortcut(.hangUp, $0) }, taken: { taken($0, .hangUp) })
            }
            SettingsGroup(id: "your-calls", title: "") {
                SettingsTabRow(id: "call-message-box", title: Copy.callsMessageBox(), detail: Copy.callsMessageBoxDetail(), first: true) {
                    Toggle(Copy.callsMessageBox(), isOn: $messageBox).labelsHidden().toggleStyle(.switch)
                }
                NavigationRow(id: "call-history", title: Copy.callsHistory(), detail: Copy.callsHistoryDetail(), action: { go(SettingsPlace(.calls, path: ["history"])) }) {
                    Text(callsSummary(call.log.count)).scaledFont(12).foregroundStyle(.secondary)
                }
            }
        }
        .id("first")
        .task(id: agent) { if agent.isEmpty == false { await catalog.loadOffer(agent) } }
    }

    /// Who else in Carrier has the keys: two shortcuts on one combination would run only one of them.
    private func taken(_ keys: DictationShortcut, _ action: CallAction) -> String? {
        let preferences = AppPreferences()
        if keys == preferences.dictationShortcut { return Copy.awakeShortcutDictation() }
        if keys == preferences.awakeShortcut { return Copy.callsShortcutTakenByAwake() }
        return preferences.callsUse(keys, besides: action) ? Copy.callsShortcutTakenByCalls() : nil
    }
}
