import Foundation

/// An attached file stored in a draft on its host (ADR 0110).
public struct DraftAttachmentRecord: Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let path: String
    public let size: Int

    public init(id: String, name: String, path: String, size: Int) {
        (self.id, self.name, self.path, self.size) = (id, name, path, size)
    }

    public init(_ file: AttachedFile) {
        self.id = file.copy?.id ?? file.id
        self.name = file.name
        self.path = file.path
        self.size = Int(file.size ?? 0)
    }

    public var attachedFile: AttachedFile {
        // a size of 0 is one that was never known (a file named by a cancelled preparation)
        var file = AttachedFile(path: path, kind: attachmentKind(ofExtension: (path as NSString).pathExtension), size: size > 0 ? Int64(size) : nil, id: id)
        file.copy = HostCopy(id: id, at: Date())
        file.onHost = true
        return file
    }
}

/// An `@` reference stored in a draft on its host (ADR 0110).
public struct DraftReferenceRecord: Codable, Equatable, Hashable, Sendable {
    public enum Kind: String, Codable, Equatable, Hashable, Sendable { case session, agent, host }

    public let kind: Kind
    public let sessionId: String?
    public let agent: String?
    public let serverId: String?
    public let name: String?
    public let label: String

    public init(kind: Kind, sessionId: String? = nil, agent: String? = nil, serverId: String? = nil, name: String? = nil, label: String) {
        (self.kind, self.sessionId, self.agent, self.serverId, self.name, self.label) = (kind, sessionId, agent, serverId, name, label)
    }

    public init(_ reference: MessageReference) {
        self.kind = switch reference.kind {
        case .session: .session
        case .agent: .agent
        case .host: .host
        }
        self.sessionId = reference.sessionId
        self.agent = reference.agent
        self.serverId = reference.serverId
        self.name = reference.name
        self.label = reference.token
    }

    public var messageReference: MessageReference {
        switch kind {
        case .session: .session(sessionId ?? "", token: label)
        case .agent: .agent(agent ?? "", token: label)
        case .host: .host(serverId ?? "", name: name ?? "", token: label)
        }
    }
}

/// Unsent composer content kept on an existing session's host (ADR 0110).
public struct SessionDraftRecord: Codable, Equatable, Hashable, Sendable {
    public let text: String
    public let files: [DraftAttachmentRecord]
    public let references: [DraftReferenceRecord]
    public let updatedAt: Int

    public init(text: String, files: [DraftAttachmentRecord] = [], references: [DraftReferenceRecord] = [], updatedAt: Int = Date().epochMilliseconds) {
        (self.text, self.files, self.references, self.updatedAt) = (text, files, references, updatedAt)
    }

    private enum CodingKeys: String, CodingKey { case text, files, references, updatedAt }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        text = try values.decodeIfPresent(String.self, forKey: .text) ?? ""
        files = try values.decodeIfPresent([DraftAttachmentRecord].self, forKey: .files) ?? []
        references = try values.decodeIfPresent([DraftReferenceRecord].self, forKey: .references) ?? []
        updatedAt = try values.decodeIfPresent(Int.self, forKey: .updatedAt) ?? 0
    }

    public var isEmpty: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && files.isEmpty
    }

    /// One-line summary for the sidebar row: first non-empty line of text, or the attachment count when only files are attached.
    public func preview(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let firstLine = text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.isEmpty == false }
        if let firstLine, firstLine.isEmpty == false { return firstLine }
        if files.isEmpty == false { return Copy.sessionDraftAttachments(count: files.count, bundle: bundle, locale: locale) }
        return ""
    }
}

/// The workspace, branch and agent settings of a New session draft (ADR 0110).
public struct NewSessionDraftPlanRecord: Codable, Equatable, Hashable, Sendable {
    public enum WorkspaceKind: String, Codable, Equatable, Hashable, Sendable { case folder, repo, newProject, scratch, none }
    public enum StartFrom: String, Codable, Equatable, Hashable, Sendable { case local, remote }

