import Foundation
import Observation

// Messages put aside from the box to use later (⌘S): one list for the whole app, kept between runs. A draft is of no host: it keeps the files as they are on this Mac, and the box uploads
// them again, to the host of whatever session takes the draft, when it is used. A file that only lives in a temporary place (a picture dragged in as data, a copy of Carrier's own) is kept
// as a copy in `app/state/drafts`; one of the person's own stays where it is.

/// What the message box holds: the text (its long pasted texts are blocks of it), the attached files and what its `@` tags stand for.
public struct BoxContent: Equatable, Sendable {
    public var text: String
    public var files: [AttachedFile]
    public var references: [MessageReference]

    public init(text: String = "", files: [AttachedFile] = [], references: [MessageReference] = []) {
        self.text = text
        self.files = files
        self.references = references
    }

    public var isEmpty: Bool { text.allSatisfy(\.isWhitespace) && files.isEmpty }
}

public struct PromptDraft: Codable, Equatable, Identifiable, Sendable {
    public struct File: Codable, Equatable, Sendable {
        public var path: String
    }

    public var id = UUID()
    public var text: String
    public var files: [File]
    /// What the `@` tags of its text stood for; none for a draft that had none.
    public var references: [MessageReference]?
    /// The title of the session it was written in; empty for a new session.
    public var origin: String
    public var saved: Date

    /// Its one line in the list: the text, a pasted one as a few words about it, else the names of the files.
    public var preview: String {
        let words = messagePreview(text).split(whereSeparator: \.isWhitespace).prefix(30).joined(separator: " ")
        return words.isEmpty ? files.map { ($0.path as NSString).lastPathComponent }.joined(separator: ", ") : words
    }
}

@MainActor @Observable public final class PromptDrafts {
    public static let key = "chat.promptDrafts"
    /// Where a list that could not be read is put, so the next save does not write over it.
    public static let unreadableKey = "chat.promptDrafts.unreadable"
    public static let standard = PromptDrafts(defaults: .standard, carrierFolder: carrierFolder(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory()))

    /// Newest first.
    public private(set) var all: [PromptDraft] = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let carrier: String
    private var places: CarrierPlaces { CarrierPlaces(folder: carrier) }

    public init(defaults: UserDefaults, carrierFolder: String) {
        self.defaults = defaults
        carrier = URL(fileURLWithPath: carrierFolder).standardizedFileURL.path
        guard let data = defaults.data(forKey: Self.key) else { return }
        do {
            all = try JSONDecoder().decode([PromptDraft].self, from: data)
        } catch {
            defaults.set(data, forKey: Self.unreadableKey)
            NSLog("Carrier: the saved drafts could not be read: %@", String(describing: error))
        }
    }

    /// Puts `content` aside; false when there is nothing in it, or when a file could not be kept: one this Mac cannot read (it is gone, or only a host has it) or one that cannot go
    /// (the box then stays as it is, and its chip says why).
    @discardableResult public func save(_ content: BoxContent, origin: String, now: Date = Date()) -> Bool {
        guard content.isEmpty == false else { return false }
        // a message that came back to the box (a refused send, a queued one taken back to edit) has its files as lines of the text: they are files again
        let typed = extractAttachments(content.text) { attachedFile(at: URL(fileURLWithPath: $0), carrierFolder: carrier).problem == nil }
        let inText = typed.paths.map { attachedFile(at: URL(fileURLWithPath: $0), carrierFolder: carrier) }
        var files: [PromptDraft.File] = []
        do {
            for file in content.files + inText { files.append(try kept(file)) }
        } catch {
            NSLog("Carrier: a draft could not be saved: %@", String(describing: error))
            files.forEach { Self.removeCopy($0.path, in: places.appDrafts) }
            return false
        }
        let tags = sentReferences(in: typed.text, picked: content.references)
        all.insert(PromptDraft(text: typed.text, files: files, references: tags.isEmpty ? nil : tags, origin: origin, saved: now), at: 0)
        write()
        return true
    }

    /// Takes a draft out of the list: its text and its files as they are on this Mac, for the box to upload (`AttachmentUploads.attach`); `release` takes the drafts' own copies away, to be called
    /// once that is done.
    public func take(_ id: UUID) -> (content: BoxContent, release: @Sendable () -> Void)? {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return nil }
        let draft = all.remove(at: index)
        write()
        let (drafts, copies) = (places.appDrafts, draft.files.map(\.path))
        let files = draft.files.map { attachedFile(at: URL(fileURLWithPath: $0.path), carrierFolder: carrier) }
        return (BoxContent(text: draft.text, files: files, references: draft.references ?? []), { copies.forEach { Self.removeCopy($0, in: drafts) } })
    }

    public func holdsFolder(_ id: UUID) -> Bool {
        all.first { $0.id == id }?.files.contains { attachedFile(at: URL(fileURLWithPath: $0.path), carrierFolder: carrier).kind == .folder } ?? false
    }

    public func delete(_ id: UUID) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        all.remove(at: index).files.forEach { Self.removeCopy($0.path, in: places.appDrafts) }
        write()
    }

    /// Whether `path` is in a place that does not last: the system's temporary folder (a picture dragged in as data waits there), or the files of Carrier's own sessions service.
    private func isTemporary(_ path: String) -> Bool {
        [FileManager.default.temporaryDirectory.standardizedFileURL.path, places.sessionsPending, places.sessionsData].contains { path.hasPrefix($0 + "/") }
    }

    /// A file as a draft keeps it, read where this Mac has it (`AttachedFile.local`): a folder, or a file of the person's, stays where it is; one in a temporary place is copied into the drafts' folder.
    private func kept(_ file: AttachedFile) throws -> PromptDraft.File {
        guard file.problem == nil, let local = file.local, FileManager.default.fileExists(atPath: local) else { throw DraftError.unreadable(file.name) }
        guard file.kind != .folder, isTemporary(local) else { return PromptDraft.File(path: local) }
        let folder = URL(fileURLWithPath: places.appDrafts).appendingPathComponent(UUID().uuidString)
        let copy = folder.appendingPathComponent((local as NSString).lastPathComponent)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.copyItem(atPath: local, toPath: copy.path)
        } catch {
            Self.removeCopy(copy.path, in: places.appDrafts)
            throw error
        }
        return PromptDraft.File(path: copy.path)
    }

    private enum DraftError: Error { case unreadable(String) }

    /// Removes the folder of a drafts' copy, `<drafts>/<id>/<name>`; any other path is left alone.
    private nonisolated static func removeCopy(_ path: String, in drafts: String) {
        guard URL(fileURLWithPath: path).deletingLastPathComponent().deletingLastPathComponent().path == drafts else { return }
        do { try FileManager.default.removeItem(at: URL(fileURLWithPath: path).deletingLastPathComponent()) } catch { NSLog("Carrier: a draft's file could not be removed: %@", String(describing: error)) }
    }

    private func write() {
        do { defaults.set(try JSONEncoder().encode(all), forKey: Self.key) } catch { NSLog("Carrier: the drafts could not be saved: %@", String(describing: error)) }
    }
}
