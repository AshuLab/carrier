import Foundation
import os
import Observation

/// How full a session's context is: what its last turn ended with and the size of the model's window, when the host said both.
public struct ContextUse: Equatable {
    public var tokens: Double
    public var window: Double?

    public init(tokens: Double, window: Double? = nil) { (self.tokens, self.window) = (tokens, window) }

    /// The share of the window in use, `0...1`; nil without a window.
    public var share: Double? { window.flatMap { $0 > 0 ? min(tokens / $0, 1) : nil } }

    /// `137.1K of 1M · 862.9K free`; nil without a window.
    public func roomText(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        window.map { text(bundle: bundle, locale: locale) + " · " + Copy.usageContextFree(count: tokenCount(Int(max(0, $0 - tokens).rounded()), bundle: bundle, locale: locale), bundle: bundle, locale: locale) }
    }

    /// `45.7K of 1M`; just the count when the window is not known.
    public func text(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let count = { (value: Double) in tokenCount(Int(value.rounded()), bundle: bundle, locale: locale) }
        return window.map { Copy.chatContextOf(used: count(tokens), window: count($0), bundle: bundle, locale: locale) } ?? count(tokens)
    }
}

/// The context of the last turn that told it (a turn that was cut short, or a host that does not say it, leaves the one before).
public func contextUse(_ rows: [FeedRow]) -> ContextUse? {
    for (index, row) in rows.enumerated().reversed() {
        // a `/clear` emptied it: what the turns before it read is not the context any more
        if case .cleared = row { return nil }
        // a summary left what it says (the window is the model's, as the turns before it told it); a failed one left it as it was
        if case .compacted(_, let cut) = row, cut.error == nil {
            guard let left = cut.after else { return nil }
            let window = rows[..<index].reversed().lazy.compactMap { row -> Double? in if case .turnEnd(_, let summary) = row { summary.contextWindow } else { nil } }.first
            return ContextUse(tokens: left, window: window)
        }
        if case .turnEnd(_, let summary) = row, let tokens = summary.contextTokens { return ContextUse(tokens: tokens, window: summary.contextWindow) }
    }
    return nil
}

/// "claude-sonnet-5-5 · 12s · 1.8k in · 436 out": each part only when the host or the provider gave it.
/// What closes a turn: the model, how long it took and the tokens the provider reported. `text` is all of it as one line.
public struct TurnSummary: Hashable {
    public var model: String?
    public var duration: String?
    /// What the model read: the new input and what came from the cache (most of it once a session has a history).
    public var input: Double?
    public var cacheRead: Double?
    public var cacheWrite: Double?
    public var output: Double?
    /// What the turn's last model call read: the context at the turn's end. The three counts above add every call of the turn up, and each call
    /// reads the whole context again, so they are many times it; nil from a host that does not say it.
    public var contextTokens: Double?
    /// The size of the model's window, which says how full `contextTokens` is; nil from a host that does not say it.
    public var contextWindow: Double?
    /// What the line under the answer says of the turn, in words, made once where the feed is made (off the main thread) and not each time a row is drawn;
    /// nil for a summary made by hand.
    public var footer: MessageFooterFacts?

    public init(model: String? = nil, duration: String? = nil, input: Double? = nil, cacheRead: Double? = nil, cacheWrite: Double? = nil, output: Double? = nil, contextTokens: Double? = nil, contextWindow: Double? = nil) {
        (self.model, self.duration, self.input, self.cacheRead, self.cacheWrite, self.output) = (model, duration, input, cacheRead, cacheWrite, output)
        (self.contextTokens, self.contextWindow) = (contextTokens, contextWindow)
    }

    init?(_ end: ChatEvent, turnStart: Int?) {
        // a count of zero is no report: a turn that stopped before the model answered says "0 in · 0 out", which is not a fact worth a word
        func count(_ keys: String...) -> Double? { keys.lazy.compactMap { end.usage?[$0] }.first.flatMap { $0 > 0 ? $0 : nil } }
        self.init(
            model: end.model, duration: turnStart.map { formatDuration(end.at - $0) },
            input: count("input_tokens", "inputTokens"), cacheRead: count("cache_read_input_tokens", "cacheReadInputTokens"),
            cacheWrite: count("cache_creation_input_tokens", "cacheCreationInputTokens"), output: count("output_tokens", "outputTokens"),
            contextTokens: count("context_tokens", "contextTokens"), contextWindow: count("context_window", "contextWindow")
        )
        // nothing to say: no model or duration worth a word, and no count
        if [shortModel, duration].compactMap({ $0 }).allSatisfy(\.isEmpty), contextTokens == nil, read == nil, output == nil { return nil }
        // a turn that failed before any token was used (a limit, a refusal) leaves the error row to say it: the model's name alone under it says nothing
        if end.outcome == "error", contextTokens == nil, read == nil, output == nil { return nil }
    }

