import Foundation
import Observation

/// The Fleet of one host as the app reads it: what its engine says now, what it said last (kept on disk), and what is read of the epic on screen.
@MainActor @Observable public final class HostFleet: Identifiable {
    public nonisolated let id: String
    public let connection: HostConnection
    public private(set) var state: ConnectionState?
    /// What is read of its epics while one is open.
    public let epics: EpicStore
    private var keeper: SnapshotKeeper
    @ObservationIgnored private var listening: Task<Void, Never>?
    @ObservationIgnored private var askedSetUp = false
    /// It said something since it was last listened to.
    @ObservationIgnored private var heard = false
    /// How far its clock is ahead of this device's, in milliseconds: what is compared with its times is told in them.
    @ObservationIgnored private var ahead = 0
    /// How long what it said before a pause passes for what it says now.
    @ObservationIgnored var patience: Duration = .seconds(5)
    @ObservationIgnored private var doubting: Task<Void, Never>?
    /// What is on screen of its epics.
    @ObservationIgnored private var focus: EpicFocus?
    /// The page that shows it: one that leaves does not stop what the next one reads.
    @ObservationIgnored private var reader: UUID?
    /// Told when it heard something new.
    @ObservationIgnored var onHear: () -> Void = {}
    @ObservationIgnored private let configs: EngineConfigStore

    @ObservationIgnored private let answers: EpicAnswers

    init(connection: HostConnection, file: URL?, configs: EngineConfigStore, answers: EpicAnswers) {
        id = connection.id
        self.connection = connection
        (self.configs, self.answers) = (configs, answers)
        epics = EpicStore(host: connection.id)
        keeper = SnapshotKeeper(file: file, of: connection.id)
    }

    /// What the joined list is made of.
    public var value: FleetHost {
        FleetHost(
            id: id, name: connection.name, icon: connection.icon, standing: ServerStanding(of: connection), state: state, kept: keeper.kept,
            setUp: configs.configKnown(host: id), ahead: ahead)
    }

    /// The epics with an agent at work, for the side menu.
    public var running: Int { if case .running(let snapshot)? = state { snapshot.runningEpics } else { 0 } }

    func start() {
        guard listening == nil else { return }
        heard = false
        if case .running? = state { doubt() }
        let states = connection.engine.states()
        listening = Task { [weak self] in
            for await state in states { self?.hear(state) }
        }
        read()
    }

    /// Back from the background: with no word from it soon, what it said before is old, and nothing is offered on it.
    private func doubt() {
        doubting = Task { [weak self, patience] in
            try? await Task.sleep(for: patience)
            guard let self, Task.isCancelled == false, heard == false else { return }
            state = .unreachable
            onHear()
        }
    }

    /// The time its clock says.
    var now: Int { Date().epochMilliseconds + ahead }

    /// Reads the epic a page shows, its sessions and the transcript that is open, until that page or the next one says otherwise.
    public func show(_ focus: EpicFocus, by page: UUID) {
        reader = page
        read(focus)
    }

    public func hide(by page: UUID) {
        guard reader == page else { return }
        reader = nil
        read(nil)
    }

    private func read(_ focus: EpicFocus?) {
        guard focus != self.focus else { return }
        self.focus = focus
        epics.poller.show(focus)
        read()
    }

    /// Whose bots the epics' agents are, from the host's settings file.
    public func roles() async -> RoleIdentities {
        _ = await configs.refresh(host: id, client: connection.client)
        return RoleIdentities(config: configs.file(host: id))
    }

    private func read() {
        let (engine, poller) = (connection.engine, epics.poller!)
        poller.onShow = { engine.wakeTick() }
        engine.setTick(focus == nil || listening == nil ? nil : { try poller.poll($0) })
    }

    func stop() {
        connection.engine.setTick(nil)
        listening?.cancel()
        listening = nil
        doubting?.cancel()
    }

    func hear(_ new: ConnectionState) {
        defer { onHear() }
        heard = true
        if state != new { state = new }
        switch new {
        case .running(let snapshot):
            keeper.hear(new)
            ahead = snapshot.now - Date().epochMilliseconds
            epics.settleResuming(snapshot)
            answers.settle(snapshot, host: id) { [epics] in epics.data[$0]?.epic }
            askedSetUp = false
        case .stopped where keeper.kept == nil && askedSetUp == false:
            // nothing ever ran there as far as this device knows: its file says whether Fleet is set up at all
            askedSetUp = true
            Task { [weak self, configs, id, client = connection.client] in
                _ = await configs.refresh(host: id, client: client)
                // not told: asked again at the next try of its engine
                if configs.configKnown(host: id) == nil { self?.askedSetUp = false }
            }
        case .stopped, .unreachable, .incompatible: break
        }
    }

    /// Sends `command` to its engine and reads it again; what to tell the person when it did not get there or was refused, nil when it was done.
    public func send(_ command: Command) async -> String? {
        let (address, name) = (connection.engineAddress, connection.name)
        let failure: String? = await apart {
            do {
                try CarrierCore.send(command, to: address)
                return nil
            } catch ControlError.remote(let refusal) {
                return Copy.phoneFleetRefused(name: name, reason: refusal.shown())
            } catch {
                return Copy.phoneFleetFailed(name: name)
            }
        }
        connection.engine.refresh()
        return failure
    }

    /// Starts a stopped epic again, on another account with `move`.
    public func resume(_ epic: EpicRef, move: QuotaMove? = nil) async {
        epics.startResuming(epic)
        let result = await ask { resumeEpic(at: $0, repo: epic.repo, issue: epic.issue, move: move) }
        epics.answeredResume(epic, refusal: resumeFailureWords(result, host: connection.name), at: now)
    }

