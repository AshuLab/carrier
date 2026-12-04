import Foundation
import Observation

// The sheet that creates a skill for a stage (docs/macos/settings-carrier.md, "Skills"; ADR 0066): three steps, how it fits, writing it and a summary, and `Create and use` only at the end. The sessions service writes the skill
// (`createSkill`, src/sessions/skill-create.ts, announced as `skillCreate`) and the app only draws the form, checks the name as it is typed and chooses the skill for the stage once the account's list holds it.

/// What `createSkill` answers: the skill's name and folder, and what became of each link into a harness. One link failing does not undo the skill nor the others.
public struct SkillCreatedReply: Decodable, Equatable, Sendable {
    public struct Link: Decodable, Equatable, Sendable {
        /// `claude` or `agy`
        public let harness: String
        public let path: String
        public let linked: Bool
        /// the code of the failure (`EACCES`), only for a link that was not made
        public let error: String?
    }

    public let name: String
    public let path: String
    public let links: [Link]
}

extension ControlClient {
    /// Asks the sessions service to write the skill. nil, with nothing sent, when the host does not announce `skillCreate` (a host older than the app); a name or text it refuses, or a place that is taken, throws `.remote` with the host's words and nothing is written.
    public func createSkill(name: String, description: String, instructions: String) throws -> SkillCreatedReply? {
        try request("createSkill", requires: .skillCreate, fields: ",\"name\":\(jsonString(name)),\"description\":\(jsonString(description)),\"instructions\":\(jsonString(instructions))", as: SkillCreatedReply.self)
    }
}

// Checking what is typed. The engine's checks are the ones that count; these only help the person type, and the sheet shows the engine's words when it refuses.

/// Why a name for a new skill is not accepted, in the order the sheet tells it.
public enum SkillNameProblem: Equatable, Sendable {
    case empty, badStart, badCharacters, tooLong, taken
}

/// What the sessions service refuses for a created skill's name (`createdSkillName` of src/sessions/skill-create.ts: `/^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/`): one to 64 characters, a letter or digit first, then letters, digits, `_`, `.` or `-`.
/// It walks the characters and is no regular expression on purpose: `$` matches before a final newline in Swift, so a name followed by a newline would pass; here a newline, like a space, is not a character a name may hold, and no text is trimmed.
/// `taken` is the names the account's list holds, which the engine refuses too (it looks in folders, so it can refuse more).
public func skillNameProblem(_ name: String, taken: [String] = []) -> SkillNameProblem? {
    let scalars = Array(name.unicodeScalars)
    func alphanumeric(_ scalar: Unicode.Scalar) -> Bool { ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar) || ("0"..."9").contains(scalar) }
    guard let first = scalars.first else { return .empty }
    if alphanumeric(first) == false { return .badStart }
    if scalars.dropFirst().contains(where: { alphanumeric($0) == false && "_.-".unicodeScalars.contains($0) == false }) { return .badCharacters }
    if scalars.count > skillNameLimit { return .tooLong }
    return taken.contains { $0.caseInsensitiveCompare(name) == .orderedSame } ? .taken : nil
}

/// What the sessions service's socket takes for a skill's text (`createSkillRequest` of src/sessions/engine-config-schemas.ts): up to 64 characters of name, 1024 of description and 12000 of instructions, counted as JavaScript counts them.
let skillNameLimit = 64
let skillDescriptionLimit = 1024
let skillInstructionsLimit = 12_000

