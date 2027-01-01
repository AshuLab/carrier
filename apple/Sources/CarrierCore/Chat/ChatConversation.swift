import Foundation
import Observation

// An open session's conversation (docs/specs/sessions-in-the-app.md, "The conversation"): the model that polls by cursor and keeps the feed current.
// The events of the host's `events` reply are `ChatEvent.swift` and `ChatEventsReply.swift`, the feed of rows they make (a pure function) `FeedRow.swift`
// and `ChatFeed.swift`; the model's rounds, actions and sends are `ConversationModel+{Round,Actions,Delivery}.swift`.

/// The conversation of one open session: polls `events` by cursor while `run()` is running (the view runs it in a task that ends
/// when the person leaves the session), in pages of at most `ConversationModel.page`, and keeps the feed.
@MainActor @Observable public final class ConversationModel {
    public static let page = 200
    /// How many events the first read of a session the app holds nothing of asks for (its tail), and how many a read for older ones does.
    static let tail = 200
    /// How many events a read of older ones takes from the cache, where a page costs only what it decodes.
    static let olderCached = 400
    /// How many of the newest events a conversation draws from the cache before the host has answered.
    static let cached = 400

    /// The session, by host and id (docs/adr/server/0077): what its memory is kept under.
    public let key: SessionKey
    /// The id the host knows it by, for what is asked of the host.
    public var sessionId: String { key.id }
    public internal(set) var rows: [FeedRow] = []
    /// The message being written: its text is here and its row in `rows` holds none, so a streamed update wakes the row that draws it and not whoever reads the rows.
    public let streamed = StreamedMessage()
    /// What each row keeps for itself, by the id of the row; made when a row first asks.
    @ObservationIgnored var rowStates: [String: FeedRowState] = [:]
    /// Whether there is something to draw: the cache's events, else the host's first answer; until then the view is loading, not empty.
    public internal(set) var loaded = false
    /// Whether the host has answered once; `loaded` can come before, from the cache. A view that shows the cache's state says it is catching up until this holds.
    public internal(set) var answered = false
    /// The host says the session does not exist: it was deleted from another device. The conversation stops reading it, and what it holds stays as the last state.
    public internal(set) var gone = false

