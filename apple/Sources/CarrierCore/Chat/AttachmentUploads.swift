import Foundation

/// What `AttachmentUploads` fills: the files of a message box, the draft's or a session's.
@MainActor public protocol AttachmentBox: AnyObject {
    var files: [AttachedFile] { get set }
}

/// The files of one message box on their way to the host the box's session is on. A file is uploaded as soon as it is dropped, to whichever host that is (This Mac's own too: the app keeps no copy
/// of its own), its chip shows the progress and then names the path the host said; a chip taken out, or a box whose host changes, takes the host's copy away. The box waits for the uploads to end before it sends.
@MainActor public final class AttachmentUploads {
    private weak var box: (any AttachmentBox)?
    private let host: () -> (any SessionsHost)?
    private let carrierFolder: String
    private let now: () -> Date
    private var tasks: [String: Task<Void, Never>] = [:]

    /// The host sweeps what stays in its pending folder after a day: a copy older than this is uploaded again before it goes with a message.
    nonisolated static let staleAfter: TimeInterval = 12 * 60 * 60

    public init(box: any AttachmentBox, carrierFolder: String, now: @escaping () -> Date = Date.init, host: @escaping () -> (any SessionsHost)?) {
        (self.box, self.carrierFolder, self.now, self.host) = (box, carrierFolder, now, host)
    }

    /// Whether a file is still on its way: the message waits.
    public var isUploading: Bool { box?.files.contains { $0.uploading != nil } ?? false }

    /// Waits for the uploads that are running, for a caller that has nothing else to wait with (the tests, a script).
    public func settled() async {
        while let task = tasks.values.first { await task.value }
    }

    /// Dropped files become chips, the ones already there kept once, and each file starts going to the host. A folder is no upload: it stays the path it is, which only This Mac's host can read.
    @discardableResult public func attach(_ urls: [URL], cleanup: (@Sendable () -> Void)? = nil) -> Bool {
        guard let box else { return false }
        let fresh = urls.filter(\.isFileURL).filter { url in box.files.contains { $0.local == url.standardizedFileURL.path } == false }
        guard fresh.isEmpty == false else { return false }
        var running: [Task<Void, Never>] = []
        for url in fresh {
            box.files.append(AttachedFile(path: url.standardizedFileURL.path, kind: .other))
            if let task = begin(id: url.standardizedFileURL.path, from: url) { running.append(task) }
        }
        if let cleanup {
            let ids = Set(fresh.map(\.standardizedFileURL.path))
            Task {
                for task in running { await task.value }
                if box.files.contains(where: { ids.contains($0.id) && $0.problem != nil }) == false { cleanup() }
            }
        }
        return true
    }

    /// A chip for a file whose size says it cannot go (`attachmentSizeLimit`) and which was not even copied: it says "too big" and nothing is sent, so there is nothing to retry.
    func attachRefused(name: String, size: Int64) {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent(name).path
        box?.files.append(AttachedFile(path: path, kind: attachmentKind(ofExtension: (name as NSString).pathExtension), size: size, problem: .tooBig(size)))
    }

    /// Takes the chip out and the host's copy with it; an upload still running is cancelled, which makes the host drop what it has.
    public func remove(_ file: AttachedFile) {
        tasks.removeValue(forKey: file.id)?.cancel()
        box?.files.removeAll { $0.id == file.id }
        if let copy = file.copy { discard(copy, on: host()) }
    }

    /// The box is now on another host: each copy the old one kept is taken away and each file goes to the new one from where it was dropped. A file that is no longer there says so on its chip.
    public func moved(from old: (any SessionsHost)?) {
        guard let box else { return }
        for file in box.files {
            // a copy with no original here (a saved draft's) is the only one there is: it is not taken away
            guard let source = file.source else { continue }
            tasks.removeValue(forKey: file.id)?.cancel()
            if let copy = file.copy { discard(copy, on: old) }
            begin(id: file.id, from: URL(fileURLWithPath: source))
        }
    }

    /// Before a message goes: a copy the host may have swept (it is old) is uploaded again from the original, which is read as it is now. True when the send has to wait for that, or for a file that is gone to be seen.
    public func refreshStale() -> Bool {
        guard let box else { return false }
        var waits = false
        for file in box.files {
            guard let copy = file.copy, let source = file.source, now().timeIntervalSince(copy.at) > Self.staleAfter else { continue }
            begin(id: file.id, from: URL(fileURLWithPath: source))
            waits = true
        }
        return waits
    }

    /// Looks at what is at `url` and starts its upload into the chip `id` (which the box already holds): a file that cannot go says why on its chip and nothing is sent.
    @discardableResult func begin(id: String, from url: URL) -> Task<Void, Never>? {
        guard let box, let at = box.files.firstIndex(where: { $0.id == id }) else { return nil }
        var chip = attachedFile(at: url, carrierFolder: carrierFolder)
        chip.id = id
        guard chip.problem == nil, chip.kind != .folder else {
            box.files[at] = chip
            return nil
        }
        chip.source = chip.path
        chip.uploading = 0
        box.files[at] = chip
        let task = Task { @MainActor [weak self] in
            do {
                guard let uploads = self, let target = uploads.host() else { throw ControlError.closed }
                let uploaded = try await target.uploadAttachment(url) { sent in Task { @MainActor in uploads.sent(sent, of: id) } }
                // cancelled after its last reply (the chip went, or the box moved to another host): the copy is of no use
                if Task.isCancelled { uploads.discard(HostCopy(id: uploaded.id, at: uploads.now()), on: target) } else { uploads.finished(id, uploaded, on: target) }
            } catch {
                // whatever ended it: the chip went, or belongs to a newer upload
                if error is CancellationError || Task.isCancelled { return }
                self?.failed(id, error)
            }
        }
        tasks[id] = task
        return task
    }

    private func sent(_ bytes: Int64, of id: String) {
        guard let box, let at = box.files.firstIndex(where: { $0.id == id }), let before = box.files[at].uploading else { return }
        box.files[at].uploading = max(before, bytes)
    }

    private func finished(_ id: String, _ uploaded: HostAttachment, on target: any SessionsHost) {
        tasks[id] = nil
        guard let box, let at = box.files.firstIndex(where: { $0.id == id }) else {
            // the chip went while the last chunk was on its way
            discard(HostCopy(id: uploaded.id, at: now()), on: target)
            return
        }
        box.files[at].path = uploaded.path
        box.files[at].uploading = nil
        box.files[at].copy = HostCopy(id: uploaded.id, at: now())
    }

    private func failed(_ id: String, _ error: Error) {
        tasks[id] = nil
        guard let box, let at = box.files.firstIndex(where: { $0.id == id }) else { return }
        box.files[at].uploading = nil
        box.files[at].problem = error is ControlError ? .refused(ConversationModel.refusal(error)) : .notUploaded
    }

    /// Best effort: a copy that stays is swept by the host after a day.
    private func discard(_ copy: HostCopy, on target: (any SessionsHost)?) {
        guard let target else { return }
        Task { try? await target.discardAttachment(copy.id) }
    }
}

extension ConversationModel: AttachmentBox {}
