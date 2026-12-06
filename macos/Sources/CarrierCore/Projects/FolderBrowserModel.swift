import Foundation
import Observation

/// Loads the folders of the host's disk for the folder browser (FolderBrowser.swift): one folder at a time, `loading` until the host answers, `failed` with the words when it does not,
/// `ready` with the state otherwise. An answer for a folder the person has already left is dropped, so a slow host never puts back what they moved away from.
@MainActor @Observable public final class FolderBrowserModel {
    public enum Phase: Equatable, Sendable {
        /// Asking the host for this folder.
        case loading(path: String)
        /// The host could not list this folder; the words to show, and the folder to ask for again.
        case failed(path: String, words: String)
        case ready
    }

    public private(set) var phase: Phase
    /// The last folder the host listed: what is drawn while the next one loads, and what the footer reads. nil until the first answer.
    public private(set) var state: FolderBrowserState?
    @ObservationIgnored private let host: SessionsHost
    @ObservationIgnored private let home: String
    @ObservationIgnored private let projectsPath: String
    @ObservationIgnored private let bundle: Bundle?
    @ObservationIgnored private let locale: Locale
    @ObservationIgnored private var latest = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var showHidden = false

    /// `start` is where it opens: the current value of what is being chosen, or the host's home. `home` and `projectsPath` are the host's, as `ProjectsModel` has them.
    public init(host: SessionsHost, start: String, home: String, projectsPath: String, bundle: Bundle? = nil, locale: Locale = .current) {
        self.host = host
        self.home = home
        self.projectsPath = projectsPath
        self.bundle = bundle
        self.locale = locale
        phase = .loading(path: start)
    }

    /// The folder being asked for or shown, for the crumbs while it loads or when it failed.
    public var path: String {
        switch phase {
        case .loading(let path), .failed(let path, _): path
        case .ready: state?.path ?? ""
        }
    }

    /// Begins at the folder given to `init`; a folder that is gone (a projects folder not made yet) opens the nearest folder above it that is there.
    public func start() {
        go(to: path, fallingBackUp: true)
    }

    /// Shows the folder `path`; `selecting` is the folder inside it to choose at once (the one the person just left to come up).
    public func go(to path: String, selecting: String? = nil, fallingBackUp: Bool = false) {
        task?.cancel()
        task = Task { await load(path, selecting: selecting, fallingBackUp: fallingBackUp) }
    }

    /// Waits for the folder asked for last to be shown or to fail.
    public func settled() async { await task?.value }

    /// Asks for the folder shown again after a failure.
    public func retry() { go(to: path) }

    /// Loads `path` and shows it, unless another folder was asked for meanwhile; awaiting it is what a test does.
    public func load(_ path: String, selecting: String? = nil, fallingBackUp: Bool = false) async {
        latest += 1
        let mine = latest
        phase = .loading(path: path)
        var asking = path
        while true {
            do {
                let listing = try await host.listDirectory(asking)
                guard mine == latest else { return }
                state = FolderBrowserState(listing: listing, home: home, projectsPath: projectsPath, showHidden: showHidden, selecting: selecting)
                phase = .ready
                return
            } catch {
                guard mine == latest else { return }
                if fallingBackUp, folderBrowserFolderIsMissing(error), let above = folderParent(of: asking) {
                    asking = above
                    continue
                }
                phase = .failed(path: asking, words: folderBrowserFailure(error, bundle: bundle, locale: locale))
                return
            }
        }
    }

    /// Chooses a listed folder (a click on its row).
    public func select(_ path: String) { state?.select(path) }

    public func toggleHidden() {
        showHidden.toggle()
        state?.setShowHidden(showHidden)
    }

    /// Answers a key; a folder to open is asked for here, and Escape is left to the owner, which closes the browser.
    public func press(_ key: FolderBrowserKey) -> FolderBrowserStep {
        if key == .escape { return .cancel }
        // a folder that could not be listed still has a folder above it
        if case .failed(let failed, _) = phase, key == .left || key == .parent, let above = folderParent(of: failed) {
            go(to: above)
            return .open(above)
        }
        guard phase == .ready, var current = state else { return .stay }
        let came = current.path
        let step = current.press(key)
        state = current
        if case .open(let target) = step { go(to: target, selecting: target == current.parentPath ? came : nil) }
        return step
    }

    /// Goes up one folder, choosing the one that was left.
    public func goUp() {
        guard let current = state, let parent = current.parentPath else { return }
        go(to: parent, selecting: current.path)
    }
}
