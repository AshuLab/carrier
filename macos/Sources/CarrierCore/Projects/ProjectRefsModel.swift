import Foundation
import Observation

/// One removal under way, or that failed: what its row shows until it is gone.
public struct RefJob: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case waiting, checking
        case removing(since: Date)
        /// Gone: the mark shows, then the row leaves.
        case done, leaving
        case failed(String)
    }

    public var phase: Phase
    /// As it was when the person asked: the row keeps saying this while it goes.
    public let ref: ProjectRef
    public let removal: RefRemoval
    /// Asked with others, which go without each one taking its time.
    public let bulk: Bool

    public var busy: Bool { if case .failed = phase { false } else { true } }
}

/// The count of a removal of several.
public struct BulkRemoval: Equatable, Sendable {
    public let scope: RefCategory?
    public let total: Int
    public var done = 0
    public var failed = 0
    public var freed = 0
    /// Above a few, no row moves on its own: the bar counts and the list changes once, at the end.
    public let quiet: Bool

    public var running: Bool { done + failed < total }
}

/// The worktrees and branches of one project's page, its summary and its screens: what is listed, what was checked, what is picked and what is being removed. It lives with
/// the host's model and not with a view, so a removal goes on, and shows, after the person goes back.
@MainActor @Observable public final class ProjectRefsModel {
    /// The most rows that move one by one.
    public static let quietAbove = 5
    public static let page = 20

    public let folder: String
    /// The listing of each screen asked, by category; the summary's under nil.
    private var replies: [String: ProjectRefsReply] = [:]
    /// What "Finished work" takes on each screen, once the host said.
    private var finishedRefs: [String: [ProjectRef]] = [:]
    private var checks: [String: ProjectRef] = [:]
    /// Checked before the last Check again: they stay on show until the host answers anew.
    @ObservationIgnored private var outdated: Set<String> = []
    public private(set) var jobs: [String: RefJob] = [:]
    public private(set) var bulk: BulkRemoval?
    /// The ids already gone that a listing on screen may still name.
    private var hidden: Set<String> = []
    /// The folders removed and when, so the figures drop them until the host measures again.
    private var gone: [String: Date] = [:]
    public private(set) var freed: [RefCategory: Int] = [:]
    public private(set) var picked: Set<String> = []
    public private(set) var checkingPicked = false
    /// Why the last listing could not be read; what was listed stays.
    public private(set) var problem: String?
    /// What Check again is doing.
    public private(set) var checkingAgain = false
    public private(set) var checkFailed = false
    public private(set) var toast: String?
    public var query = ""
    public var limit = ProjectRefsModel.page
    /// The worktrees past which the summary does not check them all: it then says only how many there are.
    private static let summaryChecks = 20

    @ObservationIgnored private let host: SessionsHost
    /// What a folder takes on disk as last measured, and when.
    @ObservationIgnored private let figure: () -> ProjectDiskFigure?
    @ObservationIgnored private let measure: () async -> Void
    @ObservationIgnored private let pause: (Duration) async -> Void
    @ObservationIgnored private var queue: [String] = []
    @ObservationIgnored private var carried = false
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var loadedScopes: Set<String> = []
    @ObservationIgnored let bundle: Bundle?
    @ObservationIgnored let locale: Locale

