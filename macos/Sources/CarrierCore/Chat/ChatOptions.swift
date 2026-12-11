import Foundation

// The options of a session (docs/specs/sessions-in-the-app.md, "The conversation: the options"): the provider lists them in the
// `events` reply, each with its values and the current one; the app draws whatever comes and keeps no list of its own.

/// One option the provider offers, as the host's `events` reply lists it.
public struct ChatOption: Codable, Equatable {
    public struct Value: Codable, Equatable {
        public let id: String
        public let label: String
        /// What the value is, in a line, when the provider says (a model's description).
        public let detail: String?
        /// The exact thing the value stands for, when it is not what the id says (the model an alias resolves to).
        public let version: String?
        /// The reasoning levels a model takes, and the one it starts on when the provider names it; nil on a value that is not a model or from a host that does not say.
        public let efforts: [String]?
        public let defaultEffort: String?

        public init(id: String, label: String, detail: String? = nil, version: String? = nil, efforts: [String]? = nil, defaultEffort: String? = nil) {
            self.id = id
            self.label = label
            self.detail = detail
            self.version = version
            self.efforts = efforts
            self.defaultEffort = defaultEffort
        }
    }

    public let id: String
    public let label: String
    public let values: [Value]
    public let current: String

    public init(id: String, label: String, values: [Value], current: String) {
        self.id = id
        self.label = label
        self.values = values
        self.current = current
    }

    /// The label of the current value; the value's own id when the provider does not list it.
    public var currentLabel: String { values.first { $0.id == current }?.label ?? current }
}

/// The text of the pill: the current values in the order the provider lists them ("Sonnet · High · Ask first"); nil when it lists none.
public func optionsPill(_ options: [ChatOption]) -> String? {
    options.isEmpty ? nil : options.map(\.currentLabel).joined(separator: " · ")
}

/// A row of the panel: the option's label and the menu of its values, the current one ticked.
public struct OptionRow: Equatable, Identifiable {
    public struct Choice: Equatable, Identifiable {
        public let id: String
        public let label: String
        public let ticked: Bool
        /// A line on what it is: the provider's when it gave one, else ours for the values every provider has.
        public let detail: String?
        public let version: String?
        public let icon: String?

        public init(id: String, label: String, ticked: Bool = false, detail: String? = nil, version: String? = nil, icon: String? = nil) {
            self.id = id
            self.label = label
            self.ticked = ticked
            self.detail = detail
            self.version = version
            self.icon = icon
        }
    }

    public let id: String
    public let label: String
    public let choices: [Choice]
}

/// One row per option, in the provider's order.
public func optionRows(_ options: [ChatOption], bundle: Bundle? = nil, locale: Locale = .current) -> [OptionRow] {
    options.map { option in
        OptionRow(id: option.id, label: option.label, choices: option.values.map { value in
            .init(
                id: value.id, label: choiceLabel(option: option.id, value: value.id, label: value.label, bundle: bundle, locale: locale), ticked: value.id == option.current,
                detail: value.detail ?? choiceDetail(option: option.id, value: value.id, bundle: bundle, locale: locale), version: value.version,
                icon: choiceIcon(option: option.id, value: value.id)
            )
        })
    }
}

/// The words of a value: a label the provider gave in lower case ("low", "xhigh") starts with a capital, and "xhigh" says what it is.
public func choiceLabel(option: String, value: String, label: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    if option == "effort", value == "xhigh" { return Copy.chatEffortExtraHigh(bundle: bundle, locale: locale) }
    guard let first = label.first, first.isLowercase else { return label }
    return first.uppercased() + label.dropFirst()
}