    /// Whether the session has events older than the first one held (the cache's, or the host's): scrolling up reads them (`loadOlder`).
    public internal(set) var hasOlder = false
    /// Whether older events are being read, and whether the last read of them failed: what the row at the top of the feed says.
    public internal(set) var readingOlder = false
    public internal(set) var olderFailed = false
    /// The rows the person flipped from how the tools show, by id, and where they left the feed: here so they are as they were when the session is opened again.
    public var flipped: Set<String> = []
    @ObservationIgnored public var place: FeedPlace?
    /// The session's file in the cache and the database it belongs to; nil with no cache folder, or before the cache has anything of it.
    @ObservationIgnored var cache: (store: SessionCache, dbId: String)?
    @ObservationIgnored let cacheRoot: URL?
    /// Whether the cache was read at opening, and whether the cache's first event is the first of the transcript (the host said there is nothing older).
    @ObservationIgnored var opened = false
    @ObservationIgnored var atStart = false
    var answeringApprovals: Set<String> = []
    @ObservationIgnored var holds = ActionHolds()
    /// Why the last poll failed, nil when it worked; the polling goes on, as the host may come back.
    public internal(set) var failure: String?
    /// The last poll failed because the server cannot be talked to (`isConnectionFailure`).
    public internal(set) var unreachable = false
    /// The `after` of the next request.
    public internal(set) var cursor = 0
    /// When each message, cut and notice happened (ms since the epoch), by the id of its row; the message in progress has none yet.
    public internal(set) var times: [String: Int] = [:]
    /// When the turn that goes on began (ms since the epoch); nil while none is recorded.
    public internal(set) var turnStart: Int?
    /// Called when a turn fails with a quota error (the Usage page's quotas are then out of date).
    @ObservationIgnored public var onQuotaError: (@MainActor () -> Void)?
    /// What is typed in the box; kept in `memory` as it changes, so it is still there when the person comes back to the session.
    public var draft = "" { didSet { if draft != oldValue { draftChanged() } } }
    @ObservationIgnored var draftSyncTask: Task<Void, Never>?
    @ObservationIgnored var hydratingDraft = false
    @ObservationIgnored var draftDirty = false
    public internal(set) var busy = false
    /// Whether the session works at all, subagents running in the background included: a subagent keeps showing as running, and the poll stays fast, while no turn is open.
    public internal(set) var working = false
    /// The message typed while the agent answered: one at a time, sent when the turn ends.
    public internal(set) var queued: String? { didSet { if queued != oldValue { keepUnsent() } } }
    /// In a voice call, the sentence the person talked over and what they said then: it goes only with those words, also when they wait in the queue.
    @ObservationIgnored var unheard: (sentence: String, said: String)?
    /// The files dropped on the box, which go with the next message; kept like the draft.
    public var files: [AttachedFile] = [] { didSet { if files != oldValue { keepUnsent() } } }
    /// Sends the files of the box to the session's host as they are dropped.
    @ObservationIgnored public lazy var uploads = AttachmentUploads(box: self, carrierFolder: carrierFolder(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory())) { [weak self] in try? self?.owner() }
    /// What was picked from the `@` list, which the draft or the queued message names (the host's own sessions and agents).
    public var picked: [MessageReference] = [] { didSet { if picked != oldValue { keepUnsent() } } }
    public var answerDrafts: [String: ApprovalAnswer] = [:] { didSet { if answerDrafts != oldValue { saveUnsent() } } }
    /// The chips a file explorer put in the box (`attach(chip:)`): the box draws the ones its text still holds as pills. Not kept with the draft, so a restored one is plain text.
    public internal(set) var lineChips: [String] = []
    /// What the next message replies to (a selection or a message of the feed): a line in the box, sent as `> ` lines at the start of the message (`replyMessage`). Not kept with the draft.
    public var quote: String?
    /// Counts the sends the person asked for (Enter, the button): the view takes the feed to its end, wherever it was, so the message is seen going.
    public internal(set) var submits = 0
    /// Counts the clicks on a quote that found its source, and the row it is in: the view scrolls there.
    public internal(set) var jumps = 0
    public internal(set) var jumpRow: String?
    /// The task that lights up the words of the last quote clicked: a newer click takes its place.
    @ObservationIgnored var flashing: Task<Void, Never>?
    /// What the messages and notices name, by the id of their row.
    public internal(set) var mentions: [String: RowMention] = [:]
    /// The tags of the message sent last, which its row shows until the host's event brings them (the row of a switch's message is renamed meanwhile).
    public internal(set) var sentTags: [MessageReference] = []
    /// The agents the session could switch to, and whether a switch is under way. The panel of the message box lists the agents and changes one with `switchAgent`.
    public internal(set) var switchTargets: [AgentChoice] = []
    public internal(set) var switching = false
    /// Where the turns of the session can be forked (`forkPoints`) and whether a fork is being asked.
    public internal(set) var forkPoints: [String: Int] = [:]
    @ObservationIgnored var forking = false
    /// Told the id of the session a fork made, for the app to open it.
    @ObservationIgnored public var onForked: (@MainActor (String) -> Void)?
    /// Whether Fork can be pressed now: only while the session is idle and not being prepared or switched.
    public var canFork: Bool { busy == false && working == false && switching == false && preparation == nil }
    /// The agent the person picked in the panel: the session changes to it when the next message is sent (`deliver`), not when it is picked, so
    /// choosing and changing one's mind costs nothing and the handoff goes out with the message it is for. nil is the session's own.
    public internal(set) var pendingAgent: String?
    /// What the picked agent offers (models, reasoning, access), from what the app kept of it and then from the host's answer: the panel lists it while the
    /// agent is only picked, and `pendingOptions` are the values chosen in it, applied right after the switch. Both are empty with no agent picked.
    public internal(set) var pendingOffer: [ChatOption] = []
    /// Whether the host is still being asked what the picked agent offers, and why it did not say when it failed.
    public internal(set) var pendingOfferLoading = false
    public internal(set) var pendingOfferRefusal: String?
    public internal(set) var pendingOptions: [String: String] = [:]
    @ObservationIgnored var pendingRefresh: Task<Void, Never>?
    /// The message just sent and the switch it may go with, shown in the feed from Enter, before the host has answered: the person's message at once and,
    /// above it where the divider will be, the divider with a spinner in place of its arrow. Once the host records them they take these rows' places (`feed`).
    public internal(set) var outgoing: Outgoing?
    /// The session's agent, as the summary of the host's `events` names it (its list, for a host that does not say); what the app saw last until the first answer, empty for a session that was never seen.
    public internal(set) var agent = "" { didSet { if pendingAgent == agent { pendingAgent = nil } } }
    /// Whether the session's agent process runs; a session that is not live shows the closed notice and resumes when a message is sent.
    public internal(set) var live = true
    /// Whether the session is asleep: closed, and not on its way to another state (being archived, prepared or woken by a send). Only then the
    /// closed notice shows. It holds at once the first time the session is read; after that a session has to stay closed for a second, as
    /// archiving closes it a moment before the host says it is archived.
    public internal(set) var asleep = false
    /// Whether a send is waking the session.
    public internal(set) var waking = false
    /// Whether the session is idle and the folder it works from is gone (its project was deleted from disk): a notice shows and a send is refused. A worktree
    /// session is judged by its base folder, since a cleaned worktree's own folder is brought back by the next message.
    public internal(set) var folderGone = false
    /// The events the feed was made from, added up over every change: the newest stretch and what was sealed, so a test tells a feed made again from all the events
    /// from one made again from the newest stretch, as `Transcript.work` does for an epic.
    @ObservationIgnored var feedWork = 0
    /// The feed of the events before the newest cut, made once (`ConversationModel+Feed.swift`), and how many events it holds; `feedEpoch` changes when what a change in progress
    /// was made from is no longer what the model holds, and `making` is the last change asked for.
    @ObservationIgnored var sealed = FeedPiece()
    @ObservationIgnored var sealedCount = 0
    @ObservationIgnored var feedEpoch = 0
    @ObservationIgnored var making: Task<Void, Never>?
    /// Every subagent the events show, for `subagents` to pick the open view's from.
    @ObservationIgnored var launched: [Launched] = []
    @ObservationIgnored var closedSince: Date?
    @ObservationIgnored let folderExists: (String) -> Bool
    @ObservationIgnored public internal(set) var baseFolder: String?
    /// The folder the session's agent runs in, where the files it names are (a worktree's own); nil until the host says.
    public internal(set) var folder: String?
    @ObservationIgnored var known = true
    @ObservationIgnored var preparingSession = false
    /// A worktree folder that comes back for a session that exists: the host reports the preparation as running while its actions run, though the session is not `preparing`.
    @ObservationIgnored var restoring = false
    static let settle: TimeInterval = 1
    /// Whether the session is in the archive: its transcript is read only and the box gives way to a notice with Resume.
    public internal(set) var archived = false
    /// The session that started this one when it is a provider run: it takes no message from the person, so the box gives way to a read-only note with a way back to that session.
    public internal(set) var parentId: String?
    /// The host's title for the session: for a provider run the first line of its task, which the window's header says.
    public internal(set) var hostTitle: String?
    /// Whether the person can talk to this session: a provider run takes nothing from them (its parent agent sends, retries and stops it), so every path that sends or interrupts asks it.
    public var takesMessages: Bool { parentId == nil }
    /// What the agent waits for after its turn ended, from the summary of the host's `events`: the header's Subagents and Processes buttons say it.
    public internal(set) var background: [BackgroundTask] = []
    /// The processes the open view launched, for the header's Processes button (the main agent's in the conversation, a subagent's in its view): the ones that run,
    /// from the session's tasks, and the ones that ended, from the `process` events, less what Clear hid; nil when there is none.
    public var processesCard: ProcessesCard? {
        guard scopeKnown else { return nil }
        return ProcessesCard(background, ended: ended, scope: scopeTask, subagents: subagentTasks, cleared: cleared)
    }
    /// Whose things the view lists: the main agent's (nil) in the conversation, the `taskId` of the subagent while its view is open.
    var scopeTask: String? { openCall == nil ? nil : openSubagent?.header.taskId }
    /// False while a subagent's view is open and has no `taskId` yet: nothing was launched by it.
    var scopeKnown: Bool { openCall == nil || openSubagent?.header.taskId != nil }
    /// What the events say, for the lists above, rebuilt with the feed: the processes that ended, and every subagent's `taskId`.
    public internal(set) var ended: [EndedProcess] = []
    var subagentTasks: Set<String> = []
    /// The ids Clear hid (finished subagents by their call, ended processes by their task) in this conversation and the ones its host keeps.
    public internal(set) var cleared: Set<String> = []
    /// What ended in the whole session, as the host said it, and the revision it was read at (`readEndedWork`).
    @ObservationIgnored var endedWork: (events: [ChatEvent], revision: Int?) = ([], nil)
    /// The message whose send or resume the host refused, for the banner's Try again; nil with no refusal or when it was not a send.
    public internal(set) var refusedText: String?
    /// Those words are the person's, not the app's own ("Continue", an answer handed back).
    @ObservationIgnored var refusedTyped = true
    public internal(set) var refusal: Refusal?
    /// The sessions and runs whose answer the row's button sent to this chat, which the host has not stored yet as a message of the person (`readAnswer`).
    public internal(set) var answersAsked: Set<String> = []
    /// What the provider offers and the values it runs with, as the last `events` reply said: the pill follows this, never a request.
    public internal(set) var options: [ChatOption] = []
    /// Why the last change of an option was refused, said in the panel; nil when it worked.
    public internal(set) var optionRefusal: String?
    /// What the provider lets the person invoke in this session, as the last `events` reply said; empty for a closed session.
    public internal(set) var commands: [ChatCommand] = []
    /// What a closed session could invoke the last time it was seen running, kept like `remembered`.
    public internal(set) var rememberedCommands: [ChatCommand] = []
    /// The agent last written to `memory`, so a poll writes it only when it changed: a write to the defaults wakes every observer of them.
    @ObservationIgnored var savedAgent = ""
    /// What the box lists to invoke: the running agent's, else what it listed when it last ran; that too until the first answer, so the box
    /// does not fill in after the view appears.
    public var shownCommands: [ChatCommand] { commands.isEmpty ? rememberedCommands : commands }
    /// What a closed session offered the last time it was seen running, kept between runs of the app.
    public internal(set) var remembered: [ChatOption] = []
    /// The values chosen while the session is closed: the host cannot change them until its agent runs, so they wait and are applied
    /// when a message wakes the session.
    public internal(set) var wakeOptions: [String: String] = [:]
    /// What the box lists: what the provider offers while the agent runs, else what it offered last with the choices made since; that too
    /// until the first answer, so the selects are there from the first frame of a session the app has seen.
    public var shownOptions: [ChatOption] {
        // the picked agent has not taken over: the panel lists what it offers, with what was chosen in it
        if pendingAgent != nil { return Self.choosing(pendingOptions, in: pendingOffer) }
        if options.isEmpty == false { return options }
        return Self.choosing(wakeOptions, in: remembered)
    }

