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
        /// A model of a server on the host's machine (LM Studio, Ollama), which `detail` names.
        public let local: Bool?

        public init(id: String, label: String, detail: String? = nil, version: String? = nil, efforts: [String]? = nil, defaultEffort: String? = nil, local: Bool? = nil) {
            self.id = id
            self.label = label
            self.detail = detail
            self.version = version
            self.efforts = efforts
            self.defaultEffort = defaultEffort
            self.local = local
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
        /// A model of a server on the host's machine.
        public let local: Bool

        public init(id: String, label: String, ticked: Bool = false, detail: String? = nil, version: String? = nil, icon: String? = nil, local: Bool = false) {
            self.id = id
            self.label = label
            self.ticked = ticked
            self.detail = detail
            self.version = version
            self.icon = icon
            self.local = local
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
                icon: choiceIcon(option: option.id, value: value.id), local: value.local == true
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

/// A line on a value every provider of that option shares (the access, the reasoning efforts); nil for the rest.
public func choiceDetail(option: String, value: String, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    switch (option, value) {
    case ("permissionMode", "default"): Copy.chatPermissionDefault(bundle: bundle, locale: locale)
    case ("permissionMode", "acceptEdits"): Copy.chatPermissionAcceptEdits(bundle: bundle, locale: locale)
    case ("permissionMode", "plan"): Copy.chatPermissionPlan(bundle: bundle, locale: locale)
    case ("permissionMode", "auto"): Copy.chatPermissionAuto(bundle: bundle, locale: locale)
    case ("permissionMode", "dontAsk"): Copy.chatPermissionDontAsk(bundle: bundle, locale: locale)
    case ("permissionMode", "free"): Copy.chatPermissionFree(bundle: bundle, locale: locale)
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
    case ("permissionMode", "free"): "lock.open"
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
    private var texts: [SessionKey: String] = [:]
    private var unsent: [SessionKey: Unsent] = [:]
    func get(_ key: SessionKey) -> String { lock.withLock { texts[key] ?? "" } }
    func set(_ key: SessionKey, _ text: String) { lock.withLock { texts[key] = text.isEmpty ? nil : text } }
    func getUnsent(_ key: SessionKey) -> Unsent { lock.withLock { unsent[key] ?? Unsent() } }
    func setUnsent(_ key: SessionKey, _ kept: Unsent) { lock.withLock { unsent[key] = kept == Unsent() ? nil : kept } }
}

/// What a session's box holds that is not the typed text, kept with it (in memory, like the text) so leaving the session does not lose it.
public struct Unsent: Equatable, Sendable {
    public var files: [AttachedFile] = []
    /// The message held while the agent answers, which goes when the turn ends.
    public var queued: String?
    /// What was picked from the `@` list, which the draft or the queued message names.
    public var references: [MessageReference] = []
    public var answerDrafts: [String: ApprovalAnswer] = [:]

    public init(files: [AttachedFile] = [], queued: String? = nil, references: [MessageReference] = [], answerDrafts: [String: ApprovalAnswer] = [:]) {
        self.files = files
        self.queued = queued
        self.references = references
        self.answerDrafts = answerDrafts
    }
}
private let drafts = Drafts()

/// Where a session's options are kept between runs of the app: a closed session lists nothing (its agent does not run), so the box
/// shows what the session offered the last time the app saw it running.
public struct OptionsMemory: Sendable {
    public var load: @Sendable (SessionKey) -> [ChatOption]
    public var save: @Sendable (SessionKey, [ChatOption]) -> Void
    public var loadCommands: @Sendable (SessionKey) -> [ChatCommand]
    public var saveCommands: @Sendable (SessionKey, [ChatCommand]) -> Void
    public var loadAgent: @Sendable (SessionKey) -> String
    public var saveAgent: @Sendable (SessionKey, String) -> Void
    /// What was typed in the session's box and not sent, so leaving the session (or the app) does not lose it.
    public var loadDraft: @Sendable (SessionKey) -> String
    public var saveDraft: @Sendable (SessionKey, String) -> Void
    /// What the box holds besides the text (attached files, the message held for the end of the turn), for the same reason.
    public var loadUnsent: @Sendable (SessionKey) -> Unsent
    public var saveUnsent: @Sendable (SessionKey, Unsent) -> Void
    /// What the file explorer of the session keeps: open or not, the file, the line, the tab, the width and the expanded folders.
    public var loadExplorer: @Sendable (SessionKey) -> ExplorerMemory
    public var saveExplorer: @Sendable (SessionKey, ExplorerMemory) -> Void
    /// Drops everything kept for a session that was deleted (not archived: an archived one can come back with its options).
    public var forget: @Sendable (SessionKey) -> Void

    public init(
        load: @escaping @Sendable (SessionKey) -> [ChatOption], save: @escaping @Sendable (SessionKey, [ChatOption]) -> Void,
        loadCommands: @escaping @Sendable (SessionKey) -> [ChatCommand] = { _ in [] }, saveCommands: @escaping @Sendable (SessionKey, [ChatCommand]) -> Void = { _, _ in },
        loadAgent: @escaping @Sendable (SessionKey) -> String = { _ in "" }, saveAgent: @escaping @Sendable (SessionKey, String) -> Void = { _, _ in },
        loadDraft: @escaping @Sendable (SessionKey) -> String = { _ in "" }, saveDraft: @escaping @Sendable (SessionKey, String) -> Void = { _, _ in },
        loadUnsent: @escaping @Sendable (SessionKey) -> Unsent = { _ in Unsent() }, saveUnsent: @escaping @Sendable (SessionKey, Unsent) -> Void = { _, _ in },
        loadExplorer: @escaping @Sendable (SessionKey) -> ExplorerMemory = { _ in ExplorerMemory() }, saveExplorer: @escaping @Sendable (SessionKey, ExplorerMemory) -> Void = { _, _ in },
        forget: @escaping @Sendable (SessionKey) -> Void = { _ in }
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
        self.loadExplorer = loadExplorer
        self.saveExplorer = saveExplorer
        self.forget = forget
    }

    /// Remembers nothing: for the tests.
    public static let none = OptionsMemory(load: { _ in [] }, save: { _, _ in })

    /// The app's own: user defaults, one entry per session and kind (`SessionMemoryKind`). The drafts are kept in memory only: they change at every key,
    /// and a write to the defaults tells every observer of them (the terminals' appearance among them) at every key.
    public static let userDefaults = stored(in: .standard)

    public static func stored(in suite: UserDefaults) -> OptionsMemory {
        // `UserDefaults` is documented thread-safe but the SDK does not say it is `Sendable`.
        nonisolated(unsafe) let defaults = suite
        // what This Mac's sessions kept under their bare id, before sessions had a host, moves to the key of the session the first time it is read
        @Sendable func upgraded(_ kind: SessionMemoryKind, _ session: SessionKey) {
            guard let legacy = kind.legacyKey(session), let value = defaults.object(forKey: legacy) else { return }
            if defaults.object(forKey: kind.key(session)) == nil { defaults.set(value, forKey: kind.key(session)) }
            defaults.removeObject(forKey: legacy)
        }
        @Sendable func list<T: Decodable>(_ kind: SessionMemoryKind, _ session: SessionKey, as: T.Type) -> [T] {
            upgraded(kind, session)
            return defaults.data(forKey: kind.key(session)).flatMap { try? JSONDecoder().decode([T].self, from: $0) } ?? []
        }
        return OptionsMemory(
            load: { list(.options, $0, as: ChatOption.self) },
            save: { session, options in defaults.set(try? JSONEncoder().encode(options), forKey: SessionMemoryKind.options.key(session)) },
            loadCommands: { list(.commands, $0, as: ChatCommand.self) },
            saveCommands: { session, commands in defaults.set(try? JSONEncoder().encode(commands), forKey: SessionMemoryKind.commands.key(session)) },
            loadAgent: { session in
                upgraded(.agent, session)
                return defaults.string(forKey: SessionMemoryKind.agent.key(session)) ?? ""
            },
            saveAgent: { session, agent in defaults.set(agent, forKey: SessionMemoryKind.agent.key(session)) },
            loadDraft: { session in drafts.get(session) },
            saveDraft: { session, text in drafts.set(session, text) },
            loadUnsent: { session in drafts.getUnsent(session) },
            saveUnsent: { session, unsent in drafts.setUnsent(session, unsent) },
            loadExplorer: { session in defaults.data(forKey: SessionMemoryKind.explorer.key(session)).flatMap { try? JSONDecoder().decode(ExplorerMemory.self, from: $0) } ?? ExplorerMemory() },
            saveExplorer: { session, kept in
                // a closed explorer that has nothing to remember leaves no key
                defaults.set(kept == ExplorerMemory() ? nil : try? JSONEncoder().encode(kept), forKey: SessionMemoryKind.explorer.key(session))
            },
            forget: { session in
                for kind in SessionMemoryKind.allCases {
                    defaults.removeObject(forKey: kind.key(session))
                    if let legacy = kind.legacyKey(session) { defaults.removeObject(forKey: legacy) }
                }
                drafts.set(session, "")
                drafts.setUnsent(session, Unsent())
            }
        )
    }
}

/// What the app keeps in the user defaults for each session: a new kind goes here, and `forget` removes it with the session. The key is the session's (`SessionKey.stored`).
public enum SessionMemoryKind: String, CaseIterable, Sendable {
    case options, commands, agent, explorer

    public func key(_ session: SessionKey) -> String { "chat.\(rawValue).\(session.stored)" }

    /// What it was before sessions had a host, the bare id: only a session of This Mac has one.
    func legacyKey(_ session: SessionKey) -> String? { session.host == ServerChoice.thisMacID ? "chat.\(rawValue).\(session.id)" : nil }
}