/// A line on a value every provider of that option shares (Claude's permission modes, the reasoning efforts); nil for the rest.
public func choiceDetail(option: String, value: String, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    switch (option, value) {
    case ("permissionMode", "default"): Copy.chatPermissionDefault(bundle: bundle, locale: locale)
    case ("permissionMode", "acceptEdits"): Copy.chatPermissionAcceptEdits(bundle: bundle, locale: locale)
    case ("permissionMode", "plan"): Copy.chatPermissionPlan(bundle: bundle, locale: locale)
    case ("permissionMode", "auto"): Copy.chatPermissionAuto(bundle: bundle, locale: locale)
    case ("permissionMode", "dontAsk"): Copy.chatPermissionDontAsk(bundle: bundle, locale: locale)
    case ("sandbox", "read-only"): Copy.chatSandboxReadOnly(bundle: bundle, locale: locale)
    case ("sandbox", "workspace-write"): Copy.chatSandboxWorkspaceWrite(bundle: bundle, locale: locale)
    case ("effort", "low"): Copy.chatEffortDetailLow(bundle: bundle, locale: locale)
    case ("effort", "medium"): Copy.chatEffortDetailMedium(bundle: bundle, locale: locale)
    case ("effort", "high"): Copy.chatEffortDetailHigh(bundle: bundle, locale: locale)
    case ("effort", "xhigh"): Copy.chatEffortDetailExtraHigh(bundle: bundle, locale: locale)
    case ("effort", "max"): Copy.chatEffortDetailMax(bundle: bundle, locale: locale)
    default: nil
    }
}

/// The SF Symbol of a value, so a list can be told at a glance; nil for a value with none.
public func choiceIcon(option: String, value: String) -> String? {
    switch (option, value) {
    case ("permissionMode", "default"): "hand.raised"
    case ("permissionMode", "acceptEdits"): "pencil.line"
    case ("permissionMode", "plan"): "list.clipboard"
    case ("permissionMode", "auto"): "bolt.fill"
    case ("permissionMode", "dontAsk"): "exclamationmark.shield"
    case ("effort", "low"): "gauge.with.dots.needle.0percent"
    case ("effort", "medium"): "gauge.with.dots.needle.33percent"
    case ("effort", "high"): "gauge.with.dots.needle.67percent"
    case ("effort", "xhigh"): "gauge.with.dots.needle.100percent"
    case ("effort", "max"): "flame.fill"
    case ("model", "default"): "star.fill"
    case ("model", _): "cpu"
    default: nil
    }
}

private final class Drafts: @unchecked Sendable {
    private let lock = NSLock()
    private var texts: [String: String] = [:]
    private var unsent: [String: Unsent] = [:]
    func get(_ id: String) -> String { lock.withLock { texts[id] ?? "" } }
    func set(_ id: String, _ text: String) { lock.withLock { texts[id] = text.isEmpty ? nil : text } }
    func getUnsent(_ id: String) -> Unsent { lock.withLock { unsent[id] ?? Unsent() } }
    func setUnsent(_ id: String, _ kept: Unsent) { lock.withLock { unsent[id] = kept == Unsent() ? nil : kept } }
}

/// What a session's box holds that is not the typed text, kept with it (in memory, like the text) so leaving the session does not lose it.
public struct Unsent: Equatable, Sendable {
    public var pastes: [String] = []
    public var files: [AttachedFile] = []
    /// The message held while the agent answers, which goes when the turn ends.
    public var queued: String?
    /// What was picked from the `#` and `@` lists, which the draft or the queued message names.
    public var references: [MessageReference] = []

    public init(pastes: [String] = [], files: [AttachedFile] = [], queued: String? = nil, references: [MessageReference] = []) {
        self.pastes = pastes
        self.files = files
        self.queued = queued
        self.references = references
    }
}
private let drafts = Drafts()

/// Where a session's options are kept between runs of the app: a closed session lists nothing (its agent does not run), so the box
/// shows what the session offered the last time the app saw it running.
public struct OptionsMemory: Sendable {
    public var load: @Sendable (String) -> [ChatOption]
    public var save: @Sendable (String, [ChatOption]) -> Void
    public var loadCommands: @Sendable (String) -> [ChatCommand]
    public var saveCommands: @Sendable (String, [ChatCommand]) -> Void
    public var loadAgent: @Sendable (String) -> String
    public var saveAgent: @Sendable (String, String) -> Void
    /// What was typed in the session's box and not sent, so leaving the session (or the app) does not lose it.
    public var loadDraft: @Sendable (String) -> String
    public var saveDraft: @Sendable (String, String) -> Void
    /// What the box holds besides the text (long pastes, attached files, the message held for the end of the turn), for the same reason.
    public var loadUnsent: @Sendable (String) -> Unsent
    public var saveUnsent: @Sendable (String, Unsent) -> Void
    /// Drops everything kept for a session that was deleted (not archived: an archived one can come back with its options).
    public var forget: @Sendable (String) -> Void

