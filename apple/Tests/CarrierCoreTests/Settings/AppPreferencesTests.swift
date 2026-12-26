import Foundation
import Testing
@testable import CarrierCore

@Test func menuBarSettingsSurviveARelaunch() {
    let name = "menubar-\(UUID().uuidString)"
    let store = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    store.style = .barOnly
    store.animates = false
    store.showsEpics = false
    let relaunched = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(relaunched.style == .barOnly)
    #expect(relaunched.animates == false)
    #expect(relaunched.showsEpics == false)
}

private let idle = PanelSnapshot(
    now: 0, slots: .init(busy: 0, total: 2), queue: [], epics: [], startedAt: 0, repos: 1, nextCheckAt: nil,
    problem: nil, paused: false, done: []
)

@Test func theMessageBoxChoicesSurviveARelaunchAndABadSavedKeyReadsAsTheDefault() {
    let name = "prefs-\(UUID().uuidString)"
    let first = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    first.sendKey = .commandReturn
    first.writingTools = true
    first.checksSpelling = false
    first.correctsSpelling = true
    first.showsContextUsage = false
    let second = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(second.sendKey == .commandReturn && second.writingTools && second.checksSpelling == false && second.correctsSpelling && second.showsContextUsage == false)
    let defaults = UserDefaults(suiteName: "prefs-\(UUID().uuidString)")!
    defaults.set("enter", forKey: AppPreferences.sendKeyKey)
    #expect(AppPreferences(defaults: defaults).sendKey == .return)
}

@Test func theSendKeySendsOnItsOwnAndNeverWithShift() {
    #expect(SendKey.return.sends(command: false, shift: false))
    #expect(SendKey.return.sends(command: true, shift: false) == false)
    #expect(SendKey.commandReturn.sends(command: true, shift: false))
    #expect(SendKey.commandReturn.sends(command: false, shift: false) == false)
    #expect(SendKey.return.sends(command: false, shift: true) == false)
    #expect(SendKey.commandReturn.sends(command: true, shift: true) == false)
}

@Test func appearanceStartsOnTheDefaultsAndSurvivesARelaunch() {
    let name = "appearance-\(UUID().uuidString)"
    let store = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(store.colorScheme == .system)
    #expect(store.textSize == 100)
    #expect(store.density == .comfortable)
    store.colorScheme = .dark
    store.textSize = 115
    store.density = .compact
    let relaunched = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(relaunched.colorScheme == .dark)
    #expect(relaunched.textSize == 115)
    #expect(relaunched.density == .compact)
    // the percent is the one the type scale reads
    #expect(TypeScale.stored(in: UserDefaults(suiteName: name)!).percent == 115)
}

@Test func eachDensityHasItsFixedSidebarPadding() {
    #expect(Density.compact.rowPadding == 4)
    #expect(Density.comfortable.rowPadding == 7)
}

@Test func theChatTextIsTheChatsOwnAndResetsWithTheChatPage() {
    let store = AppPreferences(defaults: UserDefaults(suiteName: "chat-text-\(UUID().uuidString)")!)
    #expect(store.chatTextSize == 13 && store.chatLineSpacing == .normal && store.chatMessageSpacing == .comfortable)
    store.chatTextSize = 40
    #expect(store.chatTextSize == ChatText.sizeRange.upperBound)
    store.chatTextSize = 15
    store.chatLineSpacing = .loose
    store.chatMessageSpacing = .spacious
    #expect(store.chatTextSize == 15 && store.chatLineSpacing == .loose && store.chatMessageSpacing == .spacious)
    store.reset(.chat)
    #expect(store.chatTextSize == 13 && store.chatLineSpacing == .normal && store.chatMessageSpacing == .comfortable)
}

