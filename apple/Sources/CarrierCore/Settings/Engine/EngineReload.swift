import Foundation

// Every save of `engine.json` or `providers.json` ends by asking the running engine to apply it (docs/specs/settings-apply-without-restart.md).

/// What came of asking the engine to read its settings again.
public enum ReloadOutcome: Equatable, Sendable {
    /// the engine read the files and runs on them
    case applied
    /// there was no one to ask (Carrier is stopped): it reads the files when it starts
    case nobody
    /// the engine is running and does not list `reload` (an older one): it reads the files when it restarts
    case unsupported
    /// the engine kept its settings; its refusal, the key named
    case refused(Refusal)
    /// an engine that was there did not answer (a timeout, a socket error): the file is written, and the engine may or may not have applied it
    case noAnswer
}

extension ReloadOutcome {
    /// Something went wrong in asking (the engine refused, or did not answer), as against a plain fact like "it reads it when it starts".
    public var isProblem: Bool {
        switch self {
        case .refused, .noAnswer: true
        case .applied, .nobody, .unsupported: false
        }
    }
}

/// What asks the running engine to read its settings again, and says what it answered.
public typealias Reload = () -> ReloadOutcome

/// `Reload` for the engine at `socketPath`. Blocks until the engine has answered (3 s to connect, 3 s to reply at most): a model runs it
/// with `await reloadOffMain`.
public func reloadEngine(socketPath: String = controlSocketPath()) -> ReloadOutcome {
    guard let client = ControlClient.connect(path: socketPath, timeout: 3) else { return .nobody }
    defer { client.close() }
    do {
        _ = try client.hello()
        return try client.reload() ? .applied : .unsupported
    } catch ControlError.remote(let problem) {
        return .refused(problem)
    } catch {
        FileHandle.standardError.write(Data("carrier: reload: \(error)\n".utf8))
        return .noAnswer
    }
}

/// The calls that wait on the engine (up to 6 s each) run here and not on a thread of the cooperative pool, which they would hold.
private let reloadQueue = DispatchQueue(label: "carrier.reload", qos: .userInitiated, attributes: .concurrent)

/// `reload` off the main thread, for whoever awaits it.
public func reloadOffMain(_ reload: @escaping Reload) async -> ReloadOutcome {
    await withCheckedContinuation { answer in reloadQueue.async { answer.resume(returning: reload()) } }
}

/// The last answer of the engine to a save of the settings, for every page that saves them: one answer outlives the tab that asked, and
/// an answer to an older ask is dropped when a newer one was made.
@MainActor @Observable public final class ReloadStatus {
    public static let shared = ReloadStatus()
    /// What the engine answered to the last ask; nil before any
    public private(set) var outcome: ReloadOutcome?
    /// An ask has not been answered yet
    public private(set) var pending = false
    /// How many answers were kept: a page that says a problem aloud listens to this, since two refusals in a row are equal as outcomes
    public private(set) var answers = 0

    @ObservationIgnored private var asks = 0
    @ObservationIgnored private let reload: Reload

    public init(reload: @escaping Reload = { reloadEngine() }) { self.reload = reload }

    /// What the page says of what the engine answered to the last save (`reloadWords`); nil when it applied it.
    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> String? { outcome.flatMap { reloadWords($0, bundle: bundle, locale: locale) } }

    /// `words` is a problem (the engine refused or did not answer), not a plain fact.
    public var isProblem: Bool { outcome?.isProblem ?? false }

    /// Asks the engine off the main thread. The returned task ends when the answer is in (or was dropped).
    @discardableResult public func ask() -> Task<Void, Never> {
        let mine = begin()
        return Task { _ = await run(mine, nil) }
    }

    /// Asks `custom` (the engine by default) off the main thread and gives back what it answered; that answer is kept unless a newer ask was made.
    public func answer(_ custom: Reload? = nil) async -> ReloadOutcome {
        await run(begin(), custom)
    }

    private func begin() -> Int {
        asks += 1
        pending = true
        return asks
    }

    private func run(_ mine: Int, _ custom: Reload?) async -> ReloadOutcome {
        let answer = await reloadOffMain(custom ?? reload)
        if mine == asks {
            outcome = answer
            pending = false
            answers += 1
        }
        return answer
    }

    /// Keeps the answer that the process which wrote the file got from the engine (`providers.json` is written by Carrier's own code, which asks the engine itself; a change of `engine.json` carries the reload with it, `EngineConfigReply`),
    /// as `ask` keeps its own: there is no ask to make, and an ask still on its way is dropped, since this one is newer.
    public func record(_ answer: ReloadOutcome) {
        asks += 1
        outcome = answer
        pending = false
        answers += 1
    }

    /// Forgets the answer and drops those on their way: what the engine said belongs to the engine that said it, and a stopped or restarted
    /// Carrier is another one.
    public func reset() {
        asks += 1
        outcome = nil
        pending = false
    }
}

/// What the page says of the answer to a save: that Carrier is stopped and reads the change when it starts, that it refused or did not answer; nil when it applied it, or the answer is on its way.
public func reloadWords(_ outcome: ReloadOutcome, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    switch outcome {
    case .nobody: Copy.engineReloadStopped(bundle: bundle, locale: locale)
    // an older Carrier that cannot reload reads the file when it starts: nothing to tell, the next Carrier applies it live
    case .applied, .unsupported: nil
    case .refused(let problem): Copy.engineReloadRefused(reason: problem.shown(bundle: bundle, locale: locale), bundle: bundle, locale: locale)
    case .noAnswer: Copy.engineReloadNoAnswer(bundle: bundle, locale: locale)
    }
}
