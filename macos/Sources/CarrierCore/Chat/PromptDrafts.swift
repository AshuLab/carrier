import Foundation
import Observation

// Messages put aside from the box to use later (⌘S): one list for the whole app, kept between runs. The copy of an attached file moves from
// `chat/pending`, which the host sweeps after a day, to `chat/drafts` while its draft waits, and moves back when the draft is taken.

/// What the message box holds: the typed text, the long pasted texts and the attached files.
public struct BoxContent: Equatable, Sendable {
    public var text: String
    public var pastes: [String]
    public var files: [AttachedFile]

    public init(text: String = "", pastes: [String] = [], files: [AttachedFile] = []) {
        self.text = text
        self.pastes = pastes
        self.files = files
    }

    public var isEmpty: Bool { text.allSatisfy(\.isWhitespace) && pastes.isEmpty && files.isEmpty }
}

public struct PromptDraft: Codable, Equatable, Identifiable, Sendable {
    public struct File: Codable, Equatable, Sendable {
        public var path: String
        public var source: String?
    }

    public var id = UUID()
    public var text: String
    public var pastes: [String]
    public var files: [File]
    /// The title of the session it was written in; empty for a new session.
    public var origin: String
    public var saved: Date

    /// Its one line in the list: the text, else the pasted text, else the names of the files.
    public var preview: String {
        let words = ([text] + pastes).first { $0.allSatisfy(\.isWhitespace) == false }
        return words.map { $0.split(whereSeparator: \.isWhitespace).prefix(30).joined(separator: " ") }
            ?? files.map { ($0.path as NSString).lastPathComponent }.joined(separator: ", ")
    }
}

@MainActor @Observable public final class PromptDrafts {
    public static let key = "chat.promptDrafts"
    public static let standard = PromptDrafts(defaults: .standard, carrierFolder: carrierFolder(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory()))

    /// Newest first.
    public private(set) var all: [PromptDraft] = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let carrier: String

    public init(defaults: UserDefaults, carrierFolder: String) {
        self.defaults = defaults
        carrier = URL(fileURLWithPath: carrierFolder).standardizedFileURL.path
        guard let data = defaults.data(forKey: Self.key) else { return }
        do { all = try JSONDecoder().decode([PromptDraft].self, from: data) } catch { NSLog("Carrier: the saved drafts could not be read: %@", String(describing: error)) }
    }

    /// Puts `content` aside; false when there is nothing in it.
    @discardableResult public func save(_ content: BoxContent, origin: String, now: Date = Date()) -> Bool {
        guard content.isEmpty == false else { return false }
        let places = CarrierPlaces(folder: carrier)
        let files = content.files.map { PromptDraft.File(path: moved($0.path, from: places.chatPending, to: places.chatDrafts), source: $0.source) }
        all.insert(PromptDraft(text: content.text, pastes: content.pastes, files: files, origin: origin, saved: now), at: 0)
        write()
        return true
    }

    /// Takes a draft out of the list, its files ready to be sent again.
    public func take(_ id: UUID) -> BoxContent? {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return nil }
        let draft = all.remove(at: index)
        write()
        let places = CarrierPlaces(folder: carrier)
        let files = draft.files.map { kept in
            let path = moved(kept.path, from: places.chatDrafts, to: places.chatPending)
            var file = attachedFile(at: URL(fileURLWithPath: path), carrierFolder: carrier)
            file.source = kept.source
            return file
        }
        return BoxContent(text: draft.text, pastes: draft.pastes, files: refreshedCopies(files, carrierFolder: carrier))
    }

    public func delete(_ id: UUID) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        let drafts = CarrierPlaces(folder: carrier).chatDrafts
        for file in all.remove(at: index).files {
            let folder = URL(fileURLWithPath: file.path).deletingLastPathComponent()
            if folder.deletingLastPathComponent().path == drafts { try? FileManager.default.removeItem(at: folder) }
        }
        write()
    }

    /// Moves the `<id>/` folder of a copy from one of Carrier's two folders to the other and says where the file is now. A file that is
    /// anywhere else, or that cannot be moved, stays where it is. The date is set to now: the host sweeps `pending` by it.
    private func moved(_ path: String, from: String, to: String) -> String {
        let file = URL(fileURLWithPath: path)
        let folder = file.deletingLastPathComponent()
        guard folder.deletingLastPathComponent().standardizedFileURL.path == from else { return path }
        let target = URL(fileURLWithPath: to).appendingPathComponent(folder.lastPathComponent)
        do {
            try FileManager.default.createDirectory(atPath: to, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: folder, to: target)
            try FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: target.path)
        } catch {
            NSLog("Carrier: a draft's file could not be moved: %@", String(describing: error))
        }
        let now = target.appendingPathComponent(file.lastPathComponent).path
        return FileManager.default.fileExists(atPath: now) ? now : path
    }

    private func write() {
        do { defaults.set(try JSONEncoder().encode(all), forKey: Self.key) } catch { NSLog("Carrier: the drafts could not be saved: %@", String(describing: error)) }
    }
}
