import Foundation
import Observation

// Messages put aside from the box to use later (⌘S): one list for the whole app, kept between runs. A draft keeps its own copy of each of
// Carrier's copies in `app/state/drafts`, because the host sweeps `chat/pending` after a day and deletes a session's files with it.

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
        public var source: String?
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

    /// Puts `content` aside; false when there is nothing in it, or when a file could not be kept (the box then stays as it is).
    @discardableResult public func save(_ content: BoxContent, origin: String, now: Date = Date()) -> Bool {
        guard content.isEmpty == false else { return false }
        // a copy the host swept after a day is made again first, as for a send; with one that cannot be had any more, nothing is saved
        let boxFiles = refreshedCopies(content.files, carrierFolder: carrier)
        guard lostInRefresh(content.files, boxFiles) == false else { return false }
        // a message that came back to the box (a refused send, a queued one taken back to edit) has its files as lines of the text: they are files again
        let typed = extractAttachments(content.text) { attachedFile(at: URL(fileURLWithPath: $0), carrierFolder: carrier).problem == nil }
        let inText = typed.paths.map { attachedFile(at: URL(fileURLWithPath: $0), carrierFolder: carrier) }
        var files: [PromptDraft.File] = []
        do {
            for file in boxFiles + inText { files.append(try kept(file)) }
        } catch {
            NSLog("Carrier: a draft could not be saved: %@", String(describing: error))
            files.forEach { removeCopy($0.path) }
            return false
        }
        // every file is safe, so the box's own copies can go; one that a sent or queued message also names has no `source` and stays
        for file in boxFiles { discardAttachment(file, carrierFolder: carrier) }
        let tags = sentReferences(in: typed.text, picked: content.references)
        all.insert(PromptDraft(text: typed.text, files: files, references: tags.isEmpty ? nil : tags, origin: origin, saved: now), at: 0)
        write()
        return true
    }

    /// Takes a draft out of the list, its files ready to be sent again.
    public func take(_ id: UUID) -> BoxContent? {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return nil }
        let draft = all.remove(at: index)
        write()
        return BoxContent(text: draft.text, files: refreshedCopies(draft.files.map(restored), carrierFolder: carrier), references: draft.references ?? [])
    }

    public func delete(_ id: UUID) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        all.remove(at: index).files.forEach { removeCopy($0.path) }
        write()
    }

    /// A file as a draft keeps it: one of Carrier's copies (in `pending` or in a session's folder) is copied into the drafts' folder; any
    /// other file, a folder among them, stays where it is.
    private func kept(_ file: AttachedFile) throws -> PromptDraft.File {
        let temporary = [places.chatPending, places.chatSessions].contains { file.path.hasPrefix($0 + "/") }
        guard temporary, FileManager.default.fileExists(atPath: file.path) else { return PromptDraft.File(path: file.path, source: file.source) }
        let folder = URL(fileURLWithPath: places.appDrafts).appendingPathComponent(UUID().uuidString)
        let copy = folder.appendingPathComponent(file.name)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.copyItem(atPath: file.path, toPath: copy.path)
        } catch {
            removeCopy(copy.path)
            throw error
        }
        return PromptDraft.File(path: copy.path, source: file.source)
    }

    /// A draft's file back in the box. The drafts' own copy is copied into `pending` as a file just dropped is, and goes once that one is made,
    /// unless the original is gone (a dragged screenshot, a recalled message): then it is what a swept copy is made again from, and it stays.
    private func restored(_ file: PromptDraft.File) -> AttachedFile {
        let url = URL(fileURLWithPath: file.path)
        guard isCopy(file.path) else {
            var there = attachedFile(at: url, carrierFolder: carrier)
            there.source = file.source
            return there
        }
        // `attachedCopy` names the drafts' copy as the source, which makes the new one the box's own: taking its chip out removes it
        var back = attachedCopy(of: url, carrierFolder: carrier)
        if let original = file.source, FileManager.default.fileExists(atPath: original) {
            // also when the drafts' copy is gone: the file is then made again from the original
            back.source = original
            if back.path != file.path { removeCopy(file.path) }
        }
        // ponytail: nothing removes a copy that stayed; a cleanup is due if they ever add up (Carrier Dev shares the folder and not the list, so it cannot just delete the unlisted ones)
        return back
    }

    /// Whether `path` is `<drafts>/<id>/<name>`.
    private func isCopy(_ path: String) -> Bool {
        URL(fileURLWithPath: path).deletingLastPathComponent().deletingLastPathComponent().path == places.appDrafts
    }

    private func removeCopy(_ path: String) {
        guard isCopy(path) else { return }
        do { try FileManager.default.removeItem(at: URL(fileURLWithPath: path).deletingLastPathComponent()) } catch { NSLog("Carrier: a draft's file could not be removed: %@", String(describing: error)) }
    }

    private func write() {
        do { defaults.set(try JSONEncoder().encode(all), forKey: Self.key) } catch { NSLog("Carrier: the drafts could not be saved: %@", String(describing: error)) }
    }
}
