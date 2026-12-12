import Foundation

// The one button of the message box (docs/research/macos-app-design/explorations/composer-model-menu-compact.html, option A): its pill and its panel
// are drawn from the options the provider lists. The models are a list, the reasoning and the access are scales, drawn as segments.

/// An option drawn as segments: its values in order, the current one ticked.
public struct OptionScale: Equatable, Identifiable {
    public let id: String
    public let title: String
    public let steps: [OptionRow.Choice]

    public init(id: String, title: String, steps: [OptionRow.Choice]) {
        self.id = id
        self.title = title
        self.steps = steps
    }

    public var index: Int { steps.firstIndex { $0.ticked } ?? 0 }
    public var current: OptionRow.Choice? { steps.first { $0.ticked } }
}

public struct ComposerMenu: Equatable {
    public let models: [OptionRow.Choice]
    /// Nil for a model with no reasoning levels, or while the provider lists none.
    public let reasoning: OptionScale?
    /// One scale per option about what the agent may do: Claude's permission mode, or Codex's approvals and sandbox.
    public let access: [OptionScale]

    /// The model in the pill; "Default (recommended)" is "Default" there.
    public var pillModel: String? { models.first(where: \.ticked)?.label.replacingOccurrences(of: " (recommended)", with: "") }
    public var pillReasoning: String? { reasoning?.current?.label }

    /// The access the pill points out: the first scale that is freer than the careful value its provider starts with, nil when none is.
    public var accessFlag: String? {
        access.first { scale in
            guard let safe = scale.steps.firstIndex(where: { $0.id == safeAccess[scale.id] }) else { return false }
            return scale.index > safe
        }?.current?.label
    }
}

/// The options about what the agent may do, with their values from the most careful to the freest, as far as the app knows them; a
/// value it does not know goes last, in the provider's order. The first value of each is also where the provider starts.
private let carefulFirst: [String: [String]] = [
    "permissionMode": ["plan", "default", "acceptEdits", "auto", "dontAsk"],
    "approvalPolicy": ["untrusted", "on-failure", "on-request", "never"],
    "sandbox": ["read-only", "workspace-write", "danger-full-access"],
]
private let safeAccess = ["permissionMode": "default", "approvalPolicy": "untrusted", "sandbox": "workspace-write"]

public func composerMenu(_ options: [ChatOption], bundle: Bundle? = nil, locale: Locale = .current) -> ComposerMenu {
    let rows = optionRows(options, bundle: bundle, locale: locale)
    let access = rows.compactMap { row -> OptionScale? in
        guard let order = carefulFirst[row.id] else { return nil }
        let rank = { (choice: OptionRow.Choice) in order.firstIndex(of: choice.id) ?? order.count }
        return OptionScale(id: row.id, title: row.id == "permissionMode" ? Copy.chatComposerAccess(bundle: bundle, locale: locale) : row.label, steps: row.choices.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element))
    }
    let effort = rows.first { $0.id == "effort" }.flatMap { $0.choices.isEmpty ? nil : OptionScale(id: $0.id, title: Copy.chatComposerReasoning(bundle: bundle, locale: locale), steps: $0.choices) }
    return ComposerMenu(models: rows.first { $0.id == "model" }?.choices ?? [], reasoning: effort, access: access)
}

/// The word of a value inside its segment, where five or six share the panel's width; a value the app does not know keeps its label.
public func shortChoiceLabel(option: String, value: String, label: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    switch (option, value) {
    case ("effort", ""): Copy.chatEffortDefault(bundle: bundle, locale: locale)
    case ("effort", "medium"): Copy.chatShortMedium(bundle: bundle, locale: locale)
    case ("effort", "xhigh"): Copy.chatShortExtraHigh(bundle: bundle, locale: locale)
    case ("permissionMode", "plan"): Copy.chatShortPlan(bundle: bundle, locale: locale)
    case ("permissionMode", "default"), ("approvalPolicy", "untrusted"): Copy.chatShortAsk(bundle: bundle, locale: locale)
    case ("permissionMode", "acceptEdits"): Copy.chatShortEdits(bundle: bundle, locale: locale)
    case ("permissionMode", "dontAsk"): Copy.chatShortDontAsk(bundle: bundle, locale: locale)
    case ("approvalPolicy", "on-failure"): Copy.chatShortOnFailure(bundle: bundle, locale: locale)
    case ("approvalPolicy", "on-request"): Copy.chatShortAgentDecides(bundle: bundle, locale: locale)
    case ("approvalPolicy", "never"): Copy.chatShortNever(bundle: bundle, locale: locale)
    case ("sandbox", "read-only"): Copy.chatShortReadOnly(bundle: bundle, locale: locale)
    case ("sandbox", "workspace-write"): Copy.chatShortWrite(bundle: bundle, locale: locale)
    default: label
    }
}