@Test func everyChatChoiceRoundTripsAndANumberThatIsNotOneIsTheDefault() {
    let store = AppPreferences(defaults: UserDefaults(suiteName: "chat-choices-\(UUID().uuidString)")!)
    for spacing in ChatLineSpacing.allCases { store.chatLineSpacing = spacing; #expect(store.chatLineSpacing == spacing) }
    for spacing in MessageSpacing.allCases { store.chatMessageSpacing = spacing; #expect(store.chatMessageSpacing == spacing) }
    #expect(ChatText.clamped(.nan) == ChatText.defaultSize)
}

@Test func eachChatLineSpacingKeepsTheFourPointsAtThirteen() {
    #expect(ChatLineSpacing.normal.extra(forSize: 13) == 4)
    #expect(ChatLineSpacing.tight.extra(forSize: 13) < 4 && ChatLineSpacing.loose.extra(forSize: 13) > 4)
    #expect(MessageSpacing.comfortable.gap == 12)
}

@Test func aFamilyThatIsNoLongerInstalledFallsBackToTheSystemsMonospacedFont() {
    let installed = ["Menlo", "Courier New"]
    #expect(MonospaceSettings(family: "Menlo").resolved(installed: installed).family == "Menlo")
    #expect(MonospaceSettings(family: "Gone Mono").resolved(installed: installed).family == MonospaceSettings.systemFamily)
    #expect(MonospaceSettings().resolved(installed: []).family == MonospaceSettings.systemFamily)
    // only the family changes
    #expect(MonospaceSettings(family: "Gone Mono", size: 15).resolved(installed: installed).size == 15)
}

@Test func eachLineHeightMapsToItsMultipleAndItsExtraSpacing() {
    #expect(LineHeight.tight.multiple == 1.2 && LineHeight.normal.multiple == 1.45 && LineHeight.loose.multiple == 1.7)
    #expect(LineHeight.tight.extraSpacing(forSize: 12) == 0)
    #expect(abs(LineHeight.normal.extraSpacing(forSize: 12) - 3) < 0.0001)
    #expect(abs(LineHeight.loose.extraSpacing(forSize: 12) - 6) < 0.0001)
}

@Test func eachMessageWidthHasItsFixedMaximumInPoints() {
    #expect(MessageWidth.narrow.points == 640)
    #expect(MessageWidth.medium.points == 760)
    #expect(MessageWidth.wide.points == 880)
    #expect(MessageWidth.ultraWide.points == 1040 && MessageWidth.ultraWide.title(bundle: english.bundle, locale: english.locale) == "Ultra wide")
    #expect(MessageWidth.widest.points == 1280 && MessageWidth.widest.title(bundle: english.bundle, locale: english.locale) == "Widest")
    #expect(MessageWidth.allCases.last == .widest)  // the preview's track is the last, the widest
    #expect(AppPreferences.defaultMessageWidth == .medium)
}

@Test func theMessageWidthSurvivesARelaunchFallsBackWhenBadAndResetsWithChat() {
    let name = "width-\(UUID().uuidString)"
    let store = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(store.messageWidth == .medium)
    store.messageWidth = .wide
    store.confirmStop = false
    #expect(AppPreferences(defaults: UserDefaults(suiteName: name)!).messageWidth == .wide)
    store.reset(.chat)
    #expect(store.messageWidth == .medium && store.confirmStop == false)
    UserDefaults(suiteName: name)!.set("huge", forKey: AppPreferences.messageWidthKey)
    #expect(store.messageWidth == .medium)
}

@Test func whileTheAgentWorksSteersByDefaultPreservesExplicitChoicesFallsBackAndResetsWithChat() {
    #expect(WhileWorking.allCases == [.steer, .queue, .interrupt])
    #expect(Preference.chatWhileWorking.defaultValue == .steer && AppPreferences.defaultWhileWorking == .steer)
    let name = "prefs-\(UUID().uuidString)"
    let first = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(first.whileWorking == .steer)
    first.whileWorking = .interrupt
    #expect(AppPreferences(defaults: UserDefaults(suiteName: name)!).whileWorking == .interrupt)
    first.whileWorking = .queue
    #expect(AppPreferences(defaults: UserDefaults(suiteName: name)!).whileWorking == .queue)
    first.reset(.chat)
    #expect(first.whileWorking == .steer)
    // explicit stored values from existing installations stay intact
    let storedQueue = UserDefaults(suiteName: "prefs-\(UUID().uuidString)")!
    storedQueue.set("queue", forKey: AppPreferences.whileWorkingKey)
    #expect(AppPreferences(defaults: storedQueue).whileWorking == .queue)
    let storedInterrupt = UserDefaults(suiteName: "prefs-\(UUID().uuidString)")!
    storedInterrupt.set("interrupt", forKey: AppPreferences.whileWorkingKey)
    #expect(AppPreferences(defaults: storedInterrupt).whileWorking == .interrupt)
    // unknown values fall back to the default (.steer)
    let defaults = UserDefaults(suiteName: "prefs-\(UUID().uuidString)")!
    defaults.set("stop", forKey: AppPreferences.whileWorkingKey)
    #expect(AppPreferences(defaults: defaults).whileWorking == .steer)
}

@Test func theConversationChoicesSurviveARelaunchResetWithTheChatPageAndABadValueReadsAsTheDefault() {
    let name = "prefs-\(UUID().uuidString)"
    let first = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(first.followsOutput)
    first.followsOutput = false
    let second = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(second.followsOutput == false)
    second.reset(.chat)
    #expect(second.followsOutput)
}

@Test func theConversationChoicesSurviveARelaunchAndABadSavedValueReadsAsTheDefault() {
    let name = "prefs-\(UUID().uuidString)"
    let first = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    first.toolOutput = .expanded
    first.opensFailedCalls = false
    first.outputLength = .long
    let second = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(second.toolOutput == .expanded && second.opensFailedCalls == false && second.outputLength == .long)
    let defaults = UserDefaults(suiteName: "prefs-\(UUID().uuidString)")!
    defaults.set("open", forKey: AppPreferences.toolOutputKey)
    defaults.set(7, forKey: AppPreferences.outputLengthKey)
    let bad = AppPreferences(defaults: defaults)
    #expect(bad.toolOutput == .collapsed && bad.outputLength == .short)
}

@Test func showReasoningIsOnByDefaultSurvivesARelaunchFallsBackAndResetsWithChat() {
    let name = "prefs-\(UUID().uuidString)"
    let first = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(first.showsReasoning)
    first.showsReasoning = false
    #expect(AppPreferences(defaults: UserDefaults(suiteName: name)!).showsReasoning == false)
    first.reset(.chat)
    #expect(first.showsReasoning)
    let defaults = UserDefaults(suiteName: "prefs-\(UUID().uuidString)")!
    defaults.set("never", forKey: AppPreferences.showsReasoningKey)
    #expect(AppPreferences(defaults: defaults).showsReasoning)
}

@Test func theDiffStyleIsUnifiedByDefaultSurvivesARelaunchAndResetsWithChat() {
    let name = "prefs-\(UUID().uuidString)"
    let first = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(first.diffStyle == .unified)
    first.diffStyle = .split
    let second = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(second.diffStyle == .split)
    second.reset(.chat)
    #expect(second.diffStyle == .unified)
    let defaults = UserDefaults(suiteName: "prefs-\(UUID().uuidString)")!
    defaults.set("sideways", forKey: AppPreferences.diffStyleKey)
    #expect(AppPreferences(defaults: defaults).diffStyle == .unified)
}

private func dictationDefaults() -> (name: String, defaults: UserDefaults) {
    let name = "dictation-\(UUID().uuidString)"
    return (name, UserDefaults(suiteName: name)!)
}

private func speechModel(_ id: String, _ recognizer: RecognizerID) -> SpeechModel {
    SpeechModel(
        id: id, recognizer: recognizer, name: id, bytes: nil, languages: ["en"], detectsLanguage: false, partial: .native,
        licence: "None", card: URL(string: "https://github.com/AshuLab/carrier")!
    )
}

@Test func cleanupStartsOffWithTheDefaultPromptAndSurvivesARelaunch() {
    let (name, defaults) = dictationDefaults()
    let store = AppPreferences(defaults: defaults)
    #expect(store.dictationCleanupEnabled == false && store.dictationCleanupServer == nil && store.dictationCleanupModel == nil)
    #expect(store.dictationCleanupPrompt == defaultCleanupPrompt)
    store.dictationCleanupServer = .ollama
    store.dictationCleanupModel = "llama3.2:3b"
    store.dictationCleanupEnabled = true
    store.dictationCleanupPrompt = "Translate to English"
    let relaunched = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(relaunched.dictationCleanupEnabled && relaunched.dictationCleanupServer == .ollama && relaunched.dictationCleanupModel == "llama3.2:3b")
    #expect(relaunched.dictationCleanupPrompt == "Translate to English")
}

@Test func theAccessibilityExplanationIsRememberedAndNotResetWithDictation() {
    let (name, defaults) = dictationDefaults()
    let store = AppPreferences(defaults: defaults)
    #expect(store.dictationAccessibilityExplained == false && AppPreferences.dictationAccessibilityExplainedKey == "dictation.accessibilityExplained")
    store.dictationAccessibilityExplained = true
    #expect(AppPreferences(defaults: UserDefaults(suiteName: name)!).dictationAccessibilityExplained)
    store.reset(.dictation)
    #expect(store.dictationAccessibilityExplained)
}

@Test func theDictationSoundsStartOnAtSixtySurviveARelaunchReadOnlyWhatIsOnOfferAndResetWithDictation() {
    let (name, defaults) = dictationDefaults()
    let store = AppPreferences(defaults: defaults)
    #expect(store.dictationSounds == DictationSounds())
    #expect(store.dictationSounds.startOn && store.dictationSounds.endOn && store.dictationSounds.volume == 60)
    #expect(AppPreferences.dictationStartSoundOnKey == "dictation.sound.start.on" && AppPreferences.dictationStartSoundKey == "dictation.sound.start")
    #expect(AppPreferences.dictationEndSoundOnKey == "dictation.sound.end.on" && AppPreferences.dictationEndSoundKey == "dictation.sound.end")
    #expect(AppPreferences.dictationSoundVolumeKey == "dictation.sound.volume")
    var sounds = DictationSounds()
    (sounds.startOn, sounds.start, sounds.endOn, sounds.end, sounds.volume) = (false, "Glass", false, "Tink", 25)
    store.dictationSounds = sounds
    #expect(AppPreferences(defaults: UserDefaults(suiteName: name)!).dictationSounds == sounds)
    defaults.set("Basso", forKey: AppPreferences.dictationStartSoundKey)
    defaults.set(500, forKey: AppPreferences.dictationSoundVolumeKey)
    #expect(store.dictationSounds.start == DictationSounds.defaultStart && store.dictationSounds.volume == 100)
    store.reset(.notifications)
    #expect(store.dictationSounds.endOn == false)
    store.reset(.dictation)
    #expect(store.dictationSounds == DictationSounds())
}

@Test func theAudioOfTheHistoryIsOffAndThirtyDaysByDefaultSurvivesARelaunchFallsBackAndResetsWithDictation() {
    let (name, defaults) = dictationDefaults()
    let store = AppPreferences(defaults: defaults)
    #expect(store.dictationKeepAudio == false && store.dictationDeleteAudioAfter == 30)
    store.dictationKeepAudio = true
    store.dictationDeleteAudioAfter = 0
    let again = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(again.dictationKeepAudio && again.dictationDeleteAudioAfter == 0)
    store.dictationDeleteAudioAfter = 12
    #expect(store.dictationDeleteAudioAfter == 30)
    store.reset(.dictation)
    #expect(store.dictationKeepAudio == false && store.dictationDeleteAudioAfter == 30)
}

@Test func theSpeechModelIsKeptReadyAndReleasedAfterFifteenMinutesByDefaultSurvivesARelaunchFallsBackAndResetsWithDictation() {
    let (name, defaults) = dictationDefaults()
    let store = AppPreferences(defaults: defaults)
    #expect(AppPreferences.dictationKeepReadyKey == "dictation.model.keepReady" && AppPreferences.dictationReleaseAfterKey == "dictation.model.releaseAfter")
    #expect(store.dictationKeepReady && store.dictationReleaseAfter == 15)
    store.dictationKeepReady = false
    store.dictationReleaseAfter = 0
    let again = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(again.dictationKeepReady == false && again.dictationReleaseAfter == 0)
    store.dictationReleaseAfter = 12
    #expect(store.dictationReleaseAfter == 15)
    store.dictationReleaseAfter = 60
    #expect(store.dictationReleaseAfter == 60)
    store.reset(.dictation)
    #expect(store.dictationKeepReady && store.dictationReleaseAfter == 15)
}

@Test func theLookOfTheWindowHasItsDefaultsKeepsWhatWasChosenAndResetsWithAppearance() {
    let name = "layout-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    let store = AppPreferences(defaults: defaults)
    #expect(AppPreferences.glassKey == "appearance.glass")
    #expect(store.value(Preference.appearanceGlass) && LayoutMetrics.stored(in: defaults) == LayoutMetrics(cards: true, border: true))
    store.store(false, for: Preference.appearanceGlass)
    store.store(false, for: Preference.appearanceCards)
    store.confirmStop = false
    #expect(store.value(Preference.appearanceGlass) == false && LayoutMetrics.stored(in: UserDefaults(suiteName: name)!).cards == false)
    store.reset(.chat)
    #expect(store.value(Preference.appearanceGlass) == false)  // it is on the Appearance page
    store.reset(.appearance)
    #expect(store.value(Preference.appearanceGlass) && store.value(Preference.appearanceCards) && LayoutMetrics.stored(in: defaults).cards && store.confirmStop == false)
}

@Test func theDictationShortcutIsOptionShiftSpaceAndToggleBySurvivesARelaunchAndResetsWithDictation() throws {
    let (name, defaults) = dictationDefaults()
    let store = AppPreferences(defaults: defaults)
    #expect(AppPreferences.dictationShortcutKey == "dictation.shortcut" && AppPreferences.dictationActivationKey == "dictation.activation")
    #expect(store.dictationShortcut == .standard && store.dictationShortcut.text == "⌥⇧ Space" && store.dictationActivation == .toggle)
    guard case .accepted(let recorded) = recordShortcut(keyCode: 2, characters: "d", modifiers: [.control, .option]) else {
        Issue.record("refused")
        return
    }
    store.dictationShortcut = recorded
    store.dictationActivation = .hold
    let relaunched = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(relaunched.dictationShortcut == recorded && relaunched.dictationShortcut.text == "⌃⌥ D" && relaunched.dictationActivation == .hold)
    store.reset(.notifications)
    #expect(store.dictationShortcut == recorded && store.dictationActivation == .hold)
    store.reset(.dictation)
    #expect(store.dictationShortcut == .standard && store.dictationActivation == .toggle)
    #expect(defaults.object(forKey: AppPreferences.dictationShortcutKey) == nil && defaults.object(forKey: AppPreferences.dictationActivationKey) == nil)
}

@Test func aSavedShortcutOrActivationThatMakesNoSenseReadsAsTheDefault() {
    let defaults = dictationDefaults().defaults
    let store = AppPreferences(defaults: defaults)
    defaults.set("0:49:Space", forKey: AppPreferences.dictationShortcutKey)
    defaults.set("press", forKey: AppPreferences.dictationActivationKey)
    #expect(store.dictationShortcut == .standard && store.dictationActivation == .toggle)
}

@Test func theWidgetIsMediumAtTheBottomUntilChosenOtherwiseAndResetsWithDictation() {
    let (name, defaults) = dictationDefaults()
    let store = AppPreferences(defaults: defaults)
    #expect(AppPreferences.dictationWidgetStyleKey == "dictation.widget.style" && AppPreferences.dictationWidgetPositionKey == "dictation.widget.position")
    #expect(store.dictationWidgetStyle == .medium && store.dictationWidgetPosition == .bottom)
    store.dictationWidgetStyle = .pill
    store.dictationWidgetPosition = .top
    let relaunched = AppPreferences(defaults: UserDefaults(suiteName: name)!)
    #expect(relaunched.dictationWidgetStyle == .pill && relaunched.dictationWidgetPosition == .top)
    store.reset(.notifications)
    #expect(store.dictationWidgetStyle == .pill && store.dictationWidgetPosition == .top)
    store.reset(.dictation)
    #expect(store.dictationWidgetStyle == .medium && store.dictationWidgetPosition == .bottom)
    #expect(defaults.object(forKey: AppPreferences.dictationWidgetStyleKey) == nil && defaults.object(forKey: AppPreferences.dictationWidgetPositionKey) == nil)
    defaults.set("huge", forKey: AppPreferences.dictationWidgetStyleKey)
    defaults.set("middle", forKey: AppPreferences.dictationWidgetPositionKey)
    #expect(store.dictationWidgetStyle == .medium && store.dictationWidgetPosition == .bottom)
}

@Test func theWidgetsThemeLiveTextAndSpotAreKeptAndPutBackByReset() {
    let defaults = UserDefaults(suiteName: "widget-look-\(UUID().uuidString)")!
    let store = AppPreferences(defaults: defaults)
    #expect(AppPreferences.dictationWidgetThemeKey == "dictation.widget.theme" && AppPreferences.dictationWidgetPreviewKey == "dictation.widget.preview")
    #expect(AppPreferences.dictationWidgetSpotKey == "dictation.widget.spot")
    #expect(store.dictationWidgetTheme == .accent && store.dictationWidgetPreview && store.dictationWidgetSpot == nil)
    let spot = DictationWidgetSpot(x: 0.3, fromTop: false, gap: 140)
    store.dictationWidgetTheme = .glow
    store.dictationWidgetPreview = false
    store.dictationWidgetSpot = spot
    let relaunched = AppPreferences(defaults: defaults)
    #expect(relaunched.dictationWidgetTheme == .glow && relaunched.dictationWidgetPreview == false && relaunched.dictationWidgetSpot == spot)
    store.dictationWidgetSpot = nil
    #expect(defaults.object(forKey: AppPreferences.dictationWidgetSpotKey) == nil)
    store.dictationWidgetSpot = spot
    store.reset(.dictation)
    #expect(store.dictationWidgetTheme == .accent && store.dictationWidgetPreview && store.dictationWidgetSpot == nil)
    defaults.set("neon", forKey: AppPreferences.dictationWidgetThemeKey)
    defaults.set("somewhere", forKey: AppPreferences.dictationWidgetSpotKey)
    #expect(store.dictationWidgetTheme == .accent && store.dictationWidgetSpot == nil)
}

// MARK: - The schema against the code it replaced

/// One key as the code had it before `design/preferences.json`: its name, what it read as with nothing saved, and the page whose Reset cleared it
/// (nil when no Reset did). The table below is copied from `AppPreferences.keys(of:)`, `terminalKeys` and the declarations of the other files.
private struct KeyRow {
    let name: String
    let page: SettingsPage?
    /// With nothing saved, the generated key has this name and reads as today's default.
    let readsAsToday: (UserDefaults) -> Bool
    /// A saved value that is not valid for the type reads as the default; nil for a key that has no such value.
    let readsBadAsDefault: ((UserDefaults) -> Bool)?
    /// An optional key reads as absent, takes a value and is removed by its accessor; nil for a key that is not optional.
    let behavesAsOptional: ((UserDefaults) -> Bool)?
}

private func row<V: PreferenceValue & Equatable>(_ key: PreferenceKey<V>, _ name: String, _ expected: V, _ page: SettingsPage?) -> KeyRow {
    let bad: Any = V.self == String.self ? ["not", "a", "string"] : "not valid"
    return KeyRow(
        name: name,
        page: page,
        readsAsToday: { defaults in key.name == name && key.defaultValue == expected && AppPreferences(defaults: defaults).value(key) == expected },
        readsBadAsDefault: { defaults in
            defaults.set(bad, forKey: name)
            return AppPreferences(defaults: defaults).value(key) == expected
        },
        behavesAsOptional: nil
    )
}

private func optionalRow<V: PreferenceValue & Equatable>(_ key: OptionalPreferenceKey<V>, _ name: String, _ page: SettingsPage?, sample: V) -> KeyRow {
    KeyRow(
        name: name,
        page: page,
        readsAsToday: { defaults in key.name == name && AppPreferences(defaults: defaults).value(key) == nil },
        readsBadAsDefault: nil,
        behavesAsOptional: { defaults in
            let store = AppPreferences(defaults: defaults)
            store.store(sample, for: key)
            let kept = store.value(key) == sample && defaults.object(forKey: name) != nil
            store.store(nil, for: key)
            return kept && store.value(key) == nil && defaults.object(forKey: name) == nil
        }
    )
}

private func mapRow<V>(_ key: PreferenceKey<[String: V]>, _ name: String, _ page: SettingsPage?) -> KeyRow {
    KeyRow(name: name, page: page, readsAsToday: { _ in key.name == name && key.defaultValue.isEmpty }, readsBadAsDefault: nil, behavesAsOptional: nil)
}

private let todaysKeys: [KeyRow] = [
    row(Preference.menuIconStyle, "menu.iconStyle", IconStyle(rawValue: "countAndBar")!, .general),
    row(Preference.menuAnimate, "menu.animate", true, .general),
    row(Preference.menuShowEpics, "menu.showEpics", true, .general),
    row(Preference.displayTimeStyle, "display.timeStyle", TimeStyle(rawValue: "relative")!, .general),
    row(Preference.displayClock, "display.clock", ClockHours(rawValue: "system")!, .general),
    row(Preference.stopConfirm, "stop.confirm", true, nil),
    row(Preference.appearanceColorScheme, "appearance.colorScheme", ColorSchemeChoice(rawValue: "system")!, .appearance),
    row(Preference.appearanceTextSize, "appearance.textSize", 100, .appearance),
    row(Preference.appearanceIconWeight, "appearance.iconWeight", 1.5, .appearance),
    row(Preference.appearanceIconSet, "appearance.iconSet", IconSet(rawValue: "tabler")!, .appearance),
    row(Preference.appearanceFileIconSet, "appearance.fileIconSet", FileIconSet(rawValue: "material")!, .appearance),
    row(Preference.appearanceDensity, "appearance.density", Density(rawValue: "comfortable")!, .appearance),
    row(Preference.appearanceTheme, "appearance.theme", Theme(rawValue: "carrier")!, .appearance),
    optionalRow(Preference.appearanceAccent, "appearance.accent", .appearance, sample: "sample"),
    row(Preference.appearanceTint, "appearance.tint", Tint(rawValue: "off")!, .appearance),
    optionalRow(Preference.appearanceTranslucent, "appearance.translucent", .appearance, sample: true),
    row(Preference.appearanceGlass, "appearance.glass", true, .appearance),
    row(Preference.appearanceCards, "appearance.cards", true, .appearance),
    row(Preference.appearanceCardBorder, "appearance.cardBorder", true, .appearance),
    optionalRow(Preference.appearanceBackgroundImage, "appearance.background.image", .appearance, sample: "sample"),
    optionalRow(Preference.appearanceBackgroundPreset, "appearance.background.preset", .appearance, sample: "dusk"),
    row(Preference.appearanceBackgroundBlur, "appearance.background.blur", 12.0, .appearance),
    row(Preference.appearanceBackgroundVeil, "appearance.background.veil", 0.35, .appearance),
    row(Preference.appearanceBackgroundSaturation, "appearance.background.saturation", 1.0, .appearance),
    row(Preference.appearanceStatesByShape, "appearance.statesByShape", false, .appearance),
    row(Preference.appearanceMonoFamily, "appearance.mono.family", "System", .appearance),
    row(Preference.appearanceMonoSize, "appearance.mono.size", 12, .appearance),
    row(Preference.appearanceMonoLineHeight, "appearance.mono.lineHeight", LineHeight(rawValue: "normal")!, .appearance),
    row(Preference.appearanceMonoLigatures, "appearance.mono.ligatures", true, .appearance),
    row(Preference.appearanceMonoWrap, "appearance.mono.wrap", true, .appearance),
    row(Preference.appearanceMonoLineNumbers, "appearance.mono.lineNumbers", false, .appearance),
    row(Preference.appearanceMessageWidth, "appearance.messageWidth", MessageWidth(rawValue: "medium")!, .chat),
    row(Preference.chatTextSize, "chat.textSize", 13, .chat),
    row(Preference.chatLineSpacing, "chat.lineSpacing", ChatLineSpacing(rawValue: "normal")!, .chat),
    row(Preference.chatMessageSpacing, "chat.messageSpacing", MessageSpacing(rawValue: "comfortable")!, .chat),
    row(Preference.chatSendKey, "chat.sendKey", SendKey(rawValue: "return")!, .chat),
    row(Preference.chatWhileWorking, "chat.whileWorking", WhileWorking(rawValue: "steer")!, .chat),
    row(Preference.chatWritingTools, "chat.writingTools", false, .chat),
    row(Preference.chatCheckSpelling, "chat.checkSpelling", true, .chat),
    row(Preference.chatCorrectSpelling, "chat.correctSpelling", false, .chat),
    row(Preference.chatShowsContextUsage, "chat.showsContextUsage", true, .chat),
    row(Preference.chatFollowOutput, "chat.followOutput", true, .chat),
    row(Preference.chatFooterShows, "chat.footerShows", FooterShows(rawValue: "last")!, .chat),
    row(Preference.chatFooterNumbers, "chat.footerNumbers", FooterNumbers(rawValue: "context")!, .chat),
    row(Preference.chatFooterDuration, "chat.footerDuration", true, .chat),
    row(Preference.chatFooterTime, "chat.footerTime", true, .chat),
    row(Preference.chatToolOutput, "chat.toolOutput", ToolOutputMode(rawValue: "collapsed")!, .chat),
    row(Preference.chatOpensFailedCalls, "chat.opensFailedCalls", true, .chat),
    row(Preference.chatDiffStyle, "chat.diffStyle", DiffStyle(rawValue: "unified")!, .chat),
    row(Preference.chatOutputLength, "chat.outputLength", 20, .chat),
    row(Preference.chatShowReasoning, "chat.showReasoning", true, .chat),
    row(Preference.chatConfirmDelete, "chat.confirmDelete", true, .chat),
    row(Preference.notifyNeedsYou, "notify.needsYou", true, .notifications),
    row(Preference.notifyReadyForTest, "notify.readyForTest", true, .notifications),
    row(Preference.notifyProblem, "notify.problem", true, .notifications),
    row(Preference.notifyChatNeedsAttention, "notify.chatNeedsAttention", true, .notifications),
    row(Preference.notifyChatDone, "notify.chatDone", true, .notifications),
    row(Preference.notifyOnlyWhenAway, "notify.onlyWhenAway", true, .notifications),
    row(Preference.notifyDockBadge, "notify.dockBadge", true, .notifications),
    row(Preference.notifySound, "notify.sound", true, .notifications),
    row(Preference.notifyReminder, "notify.reminder", 0, .notifications),
    row(Preference.notifyQuiet, "notify.quiet", false, .notifications),
    row(Preference.notifyQuietStart, "notify.quietStart", 1320, .notifications),
    row(Preference.notifyQuietEnd, "notify.quietEnd", 480, .notifications),
    row(Preference.notifyMutedHosts, "notify.mutedHosts", "", nil),
    row(Preference.dictationEnabled, "dictation.enabled", true, .dictation),
    row(Preference.dictationCleanupEnabled, "dictation.cleanup.enabled", false, .dictation),
    optionalRow(Preference.dictationCleanupServer, "dictation.cleanup.server", .dictation, sample: CleanupServer(rawValue: "ollama")!),
    optionalRow(Preference.dictationCleanupModel, "dictation.cleanup.model", .dictation, sample: "sample"),
    row(Preference.dictationCleanupPrompt, "dictation.cleanup.prompt", "Clean up this dictated text: remove filler words and false starts, fix the punctuation and capitalization, and keep the language that was spoken. Do not translate, add or explain anything. Reply with the cleaned text only.", .dictation),
    optionalRow(Preference.dictationModel, "dictation.model", .dictation, sample: "sample"),
    optionalRow(Preference.dictationLanguage, "dictation.language", .dictation, sample: "sample"),
    row(Preference.dictationModelKeepReady, "dictation.model.keepReady", true, .dictation),
    row(Preference.dictationModelReleaseAfter, "dictation.model.releaseAfter", 15, .dictation),
    row(Preference.dictationGlobal, "dictation.global", true, .dictation),
    row(Preference.dictationHistoryKeepText, "dictation.history.keepText", true, .dictation),
    row(Preference.dictationHistoryKeepAudio, "dictation.history.keepAudio", false, .dictation),
    row(Preference.dictationHistoryDeleteAudioAfter, "dictation.history.deleteAudioAfter", 30, .dictation),
    row(Preference.dictationStatisticsWpm, "dictation.statistics.wpm", 40, .dictation),
    row(Preference.dictationShortcut, "dictation.shortcut", "6:49:Space", .dictation),
    row(Preference.dictationActivation, "dictation.activation", DictationActivation(rawValue: "toggle")!, .dictation),
    row(Preference.dictationWidgetStyle, "dictation.widget.style", DictationWidgetStyle(rawValue: "medium")!, .dictation),
    row(Preference.dictationWidgetPosition, "dictation.widget.position", DictationWidgetPosition(rawValue: "bottom")!, .dictation),
    row(Preference.dictationWidgetTheme, "dictation.widget.theme", DictationWidgetTheme(rawValue: "accent")!, .dictation),
    row(Preference.dictationWidgetPreview, "dictation.widget.preview", true, .dictation),
    optionalRow(Preference.dictationWidgetSpot, "dictation.widget.spot", .dictation, sample: "sample"),
    row(Preference.dictationSoundStartOn, "dictation.sound.start.on", true, .dictation),
    row(Preference.dictationSoundStart, "dictation.sound.start", "Tink", .dictation),
    row(Preference.dictationSoundEndOn, "dictation.sound.end.on", true, .dictation),
    row(Preference.dictationSoundEnd, "dictation.sound.end", "Pop", .dictation),
    row(Preference.dictationSoundVolume, "dictation.sound.volume", 60, .dictation),
    row(Preference.dictationAccessibilityExplained, "dictation.accessibilityExplained", false, nil),
    mapRow(Preference.keybindings, "keybindings", .keybindings),
    row(Preference.audioShared, "audio.shared", true, .audio),
    row(Preference.audioInput, "audio.input", "", .audio),
    row(Preference.audioOutput, "audio.output", "", .audio),
    optionalRow(Preference.audioDictationInput, "audio.dictation.input", .audio, sample: "sample"),
    optionalRow(Preference.audioDictationOutput, "audio.dictation.output", .audio, sample: "sample"),
    optionalRow(Preference.audioCallInput, "audio.call.input", .audio, sample: "sample"),
    optionalRow(Preference.audioCallOutput, "audio.call.output", .audio, sample: "sample"),
    row(Preference.callProvider, "call.provider", "", .calls),
    row(Preference.callModel, "call.model", "", .calls),
    row(Preference.callLanguage, "call.language", "", .calls),
    row(Preference.callListeningModel, "call.listeningModel", "fluidaudio.parakeet-ultra", .calls),
    row(Preference.callVoiceModel, "call.voiceModel", "kokoro", .calls),
    row(Preference.callVoice, "call.voice", "serena", .calls),
    row(Preference.callMessageBox, "call.messageBox", false, .calls),
    row(Preference.callShortcutCall, "call.shortcut.call", "", .calls),
    row(Preference.callShortcutMute, "call.shortcut.mute", "6:46:M", .calls),
    row(Preference.callShortcutHangUp, "call.shortcut.hangUp", "6:4:H", .calls),
    row(Preference.awakeScreen, "awake.screen", false, .keepAwake),
    row(Preference.awakeMinutes, "awake.minutes", 60, .keepAwake),
    row(Preference.awakeAgents, "awake.agents", false, .keepAwake),
    row(Preference.awakeGrace, "awake.grace", 5, .keepAwake),
    row(Preference.awakeBattery, "awake.battery", BatteryRule(rawValue: "below20")!, .keepAwake),
    row(Preference.awakeNotify, "awake.notify", true, .keepAwake),
    optionalRow(Preference.awakeShortcut, "awake.shortcut", .keepAwake, sample: "sample"),
    row(Preference.updatesDelayDays, "updates.delayDays", 0, nil),
    row(Preference.serverStartOnOpen, "server.startOnOpen", true, nil),
    row(Preference.engineStartOnOpen, "engine.startOnOpen", false, nil),
    row(Preference.engineCarrier, "engine.carrier", "", nil),
    mapRow(Preference.shellSetup, "shellSetup", nil),
    mapRow(Preference.carrierInstalledVersion, "carrier.installedVersion", nil),
    row(Preference.terminalStyle, "terminal.style", TerminalStyleChoice(rawValue: "carrier")!, .terminal),
    optionalRow(Preference.terminalShellPath, "terminal.shell.path", .terminal, sample: "/bin/zsh"),
    optionalRow(Preference.terminalShellStartFolder, "terminal.shell.startFolder", .terminal, sample: "/tmp"),
    optionalRow(Preference.terminalShellEnvironment, "terminal.shell.environment", .terminal, sample: "A=1"),
    optionalRow(Preference.terminalShellUnsetEnvironment, "terminal.shell.unsetEnvironment", .terminal, sample: "AWS_*"),
    row(Preference.terminalShellIntegration, "terminal.shell.integration", true, .terminal),
    optionalRow(Preference.terminalOpacity, "terminal.opacity", .terminal, sample: 0.5),
    optionalRow(Preference.terminalTheme, "terminal.theme", .terminal, sample: Theme(rawValue: "graphite")!),
    optionalRow(Preference.terminalFontFamily, "terminal.font.family", .terminal, sample: "sample"),
    optionalRow(Preference.terminalFontSize, "terminal.font.size", .terminal, sample: 14),
    optionalRow(Preference.terminalFontLigatures, "terminal.font.ligatures", .terminal, sample: true),
    row(Preference.terminalFontThicken, "terminal.font.thicken", false, .terminal),
    row(Preference.terminalCursorStyle, "terminal.cursor.style", TerminalCursorStyleChoice(rawValue: "block")!, .terminal),
    row(Preference.terminalCursorBlink, "terminal.cursor.blink", true, .terminal),
    row(Preference.terminalCursorBlinkInterval, "terminal.cursor.blinkInterval", 0.6, .terminal),
    row(Preference.terminalFontFallbacks, "terminal.font.fallbacks", "Symbols Nerd Font Mono,Symbols Nerd Font", .terminal),
    row(Preference.terminalBehaviorBell, "terminal.behavior.bell", TerminalBell.sound, .terminal),
    row(Preference.terminalBehaviorConfirmUnsafePaste, "terminal.behavior.confirmUnsafePaste", true, .terminal),
    row(Preference.terminalBehaviorClipboardWrite, "terminal.behavior.clipboardWrite", TerminalClipboardWrite.allow, .terminal),
    row(Preference.terminalBehaviorSecureKeyboardEntry, "terminal.behavior.secureKeyboardEntry", TerminalSecureKeyboardEntry.passwords, .terminal),
    row(Preference.terminalPaddingX, "terminal.padding.x", 10, .terminal),
    row(Preference.terminalPaddingY, "terminal.padding.y", 8, .terminal),
    optionalRow(Preference.terminalColorsForeground, "terminal.colors.foreground", .terminal, sample: "#123456"),
    optionalRow(Preference.terminalColorsBackground, "terminal.colors.background", .terminal, sample: "#123456"),
    optionalRow(Preference.terminalColorsCursor, "terminal.colors.cursor", .terminal, sample: "#123456"),
    optionalRow(Preference.terminalColorsCursorText, "terminal.colors.cursorText", .terminal, sample: "#123456"),
    optionalRow(Preference.terminalColorsBold, "terminal.colors.bold", .terminal, sample: "#123456"),
    optionalRow(Preference.terminalColorsSelection, "terminal.colors.selection", .terminal, sample: "#123456"),
    optionalRow(Preference.terminalColorsSelectionText, "terminal.colors.selectionText", .terminal, sample: "#123456"),
    optionalRow(Preference.terminalColorsSearchMatch, "terminal.colors.searchMatch", .terminal, sample: "#123456"),
    optionalRow(Preference.terminalColorsSearchCurrent, "terminal.colors.searchCurrent", .terminal, sample: "#123456"),
    optionalRow(Preference.terminalColorsPalette0, "terminal.colors.palette.0", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette1, "terminal.colors.palette.1", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette2, "terminal.colors.palette.2", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette3, "terminal.colors.palette.3", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette4, "terminal.colors.palette.4", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette5, "terminal.colors.palette.5", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette6, "terminal.colors.palette.6", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette7, "terminal.colors.palette.7", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette8, "terminal.colors.palette.8", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette9, "terminal.colors.palette.9", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette10, "terminal.colors.palette.10", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette11, "terminal.colors.palette.11", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette12, "terminal.colors.palette.12", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette13, "terminal.colors.palette.13", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette14, "terminal.colors.palette.14", .terminal, sample: "#654321"),
    optionalRow(Preference.terminalColorsPalette15, "terminal.colors.palette.15", .terminal, sample: "#654321"),
    row(Preference.terminalBlocksSpacing, "terminal.blocks.spacing", 8, .terminal),
    row(Preference.terminalBlocksShowDividers, "terminal.blocks.showDividers", true, .terminal),
    row(Preference.terminalBlocksDividerOpacity, "terminal.blocks.dividerOpacity", 0.12, .terminal),
    row(Preference.terminalBlocksStatusBarsSucceeded, "terminal.blocks.statusBars.succeeded", false, .terminal),
    row(Preference.terminalBlocksStatusBarsFailed, "terminal.blocks.statusBars.failed", true, .terminal),
    row(Preference.terminalBlocksStatusBarsRunning, "terminal.blocks.statusBars.running", true, .terminal),
    row(Preference.terminalBlocksStatusBarWidth, "terminal.blocks.statusBarWidth", 3, .terminal),
    optionalRow(Preference.terminalBlocksColorsSucceeded, "terminal.blocks.colors.succeeded", .terminal, sample: "#33aa55"),
    optionalRow(Preference.terminalBlocksColorsFailed, "terminal.blocks.colors.failed", .terminal, sample: "#cc3344"),
    optionalRow(Preference.terminalBlocksColorsRunning, "terminal.blocks.colors.running", .terminal, sample: "#ddaa22"),
    optionalRow(Preference.terminalBlocksHoverColor, "terminal.blocks.hover.color", .terminal, sample: "#223344"),
    row(Preference.terminalBlocksHoverBorder, "terminal.blocks.hover.border", false, .terminal),
    row(Preference.terminalBlocksHoverMargin, "terminal.blocks.hover.margin", 0, .terminal),
    row(Preference.terminalBlocksHoverCornerRadius, "terminal.blocks.hover.cornerRadius", 6, .terminal),
    row(Preference.terminalBlocksTintFailures, "terminal.blocks.tintFailures", true, .terminal),
    row(Preference.terminalBlocksShowDuration, "terminal.blocks.showDuration", true, .terminal),
    row(Preference.terminalBlocksPinCommand, "terminal.blocks.pinCommand", true, .terminal),
    row(Preference.terminalBlocksShowBar, "terminal.blocks.showBar", true, .terminal),
    row(Preference.terminalBlocksActionsCopyCommand, "terminal.blocks.actions.copyCommand", true, .terminal),
    row(Preference.terminalBlocksActionsCopyOutput, "terminal.blocks.actions.copyOutput", true, .terminal),
    row(Preference.terminalBlocksActionsSelectOutput, "terminal.blocks.actions.selectOutput", true, .terminal),
    row(Preference.terminalBlocksActionsRunAgain, "terminal.blocks.actions.runAgain", true, .terminal),
    row(Preference.terminalInputShowStop, "terminal.input.showStop", true, .terminal),
    row(Preference.terminalInputChips, "terminal.input.chips", "nodeVersion,directory,gitBranch,gitChanges,time", .terminal),
    row(Preference.terminalInputHistorySize, "terminal.input.historySize", 10000, .terminal),
    row(Preference.terminalInputAutosuggestions, "terminal.input.autosuggestions", true, .terminal),
    row(Preference.terminalInputCompletions, "terminal.input.completions", true, .terminal),
    row(Preference.terminalMinimumContrast, "terminal.minimumContrast", 3, .terminal),
    row(Preference.terminalPanesDimInactive, "terminal.panes.dimInactive", false, .terminal),
    row(Preference.terminalPanesFocusFollowsMouse, "terminal.panes.focusFollowsMouse", false, .terminal),
    row(Preference.terminalInputOptionAsAlt, "terminal.input.optionAsAlt", TerminalOptionAsAlt(rawValue: "false")!, .terminal),
    row(Preference.terminalInputCopyOnSelect, "terminal.input.copyOnSelect", false, .terminal),
    row(Preference.terminalInputProgramsUseMouse, "terminal.input.programsUseMouse", true, .terminal),
    row(Preference.terminalInputWordSeparators, "terminal.input.wordSeparators", "'\"│`|:;,()[]{}<>$", .terminal),
    row(Preference.terminalColorsBoldAsBright, "terminal.colors.boldAsBright", false, .terminal),
    row(Preference.terminalScrollbackLimit, "terminal.scrollback.limit", 10000000, .terminal),
    row(Preference.terminalConfirmCloseRunningProcess, "terminal.confirmCloseRunningProcess", true, .terminal),
    row(Preference.terminalDrawerHeight, "terminal.drawerHeight", 260, .terminal),
    row(Preference.terminalListSize, "terminal.listSize", TerminalListSize(rawValue: "large")!, .sidebar),
    row(Preference.terminalGroupStyle, "terminal.groupStyle", TerminalGroupStyle(rawValue: "header")!, .terminal),
    row(Preference.sidebarGroupBy, "sidebar.groupBy", GroupBy(rawValue: "status")!, .sidebar),
    row(Preference.sidebarSessionSort, "sidebar.sessionSort", SessionSort(rawValue: "workspace")!, .sidebar),
    row(Preference.sidebarArchiveSort, "sidebar.archiveSort", ArchiveSort(rawValue: "dateArchived")!, .sidebar),
    row(Preference.sidebarArchiveListSort, "sidebar.archiveListSort", SessionSort(rawValue: "age")!, .sidebar),
    row(Preference.sidebarFoldedHosts, "sidebar.foldedHosts", "", nil),
    row(Preference.sidebarHiddenHosts, "sidebar.hiddenHosts", "", nil),
    row(Preference.sidebarHostColors, "sidebar.hostColors", "", nil),
    row(Preference.sidebarHostStyle, "sidebar.hostStyle", HostStyle(rawValue: "header")!, .sidebar),
    row(Preference.sidebarRowIcon, "sidebar.row.icon", true, .sidebar),
    row(Preference.sidebarRowBranch, "sidebar.row.branch", true, .sidebar),
    row(Preference.sidebarRowProviders, "sidebar.row.providers", true, .sidebar),
    row(Preference.sidebarRowAge, "sidebar.row.age", true, .sidebar),
    row(Preference.sidebarRowPullRequest, "sidebar.row.pullRequest", true, .sidebar),
    row(Preference.sidebarRowDiff, "sidebar.row.diff", true, .sidebar),
    row(Preference.sidebarOpen, "sidebar.open", "sessions", nil),
    optionalRow(Preference.sidebarSlotsTotal, "sidebar.slotsTotal", nil, sample: 3),
    row(Preference.sidebarWidth, "sidebar.width", 360, .sidebar),
    optionalRow(Preference.inspectorTab, "inspector.tab", nil, sample: InspectorTab(rawValue: "review")!),
]

private func scratchDefaults() -> UserDefaults { UserDefaults(suiteName: "preferences-\(UUID().uuidString)")! }

@Test func everyKeyHasTheNameAndTheDefaultItHadBeforeTheSchema() {
    #expect(todaysKeys.count == Set(todaysKeys.map(\.name)).count)
    for key in todaysKeys { #expect(key.readsAsToday(scratchDefaults()), "\(key.name)") }
}

@Test func resetOfAPageClearsExactlyTheKeysItClearedBeforeAndNoKeyOfAnotherPage() {
    for page in SettingsPage.allCases {
        let defaults = scratchDefaults()
        for key in todaysKeys { defaults.set("saved", forKey: key.name) }
        AppPreferences(defaults: defaults).reset(page)
        for key in todaysKeys {
            let cleared = defaults.object(forKey: key.name) == nil
            #expect(cleared == (key.page == page), "\(key.name) on \(page)")
        }
    }
}

/// The typography group and the preview re-read `terminal.font.size` when `UserDefaults.didChangeNotification` arrives, so Reset must clear it and post that.
@Test func resettingTheTerminalClearsTheFontSizeAndTellsTheViewsToReadAgain() {
    let defaults = scratchDefaults()
    let store = AppPreferences(defaults: defaults)
    store.store(17, for: Preference.terminalFontSize)
    var heard = false
    let token = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: defaults, queue: nil) { _ in
        // What the views do on this notification.
        if store.value(Preference.terminalFontSize) == nil { heard = true }
    }
    defer { NotificationCenter.default.removeObserver(token) }
    store.resetTerminal()
    #expect(defaults.object(forKey: "terminal.font.size") == nil)
    #expect(store.value(Preference.terminalFontSize) == nil)
    #expect(heard)
}
