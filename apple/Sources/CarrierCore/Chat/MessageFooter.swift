import Foundation

// What the line under an answer says and shows (`MessageFooter` of CarrierUI draws it): the words of a turn, made once, and the rule that decides which
// parts of the line are there. Both are plain values so that they can be tested without a view.

/// When the buttons and the details under an answer are in view: only while the pointer is over the answer, also on the last answer (the one the person
/// is looking at; what was always the case), or always.
public enum FooterShows: String, CaseIterable {
    case hover, last, always

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .hover: Copy.choiceFooterShowsHover(bundle: bundle, locale: locale)
        case .last: Copy.choiceFooterShowsLast(bundle: bundle, locale: locale)
        case .always: Copy.choiceFooterShowsAlways(bundle: bundle, locale: locale)
        }
    }
}

/// Which numbers the line says of a turn: the context at its end and what the model wrote, only what the model read, or none.
public enum FooterNumbers: String, CaseIterable {
    case context, read, none

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .context: Copy.choiceFooterNumbersContext(bundle: bundle, locale: locale)
        case .read: Copy.choiceFooterNumbersRead(bundle: bundle, locale: locale)
        case .none: Copy.choiceFooterNumbersNone(bundle: bundle, locale: locale)
        }
    }
}

/// The parts of the line that are drawn now. The model is a detail like the others in this set, but the one the person cannot turn off.
public struct MessageFooterParts: OptionSet, Equatable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// Copy, Reply and Fork.
    public static let buttons = MessageFooterParts(rawValue: 1)
    /// When the message was written.
    public static let time = MessageFooterParts(rawValue: 2)
    /// The model, how long the turn took and its numbers.
    public static let details = MessageFooterParts(rawValue: 4)
    /// The line of a turn that left no answer to hang its numbers from: its details, and nothing else, always.
    public static let line: MessageFooterParts = [.details]
}

/// What is drawn under a message. `pointerOver` is the pointer over the message or over one of the footer's own controls (an AppKit button can end the
/// message's hover, so the controls say it themselves); `pinned` is the answer the person is looking at; `copied` holds the line in view while the tick shows.
/// The line is the unit that is in view or is not: when it is, it has all its parts, and `showsTime` (the setting) takes the time out of them. The time never
/// shows by itself.
public func messageFooterParts(shows: FooterShows, showsTime: Bool, pointerOver: Bool, pinned: Bool, copied: Bool) -> MessageFooterParts {
    guard pointerOver || copied || shows == .always || (shows == .last && pinned) else { return [] }
    return showsTime ? [.buttons, .time, .details] : [.buttons, .details]
}

/// The words under an answer for one turn, in the language of the app. The model is its short name; `numbers(_:)` picks between what the setting offers.
public struct MessageFooterFacts: Hashable, Sendable {
    /// `sonnet 5.5`: the model's name as the line writes it; nil when the turn did not say.
    public var model: String?
    /// The model as the host named it, for the tip.
    public var fullModel: String?
    /// `26s`.
    public var duration: String?
    /// `234.7K context · 2.1K out`: the context at the turn's end (or what the calls read, when the host did not say it) and what the model wrote.
    public var contextAndOut: String?
    /// `540.1K in`: what the turn's model calls read added up.
    public var read: String?
    /// The numbers one by one, for the tip.
    public var breakdown: String

    public init(_ summary: TurnSummary, bundle: Bundle? = nil, locale: Locale = .current) {
        model = summary.shortModel
        fullModel = summary.model
        duration = summary.duration
        contextAndOut = [summary.contextText(bundle: bundle, locale: locale), summary.outText(bundle: bundle, locale: locale)].compactMap { $0 }.joined(separator: " \u{00B7} ").nilIfEmpty
        read = summary.read.map { Copy.chatContextIn(count: tokenCount(Int($0.rounded()), bundle: bundle, locale: locale), bundle: bundle, locale: locale) }
        breakdown = summary.breakdown(bundle: bundle, locale: locale)
    }

    /// The numbers the setting asks for; nil when the turn has none of them or the setting says none.
    public func numbers(_ choice: FooterNumbers) -> String? {
        switch choice {
        case .context: contextAndOut
        case .read: read
        case .none: nil
        }
    }

    /// `26s · 234.7K context · 2.1K out`: what follows the model, with the duration when the setting keeps it. nil when nothing is left to say.
    public func line(numbers choice: FooterNumbers, duration shown: Bool) -> String? {
        [shown ? duration : nil, numbers(choice)].compactMap { $0 }.joined(separator: " \u{00B7} ").nilIfEmpty
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