    private static func choosing(_ chosen: [String: String], in options: [ChatOption]) -> [ChatOption] {
        options.map { option in
            guard let value = chosen[option.id] else { return option }
            return ChatOption(id: option.id, label: option.label, values: option.values, current: value)
        }
    }
    /// The groups of the preparation steps the session's `step` events make: the preparation it started with (a fork's, or the first), kept folded after the agent answers, and
    /// each restore of its worktree (`preparationGroups`). The one the host is preparing now is `live`.
    public internal(set) var groups: [PreparationGroup] = []
    /// The steps of the group on screen: the one being prepared, else the session's first; they stay after the agent answers.
    public var steps: [StepRow] { (groups.first(where: \.live) ?? groups.first)?.steps ?? [] }
    /// Whether a group is being prepared now, which stands where the "thinking" row would: a session that is not being prepared keeps its steps and still thinks between a message and the agent's first step.
    public var preparing: Bool { groups.contains(where: \.live) }
    /// What the person sent as the first message of the session the draft opened, shown until the host's own record of it arrives (a failed
    /// step before the message leaves none) so the text is never lost.
    public internal(set) var firstMessage: String?
    /// The subagent view open over the conversation, rebuilt with the feed; nil with none open.
    public internal(set) var openSubagent: SubagentWork?
    /// The session's subagent launches and button state, rebuilt with the feed.
    public internal(set) var subagents: SubagentsList = .empty
    @ObservationIgnored public internal(set) var openCall: String? // the subagent view open now (nil: the conversation); a screen that opened one gives it back only if it is still the open one
    /// Whether the agents the session could switch to were asked: once, after the first round that worked.
    @ObservationIgnored var switchTargetsAsked = false
    /// Whether the session's host advertises `steer: true` in its offers; nil until offers have been read.
    public internal(set) var hostSteers: Bool?
    @ObservationIgnored var offersAsked = false
    /// Whether the session's host can steer an active turn: what its offers say when known, or true before offers have been read
    /// (an older host that does not know `steer` then refuses with `request.invalid` and the message queues).
    public var canSteerHost: Bool {
        // read first and always, so a view is drawn again when a round reads other offers: the ones held are not observed
        let read = hostSteers
        return (try? owner().heldOffers)?.steers ?? read ?? true
    }
    /// Whether a message can go into the turn now: not while the session is being prepared, when no agent has answered yet and the message waits for the turn's end.
    var canSteerTurn: Bool { canSteerHost && preparation == nil }
    /// Counts the sends, so a poll that began before one does not tell the model the agent is idle when it is not.
    @ObservationIgnored var sends = 0