    public init(
        folder: String, host: SessionsHost, figure: @escaping () -> ProjectDiskFigure?, measure: @escaping () async -> Void, bundle: Bundle? = nil, locale: Locale = .current,
        pause: @escaping (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        (self.folder, self.host, self.figure, self.measure, self.bundle, self.locale, self.pause) = (folder, host, figure, measure, bundle, locale, pause)
    }

    private func key(_ scope: RefCategory?) -> String { scope?.rawValue ?? "" }

    public func reply(_ scope: RefCategory?) -> ProjectRefsReply? { replies[key(scope)] }

    /// The checked one when it is still at the commit listed, else the listed one.
    public func ref(_ listed: ProjectRef) -> ProjectRef {
        guard let checked = checks[listed.id], checked.sha == listed.sha else { return listed }
        return checked
    }

    /// The rows of a screen: what was listed, checked where it was, without what already went.
    public func rows(_ scope: RefCategory?) -> [ProjectRef] { (reply(scope)?.refs ?? []).filter { hidden.contains($0.id) == false }.map(ref) }

    public var main: ProjectRef? { (replies[""] ?? replies.values.first).map { ref($0.main) } }
    public var defaultBranch: String? { replies.values.first?.defaultBranch }

    public func finished(_ scope: RefCategory?) -> [ProjectRef]? {
        finishedRefs[key(scope)]?.filter { jobs[$0.id] == nil && hidden.contains($0.id) == false }
    }

    /// Lists a screen, then checks what it shows, then asks what Clean up would take there. False when the host did not answer for some of it.
    @discardableResult public func load(_ scope: RefCategory?, refetch: Bool = false) async -> Bool {
        loadedScopes.insert(key(scope))
        let asked = scope == nil ? "" : query
        do {
            let listed = try await host.listProjectRefs(folder, scope: scope, query: asked, limit: scope == nil ? Self.page : limit)
            // the person typed on: a later load answers
            guard asked == (scope == nil ? "" : query) else { return true }
            replies[key(scope)] = listed
            hidden.subtract(listed.refs.map(\.id).filter { jobs[$0] == nil })
            problem = nil
        } catch {
            problem = words(error)
            return false
        }
        let checked = await checkShown(scope, refetch: refetch)
        if let found = try? await host.findFinishedRefs(folder, scope: scope) {
            finishedRefs[key(scope)] = found
            for ref in found { checks[ref.id] = ref }
            outdated.subtract(found.map(\.id))
        }
        return checked
    }

    private func checkShown(_ scope: RefCategory?, refetch: Bool) async -> Bool {
        guard let listed = reply(scope) else { return true }
        // the summary shows the main clone, and counts over the worktrees when they are few enough to check them all
        let shown = scope == nil ? [listed.main] + (listed.refs.count <= Self.summaryChecks ? listed.refs : []) : listed.refs
        let wanted = shown.filter { (ref($0).check == nil || outdated.contains($0.id)) && jobs[$0.id] == nil }.map(\.id)
        return await check(wanted, refetch: refetch)
    }

    /// Checks in pages, so the first rows say what they hold while the rest are read.
    @discardableResult private func check(_ ids: [String], refetch: Bool = false) async -> Bool {
        var answered = true
        for start in stride(from: 0, to: ids.count, by: Self.page) {
            let batch = Array(ids[start..<min(start + Self.page, ids.count)])
            guard let checked = try? await host.checkProjectRefs(folder, ids: batch, refetch: refetch && start == 0) else {
                answered = false
                continue
            }
            for ref in checked { checks[ref.id] = ref }
            outdated.subtract(batch)
        }
        return answered
    }

    /// Fetches, then lists and checks again. The list and what each holds stay on show meanwhile.
    public func checkAgain(_ scope: RefCategory?) async {
        guard checkingAgain == false else { return }
        checkingAgain = true
        defer { checkingAgain = false }
        let fetched = (try? await host.fetch(folder, ifStale: false)) != nil
        outdated = Set(checks.keys)
        freed = [:]
        if bulk?.running != true { bulk = nil }
        await measure()
        let answered = await load(scope, refetch: true)
        checkFailed = answered == false || fetched == false && defaultBranch != nil
    }

    public func showMore(_ scope: RefCategory) async {
        limit += Self.page
        await load(scope)
    }

    /// The next screen keeps what is typed: "Show" under "4 matches in Epics".
    public func carryQuery() { carried = true }

    /// A screen starts with nothing picked, its first page and an empty search.
    public func enter() {
        picked = []
        limit = Self.page
        if carried == false { query = "" }
        carried = false
    }

    public func togglePick(_ id: String) { if picked.remove(id) == nil { picked.insert(id) } }
    public func clearPicked() { picked = [] }
    public func pickAll(_ scope: RefCategory) { picked.formUnion(pickableIds(scope)) }
    public func pickableIds(_ scope: RefCategory) -> [String] { (reply(scope)?.pickable ?? []).filter { jobs[$0]?.busy != true && hidden.contains($0) == false } }

    /// The question of what is picked: whatever of it was never on screen is checked first, so it can say what would be lost.
    public func askPicked() async -> RefQuestion? {
        let ids = picked.sorted()
        checkingPicked = true
        defer { checkingPicked = false }
        await check(ids.filter { checks[$0] == nil || outdated.contains($0) })
        let refs = ids.compactMap { checks[$0] }.filter(\.canPick)
        guard refs.isEmpty == false, refs.count == ids.count else {
            // one that went or could not be checked is not asked for blind
            picked.formIntersection(refs.map(\.id))
            return refs.isEmpty ? nil : refsQuestion(refs, size: size(of: refs), defaultBranch: defaultBranch, bundle: bundle, locale: locale)
        }
        return refsQuestion(refs, size: size(of: refs), defaultBranch: defaultBranch, bundle: bundle, locale: locale)
    }

    /// What a worktree's folder takes, nil when not measured.
    public func bytes(_ path: String) -> Int? { figure()?.parts[path] }

    public func size(of refs: [ProjectRef]) -> Int { refs.reduce(0) { $0 + ($1.place == .worktree ? $1.path.flatMap(bytes) ?? 0 : 0) } }

    /// The folders' bytes without the ones removed since they were measured.
    public func total(_ paths: [String]? = nil) -> Int? {
        guard let figure = figure() else { return nil }
        let measured = Date(timeIntervalSince1970: (figure.measuredAt ?? 0) / 1000)
        let wanted = paths ?? Array(figure.parts.keys)
        return wanted.reduce(0) { sum, path in
            if let at = gone[path], at > measured { return sum }
            return sum + (figure.parts[path] ?? 0)
        }
    }

    public var freedTotal: Int { freed.values.reduce(0, +) }

    /// Takes the person's answer: each removal waits its turn, as git locks the clone.
    public func remove(_ answer: RefQuestion.Answer, scope: RefCategory?, refs: [ProjectRef]? = nil) {
        let byId = Dictionary((refs ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let several = answer.removals.count > 1 || refs == nil
        let asked = answer.removals.filter { jobs[$0.id]?.busy != true }
        guard asked.isEmpty == false else { return }
        if several { bulk = BulkRemoval(scope: scope, total: asked.count, quiet: asked.count > Self.quietAbove) }
        for removal in asked {
            guard let ref = byId[removal.id] ?? checks[removal.id] else { continue }
            jobs[removal.id] = RefJob(phase: .waiting, ref: ref, removal: removal, bulk: several)
            queue.append(removal.id)
            picked.remove(removal.id)
        }
        toast = nil
        if running == nil { running = Task { await pump() } }
    }

    /// Waits for what is queued, for the tests.
    public func settled() async { await running?.value }

    private func pump() async {
        while queue.isEmpty == false {
            if bulk?.quiet == true, jobs[queue[0]]?.bulk == true {
                let batch = queue.filter { jobs[$0]?.bulk == true }
                queue.removeAll { batch.contains($0) }
                await removeMany(batch)
            } else {
                await removeOne(queue.removeFirst())
            }
        }
        running = nil
        // what a removal leaves (a branch with no folder now, origin's alone) is listed again
        await measure()
        for scope in loadedScopes { await load(RefCategory(rawValue: scope)) }
    }

    private func send(_ removals: [RefRemoval]) async -> [String: String] {
        do {
            let results = try await host.removeProjectRefs(folder, items: removals)
            return Dictionary(results.compactMap { result in result.error.map { (result.id, $0.shown(bundle: bundle, locale: locale)) } }, uniquingKeysWith: { first, _ in first })
        } catch {
            let said = words(error)
            return Dictionary(removals.map { ($0.id, said) }, uniquingKeysWith: { first, _ in first })
        }
    }

    /// The folder of a job that succeeded leaves the figures, and its bytes count as freed.
    private func count(_ job: RefJob) {
        guard job.ref.place == .worktree, let path = job.ref.path else { return }
        let size = bytes(path) ?? 0
        gone[path] = Date()
        freed[job.ref.category, default: 0] += size
        if job.bulk { bulk?.freed += size }
    }

    private func removeOne(_ id: String) async {
        guard let job = jobs[id] else { return }
        jobs[id]?.phase = .checking
        // the host checks again before it removes: this only shows what it finds now
        await check([id])
        jobs[id]?.phase = .removing(since: Date())
        if let failure = await send([job.removal])[id] {
            jobs[id]?.phase = .failed(failure)
            if job.bulk { bulk?.failed += 1 }
            return
        }
        count(job)
        jobs[id]?.phase = .done
        await pause(.milliseconds(job.bulk ? 300 : 1600))
        jobs[id]?.phase = .leaving
        await pause(.milliseconds(250))
        if job.bulk { bulk?.done += 1 }
        hidden.insert(id)
        checks[id] = nil
        jobs[id] = nil
    }

    /// Folders one by one (each takes time), branches in groups (the host deletes each group in one git command), and the list changes once, at the end.
    private func removeMany(_ ids: [String]) async {
        var went: [String] = []
        let trees = ids.filter { jobs[$0]?.ref.place == .worktree }
        for id in trees {
            guard let job = jobs[id] else { continue }
            jobs[id]?.phase = .removing(since: Date())
            if let failure = await send([job.removal])[id] {
                jobs[id]?.phase = .failed(failure)
                bulk?.failed += 1
            } else {
                count(job)
                jobs[id]?.phase = .done
                bulk?.done += 1
                went.append(id)
            }
        }
        let branches = ids.filter { trees.contains($0) == false }
        for start in stride(from: 0, to: branches.count, by: 40) {
            let group = branches[start..<min(start + 40, branches.count)].compactMap { jobs[$0] }
            let failures = await send(group.map(\.removal))
            for job in group {
                if let failure = failures[job.ref.id] {
                    jobs[job.ref.id]?.phase = .failed(failure)
                    bulk?.failed += 1
                } else {
                    bulk?.done += 1
                    went.append(job.ref.id)
                }
            }
        }
        for id in went {
            hidden.insert(id)
            checks[id] = nil
            jobs[id] = nil
        }
        if let bulk { toast = report(bulk) }
    }

    /// "N removed, X freed · M could not be removed, marked above".
    public func report(_ bulk: BulkRemoval) -> String {
        var words = Copy.projectsRefsReport(count: bulk.done, bundle: bundle, locale: locale)
        if bulk.freed > 0 { words = Copy.projectsRefsReportFreed(report: words, size: formatDiskSize(bulk.freed), bundle: bundle, locale: locale) }
        return bulk.failed > 0 ? Copy.projectsRefsReportFailed(report: words, count: bulk.failed, bundle: bundle, locale: locale) : words
    }

    public func dismissToast() { toast = nil }

    private func words(_ error: Error) -> String {
        if case ControlError.remote(let refusal) = error { return refusal.shown(bundle: bundle, locale: locale) }
        return Copy.projectsHostNoAnswer(bundle: bundle, locale: locale)
    }
}