    public init(
        load: @escaping @Sendable (String) -> [ChatOption], save: @escaping @Sendable (String, [ChatOption]) -> Void,
        loadCommands: @escaping @Sendable (String) -> [ChatCommand] = { _ in [] }, saveCommands: @escaping @Sendable (String, [ChatCommand]) -> Void = { _, _ in },
        loadAgent: @escaping @Sendable (String) -> String = { _ in "" }, saveAgent: @escaping @Sendable (String, String) -> Void = { _, _ in },
        loadDraft: @escaping @Sendable (String) -> String = { _ in "" }, saveDraft: @escaping @Sendable (String, String) -> Void = { _, _ in },
        loadUnsent: @escaping @Sendable (String) -> Unsent = { _ in Unsent() }, saveUnsent: @escaping @Sendable (String, Unsent) -> Void = { _, _ in },
        forget: @escaping @Sendable (String) -> Void = { _ in }
    ) {
        self.load = load
        self.save = save
        self.loadCommands = loadCommands
        self.saveCommands = saveCommands
        self.loadAgent = loadAgent
        self.saveAgent = saveAgent
        self.loadDraft = loadDraft
        self.saveDraft = saveDraft
        self.loadUnsent = loadUnsent
        self.saveUnsent = saveUnsent
        self.forget = forget
    }

    /// Remembers nothing: for the tests.
    public static let none = OptionsMemory(load: { _ in [] }, save: { _, _ in })

    /// The app's own: user defaults, one entry per session and kind (`SessionKey`). The drafts are kept in memory only: they change at every key,
    /// and a write to the defaults tells every observer of them (the terminals' appearance among them) at every key.
    public static let userDefaults = stored(in: .standard)

    public static func stored(in suite: UserDefaults) -> OptionsMemory {
        // `UserDefaults` is documented thread-safe but the SDK does not say it is `Sendable`.
        nonisolated(unsafe) let defaults = suite
        @Sendable func list<T: Decodable>(_ kind: SessionKey, _ id: String, as: T.Type) -> [T] {
            defaults.data(forKey: kind.key(id)).flatMap { try? JSONDecoder().decode([T].self, from: $0) } ?? []
        }
        return OptionsMemory(
            load: { list(.options, $0, as: ChatOption.self) },
            save: { id, options in defaults.set(try? JSONEncoder().encode(options), forKey: SessionKey.options.key(id)) },
            loadCommands: { list(.commands, $0, as: ChatCommand.self) },
            saveCommands: { id, commands in defaults.set(try? JSONEncoder().encode(commands), forKey: SessionKey.commands.key(id)) },
            loadAgent: { defaults.string(forKey: SessionKey.agent.key($0)) ?? "" },
            saveAgent: { id, agent in defaults.set(agent, forKey: SessionKey.agent.key(id)) },
            loadDraft: { id in drafts.get(id) },
            saveDraft: { id, text in drafts.set(id, text) },
            loadUnsent: { id in drafts.getUnsent(id) },
            saveUnsent: { id, unsent in drafts.setUnsent(id, unsent) },
            forget: { id in
                for kind in SessionKey.allCases { defaults.removeObject(forKey: kind.key(id)) }
                drafts.set(id, "")
                drafts.setUnsent(id, Unsent())
            }
        )
    }
}

/// What the app keeps in the user defaults for each session: a new kind goes here, and `forget` removes it with the session.
public enum SessionKey: String, CaseIterable, Sendable {
    case options, commands, agent

    public func key(_ sessionId: String) -> String { "chat.\(rawValue).\(sessionId)" }
}
