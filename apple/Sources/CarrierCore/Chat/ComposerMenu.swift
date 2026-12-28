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
    /// What the agent may do without asking: one scale, the same for every agent (ADR 0122); empty while the provider lists none.
    public let access: [OptionScale]
    /// The rest the provider lists (a switch such as Fast Mode, or a menu of its own), in its order: the phone draws them as rows, the Mac does not draw them.
    public let others: [OptionRow]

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

/// The option about what the agent may do, with its values from the most careful to the freest; a value the app does not know goes last, in the provider's order.
/// `dontAsk` is only of a child that reads: it refuses what was not allowed beforehand.
private let carefulFirst: [String: [String]] = ["permissionMode": ["dontAsk", "plan", "default", "acceptEdits", "auto", "free"]]
/// The value that lets the agent do anything without asking.
private let freest = ["permissionMode": "free"]
private let safeAccess = ["permissionMode": "default"]

public func composerMenu(_ options: [ChatOption], bundle: Bundle? = nil, locale: Locale = .current) -> ComposerMenu {
    let rows = optionRows(options, bundle: bundle, locale: locale)
    let access = rows.compactMap { row -> OptionScale? in
        guard let order = carefulFirst[row.id] else { return nil }
        let rank = { (choice: OptionRow.Choice) in order.firstIndex(of: choice.id) ?? order.count }
        return OptionScale(id: row.id, title: Copy.chatComposerAccess(bundle: bundle, locale: locale), steps: row.choices.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element))
    }
    let effort = rows.first { $0.id == "effort" }.flatMap { $0.choices.isEmpty ? nil : OptionScale(id: $0.id, title: Copy.chatComposerReasoning(bundle: bundle, locale: locale), steps: $0.choices) }
    let known = Set(["model", "effort"]).union(carefulFirst.keys)
    return ComposerMenu(models: rows.first { $0.id == "model" }?.choices ?? [], reasoning: effort, access: access, others: rows.filter { known.contains($0.id) == false })
}

/// Whether a value of an access option lets the agent do anything without asking (drawn red where it is a choice among others).
public func isFreest(option: String, value: String) -> Bool { freest[option] == value }

extension OptionRow {
    private static let offWords = ["off", "false", "disabled", "no"]
    private static let onWords = ["on", "true", "enabled", "yes"]

    /// An option of two values that are on and off is a switch; the rest are menus. The host sends no such flag: it lists the two values.
    public var isSwitch: Bool {
        choices.count == 2 && choices.contains { Self.onWords.contains($0.id.lowercased()) } && choices.contains { Self.offWords.contains($0.id.lowercased()) }
    }

    public var isOn: Bool { choices.contains { $0.ticked && Self.onWords.contains($0.id.lowercased()) } }

    /// The value a switch goes to when it is flipped.
    public var flipped: Choice? { choices.first { Self.onWords.contains($0.id.lowercased()) == (isOn == false) } }
}

/// The word of a value inside its segment, where five or six share the panel's width; a value the app does not know keeps its label.
public func shortChoiceLabel(option: String, value: String, label: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    switch (option, value) {
    case ("effort", ""): Copy.chatEffortDefault(bundle: bundle, locale: locale)
    case ("effort", "medium"): Copy.chatShortMedium(bundle: bundle, locale: locale)
    case ("effort", "xhigh"): Copy.chatShortExtraHigh(bundle: bundle, locale: locale)
    case ("permissionMode", "plan"): Copy.chatShortPlan(bundle: bundle, locale: locale)
    case ("permissionMode", "default"): Copy.chatShortAsk(bundle: bundle, locale: locale)
    case ("permissionMode", "acceptEdits"): Copy.chatShortEdits(bundle: bundle, locale: locale)
    case ("permissionMode", "dontAsk"): Copy.chatShortDontAsk(bundle: bundle, locale: locale)
    case ("permissionMode", "auto"): Copy.chatShortAuto(bundle: bundle, locale: locale)
    case ("permissionMode", "free"): Copy.chatShortFree(bundle: bundle, locale: locale)
    default: label
    }
}