    /// Everything the turn's model calls read added up, nil when the provider reported none of it.
    public var read: Double? {
        let reads = [input, cacheRead, cacheWrite].compactMap { $0 }
        return reads.isEmpty ? nil : reads.reduce(0, +)
    }

    /// `181.2K context`: the context at the turn's end. A host that does not say it (an older one, or a turn it stored before) leaves only what the
    /// calls read added up, which is not the context and is not called that: `540.1K in`.
    public func contextText(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        if let contextTokens { return Copy.chatContextTokens(count: Self.count(contextTokens, bundle: bundle, locale: locale), bundle: bundle, locale: locale) }
        return read.map { Copy.chatContextIn(count: Self.count($0, bundle: bundle, locale: locale), bundle: bundle, locale: locale) }
    }

    /// `436 out`: what the model wrote.
    public func outText(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        output.map { Copy.chatTokensOut(count: Self.count($0, bundle: bundle, locale: locale), bundle: bundle, locale: locale) }
    }

    /// The tooltip of the numbers: the context at the end of the turn, then what all its model calls read and wrote added up (each call reads the whole
    /// context again, most of it from the cache, so these are many times the context).
    public func breakdown(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let total = [
            input.map { Copy.chatBreakdownInput(count: Int($0), bundle: bundle, locale: locale) },
            cacheRead.map { Copy.chatBreakdownCacheRead(count: Int($0), bundle: bundle, locale: locale) },
            cacheWrite.map { Copy.chatBreakdownCacheWrite(count: Int($0), bundle: bundle, locale: locale) },
            output.map { Copy.chatBreakdownOutput(count: Int($0), bundle: bundle, locale: locale) },
        ].compactMap { $0 }
        let context = contextTokens.map { [Copy.chatBreakdownContext(count: Int($0), bundle: bundle, locale: locale)] } ?? []
        let calls = Copy.chatBreakdownCalls(bundle: bundle, locale: locale)
        let header = total.isEmpty ? [] : [context.isEmpty ? calls : "\n" + calls]
        return (context + header + total).joined(separator: "\n")
    }

    /// `12`, `2.5K`: a count as the line writes it, as everything else in the app does (`tokenCount`).
    static func count(_ count: Double, bundle: Bundle?, locale: Locale) -> String { tokenCount(Int(count.rounded()), bundle: bundle, locale: locale) }

    public func text(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        // what the iPhone's feed still reads (the Mac draws `footer`): the phone's feed asks for it each time a row is drawn, and finding the words in the bundle is not free
        let key = TextKey(summary: self, locale: locale.identifier)
        if bundle == nil, let known = Self.texts.withLock({ $0[key] }) { return known }
        let made = [shortModel, duration, contextText(bundle: bundle, locale: locale), outText(bundle: bundle, locale: locale)].compactMap { $0 }.joined(separator: " · ")
        if bundle == nil {
            Self.texts.withLock {
                if $0.count > 500 { $0.removeAll() }
                $0[key] = made
            }
        }
        return made
    }

    private struct TextKey: Hashable {
        let summary: TurnSummary
        let locale: String
    }

    private static let texts = OSAllocatedUnfairLock(initialState: [TextKey: String]())

    /// The model as a person says it: `claude-haiku-5-5` is `haiku 5.5`, and a dated one (`claude-opus-4-1-20250805`) loses its date. A name
    /// that is not Claude's, or not in that shape, stays as it came.
    public var shortModel: String? {
        guard let model else { return nil }
        if let local = unlistedLocalModel(model) { return local.label }
        guard model.hasPrefix("claude-") else { return model }
        var parts = model.dropFirst("claude-".count).split(separator: "-").map(String.init)
        if let last = parts.last, last.count == 8, last.allSatisfy(\.isNumber) { parts.removeLast() }
        guard let family = parts.first, parts.dropFirst().allSatisfy({ $0.allSatisfy(\.isNumber) }), parts.count > 1 else { return model }
        return "\(family) \(parts.dropFirst().joined(separator: "."))"
    }
}

/// The closing line of a turn that ends right after an agent message, taken out of the feed and handed to that message by its id: the
/// message draws it as part of its own line. A closing line after anything else stays a row.
public func foldingClosingLines(_ rows: [FeedRow]) -> (rows: [FeedRow], lines: [String: TurnSummary]) {
    var kept: [FeedRow] = []
    var lines: [String: TurnSummary] = [:]
    for row in rows {
        if case .turnEnd(_, let summary) = row, case .agent(let id, _, _)? = kept.last {
            lines[id] = summary
        } else {
            kept.append(row)
        }
    }
    return (kept, lines)
}
