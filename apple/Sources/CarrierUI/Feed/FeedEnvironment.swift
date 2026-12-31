import CarrierCore
import SwiftUI

/// What a row asks of the conversation (Continue, Try again, Fork), handed down the environment. It is the same value at every pass: it holds the
/// model and two are equal when they hold the same one, where a closure made at each pass would differ every time and invalidate every row that
/// reads it. Where a row is only shown (the Settings preview, the showcase) there is no model and the actions do nothing. What a tap on a session does
/// (`opens`, `opensNew`) is the screen's: the Mac opens a tab, the iPhone pushes the chat.
public struct FeedActions: Equatable {
    public let model: ConversationModel?
    /// Opens another session of the list; the second is the app's id of its host when that is not this chat's.
    public var opens: (String, String?) -> Void = { _, _ in }
    /// Opens a new session of this one's project with the words quoted in it (Reply's ⋯).
    public var opensNew: (String) -> Void = { _ in }
    /// Opens a step's whole output or diff in a view of its own (the iPhone's "See all"): the id of the row that holds the run, and the step.
    public var seesAll: (String, ToolCall) -> Void = { _, _ in }
    /// The rows are a sample drawn in Settings: with no conversation behind them they still offer what a conversation does (Reply), and do nothing when it is used.
    public var isSample = false
    /// Whether the view around the feed has a message box: a call's may have none.
    public var hasBox = true

    public init(model: ConversationModel?, isSample: Bool = false, hasBox: Bool = true, opens: @escaping (String, String?) -> Void = { _, _ in }, opensNew: @escaping (String) -> Void = { _ in }, seesAll: @escaping (String, ToolCall) -> Void = { _, _ in }) {
        self.model = model
        self.isSample = isSample
        self.hasBox = hasBox
        self.opens = opens
        self.opensNew = opensNew
        self.seesAll = seesAll
    }

    @MainActor public var sessionId: String? { model?.sessionId }
    public func open(_ id: String, on host: String? = nil) { opens(id, host) }
    public func continueTurn() { if let model { Task { await model.continueTurn() } } }
    public func retry() { if let model { Task { await model.retry() } } }
    /// Whether there is a message box for a quote to go to: a provider run, an archived session and most calls have none.
    @MainActor public var canReply: Bool { model.map { hasBox && $0.takesMessages && $0.archived == false } ?? isSample }
    /// Whether Fork can be pressed now, where it is offered.
    @MainActor public var canFork: Bool { model?.canFork ?? isSample }
    /// The words become the quote the next message replies to, and with an agent they are handed to it.
    @MainActor public func reply(_ words: String, asking agent: ChatAgent? = nil) { model?.reply(to: words, asking: agent) }
    /// A click on the quote of a reply: goes to the words it quotes and lights them up.
    @MainActor public func jump(to quote: String, from rowId: String) { model?.jumpToQuote(quote, from: rowId) }
    @MainActor public func agentsToAsk() -> [ChatAgent] { model?.agentsToAsk ?? [] }
    @MainActor public func newSession(quoting words: String) { opensNew(cutQuote(words)) }
    public func fork(at eventId: Int) { if let model { Task { await model.fork(at: eventId) } } }

    public static func == (a: Self, b: Self) -> Bool { a.model === b.model && a.isSample == b.isSample && a.hasBox == b.hasBox }
}

extension EnvironmentValues {
    /// The id of the row being drawn, so a text inside it knows which row's state to read.
    @Entry public var feedRowId: String? = nil
    /// What the rows ask of the conversation.
    @Entry public var feedActions = FeedActions(model: nil)
    /// The host the open session lives on: a file outside the session's folder is a link only on This Mac, where Finder can show it.
    @Entry public var workingHost = ServerChoice.thisMacID
}

#if os(iOS) // iOS only: the phone opens a card's work in a sheet, where the Mac unfolds it in place
extension EnvironmentValues {
    /// Opens a card's work apart from the feed, by the id of its row. With it the cards of work and of delegation never unfold; nil (a subagent's view, the showcase) leaves them unfolding.
    @Entry public var opensCard: ((String) -> Void)? = nil
    /// Set where steps are listed apart from the feed: a call opens its whole output instead of unfolding, a subagent its own steps.
    @Entry public var opensStep: ((ToolCall) -> Void)? = nil
    @Entry public var opensSubagent: ((Subagent) -> Void)? = nil
}
#endif