    public let workspaceKind: WorkspaceKind
    public let folder: String?
    public let repo: String?
    public let newProject: String?
    public let worktree: Bool?
    public let worktreeName: String?
    public let branch: String?
    public let startFrom: StartFrom?
    public let agent: String?
    public let options: [String: String]?

    public init(
        workspaceKind: WorkspaceKind, folder: String? = nil, repo: String? = nil, newProject: String? = nil,
        worktree: Bool? = nil, worktreeName: String? = nil, branch: String? = nil, startFrom: StartFrom? = nil,
        agent: String? = nil, options: [String: String]? = nil
    ) {
        (self.workspaceKind, self.folder, self.repo, self.newProject) = (workspaceKind, folder, repo, newProject)
        (self.worktree, self.worktreeName, self.branch, self.startFrom) = (worktree, worktreeName, branch, startFrom)
        (self.agent, self.options) = (agent, options)
    }
}

/// An unsent New session draft as the host's `list` carries it (ADR 0110).
public struct NewSessionDraftRecord: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let text: String
    public let files: [DraftAttachmentRecord]
    public let references: [DraftReferenceRecord]
    public let plan: NewSessionDraftPlanRecord
    public let updatedAt: Int

    public init(
        id: String, text: String, files: [DraftAttachmentRecord] = [], references: [DraftReferenceRecord] = [],
        plan: NewSessionDraftPlanRecord, updatedAt: Int = Date().epochMilliseconds
    ) {
        (self.id, self.text, self.files, self.references, self.plan, self.updatedAt) = (id, text, files, references, plan, updatedAt)
    }

    private enum CodingKeys: String, CodingKey { case id, text, files, references, plan, updatedAt }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        text = try values.decodeIfPresent(String.self, forKey: .text) ?? ""
        files = try values.decodeIfPresent([DraftAttachmentRecord].self, forKey: .files) ?? []
        references = try values.decodeIfPresent([DraftReferenceRecord].self, forKey: .references) ?? []
        plan = try values.decode(NewSessionDraftPlanRecord.self, forKey: .plan)
        updatedAt = try values.decodeIfPresent(Int.self, forKey: .updatedAt) ?? 0
    }
}

/// Identifies a New session draft across hosts (`host` + `id`).
public struct DraftKey: Hashable, Codable, Sendable {
    public let host: String
    public let id: String

    public init(host: String, id: String) {
        self.host = host
        self.id = id
    }
}

/// A New session draft in the sidebar, carrying its host and stale state.
public struct NewSessionDraftRow: Equatable, Hashable, Identifiable, Sendable {
    public let host: String
    public let record: NewSessionDraftRecord
    public var stale: Bool

    public var id: String { "\(host):\(record.id)" }
    public var key: DraftKey { DraftKey(host: host, id: record.id) }
    public var updatedAt: Date { Date(ms: record.updatedAt) }
    public var scratch: Bool { record.plan.workspaceKind == .scratch }
    public var agent: String? { record.plan.agent }
    public var branch: String? { record.plan.branch }
    public var base: String { record.plan.folder ?? record.plan.repo ?? record.plan.newProject ?? "" }

    public init(host: String, record: NewSessionDraftRecord, stale: Bool = false) {
        (self.host, self.record, self.stale) = (host, record, stale)
    }

    /// First non-empty line of the draft text, or attachment count, or fallback title.
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let firstLine = record.text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.isEmpty == false }
        if let firstLine, firstLine.isEmpty == false { return firstLine }
        if record.files.isEmpty == false { return Copy.sessionDraftAttachments(count: record.files.count, bundle: bundle, locale: locale) }
        return Copy.sessionDraftUntitled(bundle: bundle, locale: locale)
    }

    /// Display label for the workspace on line 2 of the sidebar row.
    public func workspaceLabel(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch record.plan.workspaceKind {
        case .scratch: Copy.sessionScratch(bundle: bundle, locale: locale)
        case .folder: record.plan.folder.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
        case .repo: record.plan.repo ?? ""
        case .newProject: record.plan.newProject ?? ""
        case .none: ""
        }
    }
}