    /// Does what the person chose for an epic with no quota.
    public func goOn(_ epic: EpicRef, _ action: QuotaPiece.Choice.Action) async {
        epics.startResuming(epic)
        switch action {
        case .wait:
            let result = await ask { waitForQuota(at: $0, repo: epic.repo, issue: epic.issue) }
            epics.answeredWait(epic, refusal: quotaFailureWords(result, waiting: true, host: connection.name))
        case .move(let move):
            let result = await ask { moveQuota(at: $0, repo: epic.repo, issue: epic.issue, move: move) }
            epics.answeredResume(epic, refusal: quotaFailureWords(result, waiting: false, host: connection.name), at: now)
        }
    }

    /// Sends what the box holds; nothing goes when it cannot.
    public func answer(_ epic: EpicRef, _ box: AnswerBox, to piece: AnswerPiece, of answers: EpicAnswers) async {
        guard let answer = answers.begin(box, piece: piece, at: now) else { return }
        let result = await ask { resumeEpic(at: $0, repo: epic.repo, issue: epic.issue, answer: answer) }
        answers.finished(epic, box, piece: piece, result: result, host: connection.name)
    }

    /// Waits for an engine out of the way of the other tasks: on a thread of theirs it would hold the very ones that bring the answer of a remote host.
    private func apart<Value: Sendable>(_ work: @escaping @Sendable () -> Value) async -> Value {
        await withCheckedContinuation { done in DispatchQueue.global().async { done.resume(returning: work()) } }
    }

    /// The engine answers when the epic has started, which may take it half a minute.
    private func ask(_ request: @escaping @Sendable (ServiceAddress) -> ResumeResult) async -> ResumeResult {
        let address = connection.engineAddress
        let result = await apart { request(address) }
        connection.engine.refresh()
        return result
    }
}

/// The Fleet of every host the person added: one `HostFleet` for each connection the app shows, started and stopped with the scene.
@MainActor @Observable public final class HostsFleet {
    public private(set) var hosts: [HostFleet] = []
    /// The epics that wait for the person and can be answered now: kept apart, so what shows only the number is not drawn again at each read.
    public private(set) var waiting = 0
    /// The epic whose page is on screen.
    public var viewing: EpicRef?
    @ObservationIgnored private let connections: HostConnections
    /// Where what each host last said is kept, a file for each; nil keeps it in memory.
    @ObservationIgnored private let folder: URL?
    @ObservationIgnored private let configs: EngineConfigStore
    @ObservationIgnored private var started = false
    @ObservationIgnored private var watched = false

    /// What is being written for the epics of every host.
    public let answers: EpicAnswers

    /// `defaults` keeps the answers being written.
    public init(connections: HostConnections, folder: URL?, defaults: UserDefaults = .standard, configs: EngineConfigStore? = nil) {
        answers = EpicAnswers(
            defaults: defaults, carrierFolder: carrierFolder(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory()),
            host: { [connections] epic in connections.connection(for: epic.host)?.client }
        )
        (self.connections, self.folder, self.configs) = (connections, folder, configs ?? .shared)
    }

    /// Takes the hosts the app shows now: a new one starts, and one that went ends with what was kept of it.
    public func sync() {
        let next = connections.shown.map { connection in
            hosts.first { $0.connection === connection }
                ?? HostFleet(connection: connection, file: folder?.appendingPathComponent("\(connection.id).json"), configs: configs, answers: answers)
        }
        hosts.filter { host in next.contains { $0 === host } == false }.forEach { $0.stop() }
        if next.map(\.id) != hosts.map(\.id) { hosts = next }
        hosts.forEach { $0.onHear = { [weak self] in self?.count() } }
        if started { hosts.forEach { $0.start() } }
        hosts.forEach { $0.connection.engine.watch(watched) }
        count()
        forgetGone()
    }

    private func count() {
        let now = list().waiting
        if waiting != now { waiting = now }
    }

    private func forgetGone() {
        answers.keep(hosts: Set(connections.connections.map(\.id)))
        guard let folder, let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        let known = Set(connections.connections.map { "\($0.id).json" })
        for file in files where file.pathExtension == "json" && known.contains(file.lastPathComponent) == false { try? FileManager.default.removeItem(at: file) }
    }

    /// The scene is on screen, or went to the background: nothing is read there.
    public func foreground(_ active: Bool) {
        started = active
        hosts.forEach { active ? $0.start() : $0.stop() }
    }

    /// Whether a page of Fleet is on screen; while none is, the hosts are read less.
    public func watch(_ watched: Bool) {
        self.watched = watched
        hosts.forEach { $0.connection.engine.watch(watched) }
    }

    public func host(_ id: String) -> HostFleet? { hosts.first { $0.id == id } }

    public func list(only: String? = nil, now: Date = Date()) -> FleetList { FleetList(hosts.map(\.value), only: only, now: now) }

    /// How Fleet goes on each host that has it.
    public var rows: [FleetHostRow] { hosts.map(\.value).filter(\.hasFleet).map { FleetHostRow($0) } }

    /// Asks every host that runs Fleet to look at GitHub now, and gives back why each one that did not.
    @discardableResult public func checkNow() async -> [String] {
        let running = hosts.filter { $0.value.mode == .running }
        return await withTaskGroup(of: String?.self) { group in
            for host in running { group.addTask { await host.send(.checkNow) } }
            var missed: [String] = []
            for await why in group { if let why { missed.append(why) } }
            return missed
        }
    }
}
