import CarrierCore
import CarrierUI
import SwiftUI

/// How the message box behaves (the key that sends and what the system does to the text), what the conversation does and shows, and whether deleting a session asks first.
struct ChatTabView: View {
    @AppStorage(Preference.chatSendKey) private var sendKey
    @AppStorage(Preference.chatWhileWorking) private var whileWorking
    @AppStorage(Preference.chatWritingTools) private var writingTools
    @AppStorage(Preference.chatCheckSpelling) private var checksSpelling
    @AppStorage(Preference.chatCorrectSpelling) private var correctsSpelling
    @AppStorage(Preference.chatShowsContextUsage) private var showsContextUsage
    @AppStorage(Preference.chatFollowOutput) private var followsOutput
    @AppStorage(Preference.chatFooterShows) private var footerShows
    @AppStorage(Preference.chatFooterNumbers) private var footerNumbers
    @AppStorage(Preference.chatFooterDuration) private var footerDuration
    @AppStorage(Preference.chatFooterTime) private var footerTime
    @AppStorage(Preference.chatToolOutput) private var toolOutput
    @AppStorage(Preference.chatOpensFailedCalls) private var opensFailedCalls
    @AppStorage(Preference.chatDiffStyle) private var diffStyle
    @AppStorage(Preference.chatOutputLength) private var outputLines
    @AppStorage(Preference.chatShowReasoning) private var showsReasoning
    @AppStorage(Preference.appearanceMessageWidth) private var messageWidth
    @AppStorage(Preference.chatTextSize) private var textSize
    @AppStorage(Preference.chatLineSpacing) private var lineSpacing
    @AppStorage(Preference.chatMessageSpacing) private var messageSpacing
    @AppStorage(Preference.chatConfirmDelete) private var confirmDelete
    @State private var previewRoom: CGFloat = 0
    @State private var flipped: Set<String> = []
    /// When the sample was written: two minutes before the page opened, and the same for as long as it is open.
    @State private var sampleTime = Int(Date().timeIntervalSince1970 * 1000) - 120_000

    /// The column of a conversation as the person set it, drawn with the feed's own rows (a message of theirs, the agent's work, its answer and the line under each) in the
    /// middle of a track that is the widest column: the column is to the track as the chosen width is to the widest one, so the four differ in where the lines break and in
    /// how much of the track they take. The answer is the last one of the conversation and answers to the pointer, so the settings of the line under it are seen where they act.
    /// The page draws it once, at the end of the two groups it shows (Text and layout, and Under an answer), which are next to each other.
    private var conversationPreview: some View {
        SettingsPreview {
            VStack(alignment: .leading, spacing: messageSpacing.gap) {
                ForEach(sampleConversation()) { row in
                    let answer: Bool = if case .agent = row { true } else { false }
                    FeedRowView(
                        row: row, time: sampleTime, summary: answer ? sampleSummary : nil, pinned: answer, flipped: $flipped, agent: "claude", host: HostConnections.shared.thisMac.id,
                        commands: [], offersWayOut: false, work: WorkState(live: false, waiting: false, since: nil), forkAt: answer ? 1 : nil
                    )
                }
            }
            .padding(.vertical, Tokens.Space.s12)
            .frame(width: previewRoom * messageWidth.points / MessageWidth.widest.points, alignment: .leading)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { previewRoom = $0 }
            .padding(Tokens.Space.s8)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).strokeBorder(Color.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            .environment(\.feedActions, FeedActions(model: nil, isSample: true))
        }
    }

    private var sampleSummary: TurnSummary {
        var summary = TurnSummary(model: "claude-sonnet-5-5", duration: "26s", input: 18_400, cacheRead: 1_912_300, cacheWrite: 61_200, output: 2_104, contextTokens: 234_712)
        summary.footer = MessageFooterFacts(summary)
        return summary
    }