    /// Finds the host that owns the session, by its key, at each call: the conversation talks only to that host.
    @ObservationIgnored private let hosts: SessionHosts
    /// What each agent offers, kept by the app: the panel lists the picked agent's from it.
    @ObservationIgnored let offers: AgentOfferStore
    /// Replaces the wait between two rounds (the tests'); without it the model waits in `nap`, which a change of who looks and a send cut short.
    @ObservationIgnored let sleep: ((Duration) async throws -> Void)?
    @ObservationIgnored let nap = PollNap()
    /// The wait between two reads of a host that pushes (`PollPace.safetySeconds`, for whether someone can see the window): the tests bring their own.
    @ObservationIgnored let safety: (Bool) -> TimeInterval
    /// Whether the host pushes this session's changes (its `liveEvents` stream is open): the model then reads when one is announced, and otherwise only on the slow safety wait.
    @ObservationIgnored var pushed = false
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored let viewing: Viewing
    /// The rounds in a row that failed, for the wait to grow while the host does not answer.
    @ObservationIgnored var failures = 0
    @ObservationIgnored let log: (String) -> Void
    @ObservationIgnored let memory: OptionsMemory
    @ObservationIgnored var events: [ChatEvent] = []
    @ObservationIgnored var streaming = ""
    /// How the session's preparation stands: `failed` offers Try again, `running` offers Cancel; nil once the agent answered.
    public internal(set) var preparation: SessionRecord.Preparation?
    /// What the host refused when the person asked to try the preparation again or to cancel it, in words.
    public internal(set) var preparationRefusal: String?
    @ObservationIgnored var progress: String?
    /// The approvals the host still waits for, from the last reply.
    @ObservationIgnored var pending: Set<String> = []
    /// The person's last message, which Try again sends again.
    @ObservationIgnored var lastUserText: String?

