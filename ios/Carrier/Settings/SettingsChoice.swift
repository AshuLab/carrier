import CarrierCore
import CarrierUI
import SwiftUI

/// A setting with a few choices. As in the iPhone's own Settings it is a row with the choice in force, and a screen of its own to change it:
/// what the choice means is one line under the options, and a sample of what it changes sits above them.
enum SettingsChoice: Hashable {
    case theme, colorScheme, iconSet, iconWeight, font, codeSize, lineHeight, lineSpacing, messageSpacing, whileWorking, timeFormat, clock, lockDelay, cacheLimit
}

/// The row of a choice: its title and the choice in force, which the search can bring into view by `id`.
struct ChoiceRow: View {
    let choice: SettingsChoice
    var id: String?
    let title: String
    let value: String

    var body: some View {
        NavigationLink(value: choice) { LabeledContent(title, value: value) }
            .settingsAnchored(id)
    }
}

/// The screen of one choice: the options with a tick on the one in force (the system's inline picker), a sample where the choice shows, and a line about it.
struct SettingsChoiceScreen: View {
    let choice: SettingsChoice
    @AppStorage(Preference.appearanceTheme) private var theme
    @AppStorage(Preference.appearanceColorScheme) private var colorScheme
    @AppStorage(Preference.appearanceIconSet) private var iconSet
    @AppStorage(Preference.appearanceIconWeight) private var iconWeight
    @AppStorage(Preference.appearanceMonoFamily) private var family
    @AppStorage(Preference.appearanceMonoSize) private var codeSize
    @AppStorage(Preference.appearanceMonoLineHeight) private var lineHeight
    @AppStorage(Preference.chatLineSpacing) private var lineSpacing
    @AppStorage(Preference.chatMessageSpacing) private var messageSpacing
    @AppStorage(Preference.chatWhileWorking) private var whileWorking
    @AppStorage(Preference.displayTimeStyle) private var timeStyle
    @AppStorage(Preference.displayClock) private var clockHours
    @AppStorage(Preference.lockDelay.name) private var lockDelay = Preference.lockDelay.defaultValue
    @AppStorage(Preference.storageCacheLimit) private var cacheLimit
    @Environment(\.colorScheme) private var scheme

    private var page: AppearancePage { appearancePage(textSize: 100, iconWeight: iconWeight, codeSize: Int(codeSize)) }

    private var title: String {
        switch choice {
        case .theme: page.theme
        case .colorScheme: page.colorScheme.title
        case .iconSet: page.iconSet.title
        case .iconWeight: page.iconWeight.title
        case .font: page.font.title
        case .codeSize: page.size.title
        case .lineHeight: page.lineHeight.title
        case .lineSpacing: Copy.chatSettingsLineSpacing()
        case .messageSpacing: Copy.chatSettingsMessageSpacing()
        case .whileWorking: Copy.chatSettingsWhileWorking()
        case .timeFormat: generalPage().timeFormat.title
        case .clock: generalPage().clock.title
        case .lockDelay: Copy.phoneLockAfter()
        case .cacheLimit: Copy.storageLimit()
        }
    }

    var body: some View {
        Group {
            if choice == .theme {
                themes
            } else {
                Form { Group { options }.themedRows() }
            }
        }
        .themedList()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var options: some View {
        switch choice {
        case .theme: EmptyView()
        case .colorScheme:
            picker($colorScheme, ColorSchemeChoice.allCases.map { ($0, $0.title(), "") }, footer: Copy.phoneSettingsSchemeDetail())
        case .iconSet:
            Section { icons }
            picker($iconSet, IconSet.allCases.map { ($0, $0.title(), "") }, footer: Copy.phoneSettingsIconSetDetail())
        case .iconWeight:
            Section { icons }
            Section {
                ValueSlider(
                    value: $iconWeight, range: IconWeight.range, step: IconWeight.step,
                    shown: iconWeight.formatted(.number.precision(.fractionLength(0...2))), name: title, spoken: page.iconWeightValue)
            } footer: { Text(page.iconWeight.detail) }
        case .font:
            Section { code }
            picker(
                Binding(get: { MonospaceStyle.installedFamilies.contains(family) ? family : MonospaceSettings.systemFamily }, set: { family = $0 }),
                ([MonospaceSettings.systemFamily] + MonospaceStyle.installedFamilies).map { ($0, $0, "") }, footer: Copy.phoneSettingsFontDetail())
        case .codeSize:
            Section { code }
            Section {
                ValueSlider(
                    value: $codeSize, range: Double(MonospaceSettings.sizeRange.lowerBound)...Double(MonospaceSettings.sizeRange.upperBound), step: 1,
                    shown: Copy.terminalLookPoints(points: String(Int(codeSize))), name: title, spoken: page.codeSizeValue)
            } footer: { Text(Copy.phoneSettingsCodeSizeDetail()) }
        case .lineHeight:
            Section { code }
            picker($lineHeight, LineHeight.allCases.map { ($0, $0.title(), "") }, footer: page.lineHeight.detail)
        case .lineSpacing:
            conversation
            picker($lineSpacing, ChatLineSpacing.allCases.map { ($0, $0.title(), "") }, footer: Copy.chatSettingsLineSpacingDetail())
        case .messageSpacing:
            conversation
            picker($messageSpacing, MessageSpacing.allCases.map { ($0, $0.title(), "") }, footer: Copy.chatSettingsMessageSpacingDetail())
        case .whileWorking:
            picker(
                $whileWorking,
                [
                    (WhileWorking.steer, Copy.chatSettingsSteer(), Copy.phoneSettingsSteerDetail()),
                    (.queue, Copy.chatSettingsQueueIt(), Copy.phoneSettingsQueueDetail()),
                    (.interrupt, Copy.chatSettingsInterrupt(), Copy.phoneSettingsInterruptDetail()),
                ],
                footer: "")
        case .timeFormat:
            picker($timeStyle, [(TimeStyle.relative, generalPage().relative, "11m"), (.clock, generalPage().clockOption, "14:32")], footer: generalPage().timeFormat.detail)
        case .clock:
            let page = generalPage()
            picker($clockHours, [(ClockHours.system, page.system, ""), (.h12, page.hours12, ""), (.h24, page.hours24, "")], footer: page.clock.detail)
        case .lockDelay:
            picker($lockDelay, LockDelay.allCases.map { ($0, $0.title(), "") }, footer: Copy.phoneLockAfterNote(method: AppLock.method))
        case .cacheLimit:
            picker(
                Binding(get: { CacheLimit.chosen(cacheLimit) }, set: { cacheLimit = $0 }),
                CacheLimit.options.map { ($0, CacheLimit.words(bytes: $0 * 1_000_000), "") }, footer: Copy.storageLimitDetail())
        }
    }

    /// The options of a choice, each with a line of its own where it needs one, the one in force ticked.
    private func picker<Value: Hashable>(_ selection: Binding<Value>, _ all: [(value: Value, title: String, detail: String)], footer: String) -> some View {
        Section {
            Picker(title, selection: selection) {
                ForEach(Array(all.enumerated()), id: \.offset) { _, option in
                    VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                        Text(option.title)
                        if option.detail.isEmpty == false { Text(option.detail).scaledFont(13).foregroundStyle(.secondary) }
                    }
                    .tag(option.value)
                }
            }
            .pickerStyle(.inline).labelsHidden()
        } footer: {
            if footer.isEmpty == false { Text(footer) }
        }
    }

