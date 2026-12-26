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

    private var agent: String { CallController.agents.first { $0.name == provider }?.name ?? CallController.agents.first?.name ?? "" }
    private var families: [[ModelOption]] { modelFamilies(modelOptions(catalog.offers[agent])) }

    var body: some View {
        if place.path.first == "history" {
            SettingsPageBody { CallHistoryGroup() }
                .preference(key: SettingsTitleKey.self, value: SettingsTitle(text: Copy.callsHistory(), subtitle: callsSummary(call.log.count)))
        } else {
            first
        }
    }

    private var first: some View {
        SettingsPageBody(reset: { AppPreferences().reset(.calls) }) {
            SettingsGroup(id: "brain", title: Copy.callsGroupBrain(), footer: Copy.callsBrainFooter()) {
                SettingsTabRow(id: "provider", title: Copy.callsProvider(), detail: Copy.callsProviderDetail(), first: true, problem: CallController.agents.isEmpty ? Copy.callsNoProviderYet() : nil) {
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
                SettingsTabRow(id: "language", title: Copy.callsLanguage(), detail: Copy.callsLanguageDetail()) {
                    ChoicePopUp(
                        label: Copy.callsLanguage(), options: [(value: "", title: Copy.callsAutomatic())] + callLanguages.map { (value: $0, title: dictationLanguageName($0)) },
                        selection: $language)
                }
            }
            CallWidgetGroup()
            SettingsGroup(title: "") {
                NavigationRow(id: "call-history", title: Copy.callsHistory(), detail: Copy.callsHistoryDetail(), first: true, action: { go(SettingsPlace(.calls, path: ["history"])) }) {
                    Text(callsSummary(call.log.count)).scaledFont(12).foregroundStyle(.secondary)
                }
            }
            CallModelGroups(language: call.language)
            CallVoicesGroup(language: call.language)
            SettingsGroup(title: "") { NavigationRow(title: Copy.settingsPageAudio(), detail: Copy.settingsPageAudioDetail(), first: true, action: { go(SettingsPlace(.audio)) }) { EmptyView() } }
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
        }
        .onDisappear { CallSample.shared.stop() }
        .onChange(of: voiceModel) { CallSample.shared.stop() }
        .onChange(of: language) { CallSample.shared.stop() }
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