/// What Carrier expects of a skill's text for each kind of stage, which a skill that mentions it more likely leaves (docs/writing-a-skill.md, "What the skill has to leave for the engine"). Only hints: a text can do the work in other words.
extension SkillStage {
    var expectations: [(hint: Copy.RolesNewHint, pattern: String)] {
        switch self {
        case .ship: [(.shipCloses, #"closes\s+#"#), (.shipWorktree, "worktree"), (.shipReport, #"head\s+commit"#)]
        case .fix: [(.fixAnswer, #"\b(thread|reply|replies|answer)"#), (.fixPush, #"\bpush"#), (.fixMerge, #"(never|not|n't)\s+merge"#)]
        case .review: [(.reviewFindings, #"\bblockers?\b"#), (.reviewIds, #"\bids?\b"#), (.reviewUnverified, #"(could\s+not|cannot|can't|unable\s+to)\s+(verify|conclude)"#)]
        case .publish: [(.postPosts, #"gh\s+pr|pull\s+request"#), (.postIds, #"\bids?\b"#), (.postUnposted, #"could\s+not|cannot|can't|unable\s+to"#)]
        }
    }
}

/// One thing Carrier expects and whether the text mentions it.
public struct SkillHint: Equatable, Identifiable, Sendable {
    public let which: Copy.RolesNewHint
    public let mentioned: Bool
    public var id: String { "\(which)" }

    public func text(bundle: Bundle? = nil, locale: Locale = .current) -> String { Copy.rolesNewHint(which: which, bundle: bundle, locale: locale) }
    public func spoken(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.rolesNewHintSpoken(mentioned: mentioned ? .yes : .no, label: text(bundle: bundle, locale: locale), bundle: bundle, locale: locale)
    }
}

/// The sheet of one stage as a state: where the person is, what was typed and what Create and use did. The view draws it; the engine and the page's file are reached through `Actions`.
@MainActor @Observable public final class NewSkillSheet {
    public enum Step: Int, Sendable { case fits = 1, write, create }

    /// What Create and use did, so the sheet always says something about it.
    public enum Outcome: Equatable, Sendable {
        case idle
        /// the request is on its way, or the list is being read again
        case working
        /// the engine refused the name or the text, in its words; the person is back on the second step with what was typed and nothing was written
        case refused(String)
        /// the host could not be asked, did not answer or is older than the app (the words say to restart it)
        case failed(String)
        /// the skill was written, and the account's list does not hold it: which links failed, and nothing was chosen
        case notListed(path: String, failedLinks: [SkillCreatedReply.Link])
        /// the list holds it and the stage could not be saved with it, in the page's words
        case notChosen(String)
        /// the list holds it and the stage runs it
        case ready
    }

    public struct Actions {
        /// writes the skill (`createSkill`); nil when the host does not announce it (a host older than the app)
        public var create: @Sendable (_ name: String, _ description: String, _ instructions: String) async throws -> SkillCreatedReply?
        /// asks for a fresh list of the role's account and says what it holds
        public var list: @MainActor () async -> SkillListState?
        /// chooses the skill for the stage, as a typed name is written
        public var choose: @MainActor (_ name: String) async -> RoleSave

        public init(
            create: @escaping @Sendable (String, String, String) async throws -> SkillCreatedReply?, list: @escaping @MainActor () async -> SkillListState?,
            choose: @escaping @MainActor (String) async -> RoleSave
        ) {
            (self.create, self.list, self.choose) = (create, list, choose)
        }
    }

    public let stage: SkillStage
    /// the stage as the group titles it
    public let stageTitle: String
    /// the account's harness icon, which decides how the skill is invoked (`$name` on Codex, `/name` on the others)
    public let icon: String?
    /// the names the account's list holds when the sheet opens: a new skill cannot take one of them
    private let listed: [String]
    private let actions: Actions

    public private(set) var step: Step
    public var name: String
    public var description = ""
    public var instructions = ""
    public private(set) var outcome = Outcome.idle
    /// what the engine answered, once it wrote the skill: Try again asks the list again and never writes twice
    private var created: SkillCreatedReply?

    /// With a `name` (a typed name the list lacks, which the sheet was opened to create) it starts on the second step with it; else on the first.
    public init(stage: SkillStage, stageTitle: String, icon: String?, listed: [String], name: String? = nil, actions: Actions) {
        (self.stage, self.stageTitle, self.icon, self.listed, self.actions) = (stage, stageTitle, icon, listed, actions)
        self.name = name ?? ""
        step = name == nil ? .fits : .write
    }

    // Steps

    /// From the first step: the stage's template in the fields, or empty ones, and on to the second. A name already typed (the sheet opened to create it) is kept.
    public func start(from template: Bool) {
        let skill = stage.template
        (description, instructions) = template ? (skill.description, skill.instructions) : ("", "")
        if name.isEmpty { name = template ? skill.name : "" }
        outcome = .idle
        step = .write
    }

    public func back() {
        guard outcome != .working, let previous = Step(rawValue: step.rawValue - 1) else { return }
        outcome = .idle
        step = previous
    }

    /// The step after the second needs a valid name, description and instructions.
    public func next() {
        guard step == .write, canContinue else { return }
        outcome = .idle
        step = .create
    }

    // What is typed

    public var nameProblem: SkillNameProblem? { skillNameProblem(name, taken: listed) }

    /// The words under the name field; nil for a valid name and for an empty one, which is only not yet written.
    public func nameWords(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        guard let problem = nameProblem, problem != .empty else { return nil }
        let which: Copy.RolesNewNameProblem = switch problem {
        case .badStart, .empty: .badStart
        case .badCharacters: .badCharacters
        case .tooLong: .tooLong
        case .taken: .taken
        }
        return Copy.rolesNewNameProblem(which: which, limit: skillNameLimit, name: name, bundle: bundle, locale: locale)
    }

    /// The engine trims the description and the instructions, and wants the description in one line (a `\r` or `\n` is a break); the socket caps their size as `utf16` counts.
    private var descriptionBlank: Bool { description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var descriptionBroken: Bool { description.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.contains { $0 == "\n" || $0 == "\r" } }
    private var descriptionLong: Bool { description.utf16.count > skillDescriptionLimit }
    private var instructionsBlank: Bool { instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var instructionsLong: Bool { instructions.utf16.count > skillInstructionsLimit }

    public func descriptionWords(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        if descriptionBroken { return Copy.rolesNewDescriptionProblem(which: .lineBreak, limit: skillDescriptionLimit, bundle: bundle, locale: locale) }
        if descriptionLong { return Copy.rolesNewDescriptionProblem(which: .tooLong, limit: skillDescriptionLimit, bundle: bundle, locale: locale) }
        return nil
    }

    public func instructionsWords(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        instructionsLong ? Copy.rolesNewInstructionsProblem(limit: skillInstructionsLimit, bundle: bundle, locale: locale) : nil
    }

    /// The second step goes on only with all three valid.
    public var canContinue: Bool {
        nameProblem == nil && descriptionBlank == false && descriptionBroken == false && descriptionLong == false && instructionsBlank == false && instructionsLong == false
    }

    /// Which of the things Carrier expects the text mentions, never blocking.
    public var hints: [SkillHint] {
        let text = description + "\n" + instructions
        return stage.expectations.map { SkillHint(which: $0.hint, mentioned: text.range(of: $0.pattern, options: [.regularExpression, .caseInsensitive]) != nil) }
    }

    public var hintsMentioned: Int { hints.filter(\.mentioned).count }

    /// The file as the sessions service writes it (`createSkill`): the name and the description (as a JSON string) in the front matter, then the instructions.
    public var file: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let quoted = (try? encoder.encode(description.trimmingCharacters(in: .whitespacesAndNewlines))).map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
        return "---\nname: \(name)\ndescription: \(quoted)\n---\n\n\(instructions.trimmingCharacters(in: .whitespacesAndNewlines))\n"
    }

    // What the third step says

    /// How the skill is invoked in a chat.
    public var invocation: String { skillInvocation(name, icon: icon) }

    /// The folder and the file the engine writes, and where it links them (see `rolesNewLinked`).
    public var written: String { "~/.agents/skills/\(name)/SKILL.md" }

    // Create and use

    /// Sends the request. A refusal puts the person back on the second step with its words; once the engine wrote the skill the account's list is read again and the stage takes it only if the list holds it.
    public func create() async {
        guard step == .create, canContinue, outcome != .working else { return }
        outcome = .working
        do {
            guard let reply = try await actions.create(name, description, instructions) else {
                outcome = .failed(Copy.rolesNewUnsupported())
                return
            }
            created = reply
            await settle()
        } catch ControlError.remote(let refusal) where refusal.code == Refusal.configNeedsNewerHost.code {
            // the host cannot write skills: nothing typed is wrong, so the person stays on the last step with the words that say to restart it
            outcome = .failed(refusal.shown())
        } catch ControlError.remote(let refusal) {
            outcome = .refused(refusal.shown())
            step = .write
        } catch {
            FileHandle.standardError.write(Data("carrier: creating a skill failed: \(error)\n".utf8))
            outcome = .failed(Copy.rolesNewFailed(reason: error.localizedDescription))
        }
    }

    /// After a skill that was written and not found on the list: asks the list again, without writing anything.
    public func tryAgain() async {
        guard created != nil, outcome != .working else { return }
        outcome = .working
        await settle()
    }

    /// A refusal is about what was typed: it goes when the person changes it.
    public func edited() {
        if case .refused = outcome { outcome = .idle }
    }

    private func settle() async {
        guard let created else { return }
        guard case .found = skillAnswer(await actions.list(), skill: created.name) else {
            outcome = .notListed(path: created.path, failedLinks: created.links.filter { $0.linked == false })
            return
        }
        if let problem = await actions.choose(created.name).problem {
            outcome = .notChosen(problem)
        } else {
            outcome = .ready
        }
    }

    /// The app's request: the sessions service's socket, one connection for each request, off the cooperative pool; a host older than the app throws `.configNeedsNewerHost`.
    public static func socketCreate(socketPath: @escaping @Sendable () -> String = { sessionsSocketPath() }) -> @Sendable (String, String, String) async throws -> SkillCreatedReply? {
        { name, description, instructions in
            try await withCheckedThrowingContinuation { answer in
                skillCreateQueue.async {
                    answer.resume(with: Result {
                        guard let client = ControlClient.connect(path: socketPath(), timeout: 30) else { throw ControlError.closed }
                        defer { client.close() }
                        _ = try client.supportedHello()
                        // a host that does not list `skillCreate` is older than the app: it is sent nothing and refused in the words that say to restart it
                        guard let reply = try client.createSkill(name: name, description: description, instructions: instructions) else { throw ControlError.remote(.configNeedsNewerHost) }
                        return reply
                    })
                }
            }
        }
    }
}

private let skillCreateQueue = DispatchQueue(label: "carrier.skill-create", qos: .userInitiated, attributes: .concurrent)