    var body: some View {
        SettingsPageBody(reset: { AppPreferences().reset(.chat) }) {
            SettingsGroup(id: "message-box", title: Copy.chatSettingsMessageBox()) {
                SettingsTabRow(id: "send-with", title: Copy.chatSettingsSendWith(), detail: Copy.chatSettingsSendWithDetail(), first: true) {
                    ChoicePopUp(label: Copy.chatSettingsSendWith(), options: [(value: SendKey.return, title: Copy.chatSettingsKeyReturn()), (value: .commandReturn, title: Copy.chatSettingsKeyCommandReturn())], selection: $sendKey)
                }
                SettingsTabRow(id: "while-the-agent-works", title: Copy.chatSettingsWhileWorking(), detail: Copy.chatSettingsWhileWorkingDetail()) {
                    ChoicePopUp(
                        label: Copy.chatSettingsWhileWorking(),
                        options: [
                            (value: WhileWorking.steer, title: Copy.chatSettingsSteer()),
                            (value: .queue, title: Copy.chatSettingsQueueIt()),
                            (value: .interrupt, title: Copy.chatSettingsInterrupt()),
                        ],
                        selection: $whileWorking
                    )
                }
                SettingsTabRow(id: "writing-tools", title: Copy.chatSettingsWritingTools(), detail: Copy.chatSettingsWritingToolsDetail()) {
                    Toggle(Copy.chatSettingsWritingTools(), isOn: $writingTools).labelsHidden().toggleStyle(.switch)
                }
                SettingsTabRow(id: "check-spelling", title: Copy.chatSettingsCheckSpelling(), detail: Copy.chatSettingsCheckSpellingDetail()) {
                    Toggle(Copy.chatSettingsCheckSpelling(), isOn: $checksSpelling).labelsHidden().toggleStyle(.switch)
                }
                SettingsTabRow(id: "correct-spelling-automatically", title: Copy.chatSettingsCorrectSpelling(), detail: Copy.chatSettingsCorrectSpellingDetail()) {
                    Toggle(Copy.chatSettingsCorrectSpelling(), isOn: $correctsSpelling).labelsHidden().toggleStyle(.switch)
                }
                SettingsTabRow(id: "context-and-limits", title: Copy.chatSettingsContextAndLimits(), detail: Copy.chatSettingsContextAndLimitsDetail()) {
                    Toggle(Copy.chatSettingsContextAndLimits(), isOn: $showsContextUsage).labelsHidden().toggleStyle(.switch)
                }
            }
            SettingsGroup(id: "conversation", title: Copy.chatSettingsConversation()) {
                SettingsTabRow(id: "follow-new-output", title: Copy.chatSettingsFollowOutput(), detail: Copy.chatSettingsFollowOutputDetail(), first: true) {
                    Toggle(Copy.chatSettingsFollowOutput(), isOn: $followsOutput).labelsHidden().toggleStyle(.switch)
                }
                SettingsTabRow(id: "tool-output", title: Copy.chatSettingsToolOutput(), detail: Copy.chatSettingsToolOutputDetail()) {
                    ChoicePopUp(label: Copy.chatSettingsToolOutput(), options: ToolOutputMode.allCases.map { (value: $0, title: $0.title()) }, selection: $toolOutput)
                }
                // hidden shows none and expanded opens them all: it only decides while they are folded
                let folded = toolOutput == .collapsed
                SettingsTabRow(id: "open-the-calls-that-failed", title: Copy.chatSettingsOpenFailed(), detail: folded ? Copy.chatSettingsOpenFailedDetail() : Copy.chatSettingsOpenFailedOff()) {
                    Toggle(Copy.chatSettingsOpenFailed(), isOn: $opensFailedCalls).labelsHidden().toggleStyle(.switch).disabled(folded == false)
                }
                .foregroundStyle(folded ? Color.primary : Color.secondary)
                SettingsTabRow(id: "diff-style", title: Copy.chatSettingsDiffStyle(), detail: Copy.chatSettingsDiffStyleDetail()) {
                    ChoicePopUp(label: Copy.chatSettingsDiffStyle(), options: DiffStyle.allCases.map { (value: $0, title: $0.title()) }, selection: $diffStyle)
                }
                SettingsTabRow(id: "output-length", title: Copy.chatSettingsOutputLength(), detail: Copy.chatSettingsOutputLengthDetail()) {
                    ChoicePopUp(label: Copy.chatSettingsOutputLength(), options: OutputLength.allCases.map { (value: $0, title: $0.title()) }, selection: Binding(get: { OutputLength(rawValue: outputLines) ?? AppPreferences.defaultOutputLength }, set: { outputLines = $0.rawValue }))
                }
                SettingsTabRow(id: "show-reasoning", title: Copy.chatSettingsShowReasoning(), detail: Copy.chatSettingsShowReasoningDetail()) {
                    Toggle(Copy.chatSettingsShowReasoning(), isOn: $showsReasoning).labelsHidden().toggleStyle(.switch)
                }
            }
            SettingsGroup(id: "layout", title: Copy.chatSettingsLayout()) {
                SettingsTabRow(id: "message-text-size", title: Copy.chatSettingsTextSize(), detail: Copy.chatSettingsTextSizeDetail(), first: true) {
                    ValueSlider(
                        value: $textSize, range: Double(ChatText.sizeRange.lowerBound)...Double(ChatText.sizeRange.upperBound), step: 1,
                        shown: Copy.terminalLookPoints(points: String(Int(textSize))), name: Copy.chatSettingsTextSize(),
                        spoken: Copy.chatSettingsTextSizeValue(size: Int(textSize))
                    )
                    .frame(width: settingsSliderWidth)
                }
                SettingsTabRow(id: "line-spacing", title: Copy.chatSettingsLineSpacing(), detail: Copy.chatSettingsLineSpacingDetail()) {
                    ChoicePopUp(label: Copy.chatSettingsLineSpacing(), options: ChatLineSpacing.allCases.map { (value: $0, title: $0.title()) }, selection: $lineSpacing)
                }
                SettingsTabRow(id: "message-spacing", title: Copy.chatSettingsMessageSpacing(), detail: Copy.chatSettingsMessageSpacingDetail()) {
                    ChoicePopUp(label: Copy.chatSettingsMessageSpacing(), options: MessageSpacing.allCases.map { (value: $0, title: $0.title()) }, selection: $messageSpacing)
                }
                SettingsTabRow(id: "message-width", title: Copy.chatSettingsMessageWidth(), detail: Copy.chatSettingsMessageWidthDetail()) {
                    ChoicePopUp(
                        label: Copy.chatSettingsMessageWidth(), options: MessageWidth.allCases.map { (value: $0, title: Copy.chatSettingsWidthOption(title: $0.title(), points: Int($0.points))) },
                        selection: $messageWidth
                    )
                }
            }
            SettingsGroup(id: "under-an-answer", title: Copy.chatSettingsUnderAnswer()) {
                SettingsTabRow(id: "show-it", title: Copy.chatSettingsFooterShows(), detail: Copy.chatSettingsFooterShowsDetail(), first: true) {
                    ChoicePopUp(label: Copy.chatSettingsFooterShows(), options: FooterShows.allCases.map { (value: $0, title: $0.title()) }, selection: $footerShows)
                }
                SettingsTabRow(id: "numbers", title: Copy.chatSettingsFooterNumbers(), detail: Copy.chatSettingsFooterNumbersDetail()) {
                    ChoicePopUp(label: Copy.chatSettingsFooterNumbers(), options: FooterNumbers.allCases.map { (value: $0, title: $0.title()) }, selection: $footerNumbers)
                }
                SettingsTabRow(id: "how-long-it-took", title: Copy.chatSettingsFooterDuration(), detail: Copy.chatSettingsFooterDurationDetail()) {
                    Toggle(Copy.chatSettingsFooterDuration(), isOn: $footerDuration).labelsHidden().toggleStyle(.switch)
                }
                SettingsTabRow(id: "time", title: Copy.chatSettingsFooterTime(), detail: Copy.chatSettingsFooterTimeDetail()) {
                    Toggle(Copy.chatSettingsFooterTime(), isOn: $footerTime).labelsHidden().toggleStyle(.switch)
                }
                conversationPreview
            }
            SettingsGroup(id: "sessions", title: Copy.chatSettingsSessions()) {
                SettingsTabRow(id: "ask-before-deleting-a-session", title: Copy.chatSettingsAskBeforeDeleting(), detail: Copy.chatSettingsAskBeforeDeletingDetail(), first: true) {
                    Toggle(Copy.chatSettingsAskBeforeDeleting(), isOn: $confirmDelete).labelsHidden().toggleStyle(.switch)
                }
            }
        }
    }
}