    public init(
        hosts: @escaping SessionHosts, key: SessionKey, sleep: ((Duration) async throws -> Void)? = nil, safety: @escaping (Bool) -> TimeInterval = { PollPace.safetySeconds(looking: $0) },
        log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) },
        memory: OptionsMemory = .none, viewing: Viewing? = nil, folderExists: @escaping (String) -> Bool = projectFolderExists,
        offers: AgentOfferStore? = nil, cacheRoot: URL? = nil
    ) {
        self.cacheRoot = cacheRoot
        self.offers = offers ?? AgentOfferStore()
        self.folderExists = folderExists
        self.hosts = hosts
        self.key = key
        self.sleep = sleep
        self.safety = safety
        self.viewing = viewing ?? .shared
        self.log = log
        self.memory = memory
        remembered = memory.load(key)
        rememberedCommands = memory.loadCommands(key)
        agent = memory.loadAgent(key)
        savedAgent = agent
        draft = memory.loadDraft(key)
        let kept = memory.loadUnsent(key)
        // an upload that was running when the box was left is not running any more
        files = kept.files.map { file in
            var file = file
            if file.uploading != nil { (file.uploading, file.problem) = (nil, .notUploaded) }
            return file
        }
        picked = kept.references
        queued = kept.queued
        answerDrafts = kept.answerDrafts
        hostSteers = hosts(key)?.heldOffers?.steers
    }

    func owner() throws -> SessionsHost { guard let host = hosts(key) else { throw ControlError.closed }; return host }

    /// Reads until the task is cancelled or `sleep` throws. The host pushes (`liveEvents`): it is read when it announces new events and on the slow safety wait only; the subscription is what keeps the session awake there.
    /// Until the subscription holds (the first rounds, a host that dropped or did not answer) these `events` are what keeps the session awake in the host, which closes an idle one that no request names for ten minutes:
    /// the wait is then as often as who is looking and what the agent is doing call for, and must stay well under half of that.
    public func run() async {
        running = true
        runs += 1
        let mine = runs
        defer {
            flushDraft()
            if mine == runs { stopped() } else { nap.wake() }
        }
        watchViewing()
        repeat {
            await poll()
            await follow()
            if gone { return }
        } while await rest()
    }

    private func stopped() {
        running = false
        following?.cancel()
        following = nil
        pushed = false
    }

    /// After a round that worked, asks the host to push this session's events when it is not followed yet: only a host that answered, so that a host that is down costs no wait here, and again at each round
    /// while it is not (the connection may have dropped and the subscription with it).
    private func follow() async {
        guard pushed == false, failures == 0, loaded, Task.isCancelled == false, let host = try? owner(), let cursors = await host.liveEvents(of: sessionId) else { return }
        pushed = true
        following = Task { [weak self] in
            for await _ in cursors { self?.announced() }
            self?.pushed = false
        }
    }

    /// The host says the session changed: a read now, when someone can see it (a window nobody sees reads when it shows again). Whatever the cursor says: a notice may repeat the cursor it
    /// had (the streaming text, the state and the approvals are shown by `events` but are not events), so every notice is a read, and those that come during one make one more after it.
    private func announced() {
        guard viewing.state.canBeSeen else { return }
        nap.wake()
    }

    @ObservationIgnored var running = false
    /// The runs begun: the one a closed view leaves behind does not stop what the next view's began.
    @ObservationIgnored private var runs = 0

    /// A change of who is looking (the window shows, hides, the Mac sleeps) cuts the wait short, so the model asks at the new pace at once.
    private func watchViewing() {
        guard running else { return }
        withObservationTracking {
            _ = viewing.state
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.running else { return }
                self.nap.wake()
                self.watchViewing()
            }
        }
    }

    /// Whether a round is under way, and whether another was asked for meanwhile.
    @ObservationIgnored var polling = false
    @ObservationIgnored var again = false

    /// One round: reads pages until one is not full, then rebuilds the feed when something changed. A round asked for while one is under
    /// way (an action's, or the one `deliver` asks from inside a round) is not a second reader of the same cursor: the one under way goes
    /// round once more when it ends.
    public func poll() async {
        guard polling == false else {
            again = true
            return
        }
        polling = true
        defer { polling = false }
        repeat {
            again = false
            // a round goes on when its view leaves: the model may be kept for the next one, and a cut round would read there as a host that failed
            await Task { await round() }.value
            await deliverQueued()
        } while again
    }
}