    /// The interface icons in one line, as the weight and the set draw them.
    private var icons: some View {
        HStack {
            ForEach([AppIcon.search, .settings, .folder, .copy, .bell, .trash, .lock, .terminal], id: \.self) { Glyph($0, size: 22).frame(maxWidth: .infinity) }
        }
        .accessibilityHidden(true)
    }

    private var code: some View { CodeBlockView(language: "swift", code: appearanceCodeSample).listRowInsets(EdgeInsets()) }

    private var conversation: some View {
        Section { ChatSample().listRowInsets(EdgeInsets()) }.listRowBackground(Color.clear)
    }

    /// Every theme at once, two to a row, the chosen one with the accent's edge and a tick before its name. The page repaints as one is chosen.
    private var themes: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Tokens.Space.s12), GridItem(.flexible())], spacing: Tokens.Space.s14) {
                ForEach(Theme.allCases, id: \.self) { option in
                    Button { theme = option } label: {
                        VStack(spacing: Tokens.Space.s6) {
                            ThemeTile(theme: option, scheme: scheme == .dark ? .dark : .light)
                                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.card).strokeBorder(theme == option ? Color.accentColor : .clear, lineWidth: 2))
                            HStack(spacing: Tokens.Space.s4) {
                                if theme == option { Glyph(.check, size: 11, bold: true) }
                                Text(option.title()).scaledFont(13)
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.title()).accessibilityAddTraits(theme == option ? .isSelected : [])
                }
            }
            .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s12)
        }
    }
}

/// A small conversation as the chat draws it, with its title and its message box: the line and the message spacing are seen on what they change.
/// The rows are the feed's own, so the sample cannot drift from the chat.
struct ChatSample: View {
    @AppStorage(Preference.chatMessageSpacing) private var messageSpacing
    @AppStorage(Preference.chatShowReasoning) private var showsReasoning

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Glyph(.chevronLeft, size: 14, bold: true)
                Spacer()
                Text(Copy.sidebarSettingsSampleIdle()).scaledFont(14, weight: .semibold).lineLimit(1)
                Spacer()
                Glyph(.dots, size: 14)
            }
            .padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s10)
            Divider()
            VStack(alignment: .leading, spacing: messageSpacing.gap) {
                UserMessage(id: "settings-preview", text: Copy.phoneSettingsPreviewQuestion(), time: nil)
                if showsReasoning { Text(Copy.chatGroupThought()).scaledFont(13).foregroundStyle(.secondary) }
                Text(Copy.chatSummarySteps(count: 3)).scaledFont(13).foregroundStyle(.secondary)
                    .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s6)
                    .background(Color.themeRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.control))
                PhoneMarkdownView(text: Copy.phoneSettingsPreviewAnswer(), key: "settings-preview")
                UserMessage(id: "settings-preview-2", text: Copy.phoneSettingsPreviewQuestionTwo(), time: nil)
                PhoneMarkdownView(text: Copy.phoneSettingsPreviewAnswerTwo(), key: "settings-preview-2")
            }
            .padding(Tokens.Space.s12).frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Text(Copy.phoneMessagePlaceholder()).foregroundStyle(.secondary)
                Spacer()
                Glyph(.arrowUp, size: 14, bold: true).foregroundStyle(.white).frame(width: 28, height: 28).background(Color.accentColor, in: Circle())
            }
            .padding(.leading, Tokens.Space.s14).padding(.trailing, Tokens.Space.s6).padding(.vertical, Tokens.Space.s6)
            .background(Color.themeRaised, in: Capsule()).padding(Tokens.Space.s10)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
