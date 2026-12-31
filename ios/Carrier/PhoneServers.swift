import CarrierCore
import Foundation
import Observation

/// The app's servers and its connections to them: the servers the person added, kept in the app's own Application Support with each token in the Keychain, or, with `--fixture`, the fake servers of `Fixtures/hosts.json` and nothing on disk.
/// With `--fixture-empty` the fake servers run but the app starts with none added, so the onboarding can be walked: the person adds them from `script.chips`.
/// There is no This Mac on the phone: the connections are the servers and nothing else. Every screen reads `connections`; none of them knows what brings a change.
@MainActor @Observable final class PhoneServers {
    /// Launched with `--fixture`: the servers are fake ones on loopback, with no Keychain and no file.
    let fixtureMode = CommandLine.arguments.contains("--fixture")
    let connections = HostConnections.shared
    /// The Fleet of those servers; in fixture mode nothing of it is kept.
    let fleet: HostsFleet
    /// What fixture mode lets a person or a script do in the onboarding, where the Simulator has no camera.
    let script: FixtureScript
    /// What the person keeps of the Sessions list (the sort, the servers folded and hidden): the device's preferences, or in fixture mode a store that starts empty at each launch.
    let sidebarStore: SidebarStore
    @ObservationIgnored private var fixtureHosts: FixtureHosts?
    /// Keeps the session cache with the servers and their lists (ADR 0094); none when the app has no cache folder (`SessionCache.appRoot`).
    let cacheKeeper = SessionCacheKeeper.app
    /// None in fixture mode but with `--fixture-share`, which tells the share sheet of the fake servers.
    @ObservationIgnored private var shareKeeper: ShareKeeper?

    /// Fixture mode's `--fixture-chat-down`.
    func stopFixtureHosts() { fixtureHosts?.stopAll() }

    /// The colors the person gave the servers, by id; a fixture server brings its own.
    var hostColors: [String: HostColor] { fixtureHosts?.colors ?? sidebarStore.hostColors }

    init() {
        let registry = ServerRegistry.shared
        let folder = URL.applicationSupportDirectory.appendingPathComponent("Carrier")
        let fixtureDefaults = UserDefaults(suiteName: "dev.ashulab.carrier.ios.fixture") ?? .standard
        if fixtureMode { fixtureDefaults.removePersistentDomain(forName: "dev.ashulab.carrier.ios.fixture") }
        fleet = HostsFleet(connections: connections, folder: fixtureMode ? nil : folder.appendingPathComponent("fleet"), defaults: fixtureMode ? fixtureDefaults : .standard)
        defer { fleet.sync() }
        guard fixtureMode else {
            let places = CarrierPlaces(folder: folder.path)
            registry.use(file: StateFile(fileURL: URL(fileURLWithPath: places.servers), label: "servers"), tokens: KeychainTokenStore(), thisMac: false)
            script = FixtureScript()
            sidebarStore = SidebarStore()
            cacheKeeper?.keep(with: connections, all: .shared)
            shareKeeper = ShareKeeper(registry: registry)
            return
        }
        sidebarStore = SidebarStore(defaults: fixtureDefaults)
        registry.use(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore(), thisMac: false)
        do {
            guard let hosts = Bundle.main.url(forResource: "hosts", withExtension: "json") else { throw FixtureError.unreadable("hosts.json") }
            // `--fixture-many <n>` gives each answering server n more sessions, to scroll a long list; `--fixture-host-down` stops the first one a few seconds in, so its rows stay, dimmed
            let arguments = CommandLine.arguments
            let many = arguments.firstIndex(of: "--fixture-many").flatMap { arguments.indices.contains($0 + 1) ? Int(arguments[$0 + 1]) : nil } ?? 0
            fixtureHosts = try FixtureHosts(
                plan: FixtureHosts.Plan(fixtures: hosts.deletingLastPathComponent().path, generated: many, empty: arguments.contains("--fixture-no-sessions"), noProjects: arguments.contains("--fixture-no-projects"),
                    fleet: arguments.firstIndex(of: "--fixture-fleet").flatMap { arguments.indices.contains($0 + 1) ? FixtureFleet(rawValue: arguments[$0 + 1]) : nil } ?? .working), registry: registry,
                down: arguments.contains("--fixture-host-down"), reading: false)
            let older = try fixtureHosts?.serverOnProtocol(1, serverId: "5e1f0000-0000-4000-8000-0000000000b1")
            script = FixtureScript(hosts: hosts, registry: registry, older: older)
            // `--fixture-hidden <name>` hides that server from Sessions, as its page's "Show in Sessions" switch does, and `--fixture-hidden all` every one (a comma-separated list hides several)
            if let at = arguments.firstIndex(of: "--fixture-hidden"), arguments.indices.contains(at + 1) {
                for choice in registry.choices { if case .remote(let record) = choice, arguments[at + 1] == "all" || arguments[at + 1].split(separator: ",").contains(Substring(record.name)) { registry.setHidden(true, for: record) } }
            }
            // `--fixture-all-down`: every server answers (the one that asks for a token is given it) and 8 seconds in all of them stop, so the rows stay and no server answers
            if arguments.contains("--fixture-all-down") {
                for choice in registry.choices {
                    if case .remote(let record) = choice, record.name == "Home server" { _ = try? registry.update(record, name: record.name, address: record.url.absoluteString, token: FixtureHosts.token, icon: record.icon) }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [fixtureHosts] in fixtureHosts?.stopAll() }
            }
            if CommandLine.arguments.contains("--fixture-empty") {
                for choice in registry.choices { if case .remote(let record) = choice { registry.remove(record) } }
            } else if CommandLine.arguments.contains("--fixture-older"), let older {
                // the server on protocol 1 added, so the hosts show "needs an update" (the onboarding never keeps one, so this is a server that was updated after)
                try registry.add(name: "lab", address: older.absoluteString, token: "", icon: .cloud, color: .indigo, serverId: "5e1f0000-0000-4000-8000-0000000000b1")
            }
        } catch {
            FileHandle.standardError.write(Data("carrier: --fixture failed: \(error)\n".utf8))
            exit(1)
        }
        if CommandLine.arguments.contains("--fixture-share") { shareKeeper = ShareKeeper(registry: registry) }
        cacheKeeper?.keep(with: connections, all: .shared)
    }
}

/// Fixture mode's help for walking the onboarding without a camera. Each fixture server is a chip that plays what scanning its code gives; the launch arguments `--fixture-step <welcome|connect|done>`,
/// `--fixture-enter <server name>` (as if its chip was tapped), `--fixture-token <token>` and `--fixture-open <servers|server|usage|network|edit|icon|add|remove|code|feed|call|calls|projects>` (the hosts' screens), `--fixture-tab <sessions|fleet|projects|servers|settings>` put a screen or a state on the Simulator without tapping, for a screenshot.
struct FixtureScript {
    struct Chip {
        let name: String
        let link: String
    }

    var chips: [Chip] = []
    private(set) var step: OnboardingView.Step?
    private let enter: String?
    /// `--fixture-open <servers|server|usage|network|edit|icon|add|remove|code|feed|call|calls|projects>` opens on that screen, `--fixture-server <name>` says which server's page (the first by default).
    private(set) var open: ServersView.Screen?
    private(set) var openName: String?
    /// `--fixture-epic <issue>` opens that epic over the Fleet tab, and `--fixture-epic-agent` the session of its newest agent over it.
    var epic: Int?
    var epicAgent = false
    /// `--fixture-tab <sessions|fleet|projects|servers|settings>` opens the app there; on an iPhone `servers` opens the side menu and `settings` its page over Sessions.
    private(set) var tab: PhoneTab?
    /// `--fixture-new <picker|folder|new-project|write|branch|agent>` opens New session on that screen over the list (`folder` and `new-project` on the first server), `--fixture-project <name>` says which project (carrier by default), `--fixture-text <words>` writes the first message,
    /// `--fixture-worktree` asks for a worktree and `--fixture-send` sends it, with no tapping.
    private(set) var newSession: String?
    private(set) var project: String?
    private(set) var text: String?
    private(set) var worktree = false
    private(set) var send = false
    /// `--fixture-project-page <name>` opens the Projects tab on the page of the project with that name (the Mac Studio's first one), and `--fixture-project-sessions` goes on into the list of its sessions, with no tapping.
    private(set) var projectPage: String?
    private(set) var projectSessions = false
    /// `--fixture-project-at disk` scrolls the page to its Worktrees and disk group.
    private(set) var projectAt: String?
    /// `--fixture-session <title>` opens the chat of the session with that title, `--fixture-say <words>` writes a message in it and sends it (after `--fixture-say-delay <ms>`, 500 by default) and `--fixture-agent-sheet` opens the agent sheet, with no tapping.
    private(set) var session: String?
    /// `--fixture-bg <subagents|processes|runs|created|four|ended>` opens the chat of the fixture session "Background: <state>" (what `FixtureConversation.background` and `hosts.json` give it), `--fixture-bg-page <subagents|runs|created|processes>` goes on into that page
    /// and `--fixture-bg-subagent <title>` into the view of the subagent with that title (over its page), with no tapping.
    private(set) var bgPage: String?
    private(set) var bgSubagent: String?
    /// `--fixture-run <title>` goes on, from `--fixture-session`'s chat, into the provider run of that session with that title.
    private(set) var run: String?
    private(set) var chatSay: String?
    private(set) var chatSayDelay = 500
    private(set) var chatAgentSheet = false
    /// `--fixture-chat-info` opens the session's info card (the tap on the chat's title).
    private(set) var chatInfo = false
    /// `--fixture-answer <choice label>` answers the approval the session waits for with that choice (a question gets its first option for each question), `--fixture-answer-delay <ms>` after the session is read (1500 by default), with no tapping.
    private(set) var chatAnswer: String?
    private(set) var chatAnswerDelay = 1500
    /// `--fixture-folder <snoozed|archive>` pushes that folder first, so `--fixture-session` opens the chat over it as a tap on its row does.
    private(set) var folder: String?
    /// `--fixture-feed-scroll <points a second>` takes the open session's feed from its end to its start and back by itself, and records the frames (`FeedMeter`), with no touching.
    private(set) var feedScroll: CGFloat?
    /// `--fixture-feed-up <points>` scrolls the open session's feed up by that much, once it is open (and leaves it there), to see what the feed does under a person who is reading above the end.
    private(set) var feedUp: CGFloat?
    /// `--fixture-focus` gives the chat's message box the keyboard and `--fixture-draft <words>` writes into it, so the feed's end can be watched as the keyboard comes and the box grows, with no tapping.
    private(set) var chatFocus = false
    private(set) var chatDraft: String?
    /// `--fixture-attach` opens the chat's box with two pictures attached, one still uploading (and `--fixture-attach-failed` adds a third that failed), with no picker and no upload.
    private(set) var chatAttach = false
    private(set) var chatAttachFailed = false
    /// `--fixture-chat-down` stops the fixture servers as the chat opens, before it reads: a session with nothing kept and a server that does not answer.
    private(set) var chatHostDown = false

    init() { enter = nil }

    init(hosts: URL, registry: ServerRegistry, older: URL?) {
        let arguments = CommandLine.arguments
        func value(_ flag: String) -> String? { arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil } }
        step = value("--fixture-step").flatMap { name in OnboardingView.Step.allCases.first { "\($0)" == name } }
        enter = value("--fixture-enter")
        open = value("--fixture-open").flatMap(ServersView.Screen.init(rawValue:))
        openName = value("--fixture-server")
        epic = value("--fixture-epic").flatMap(Int.init)
        epicAgent = arguments.contains("--fixture-epic-agent")
        tab = value("--fixture-tab").flatMap(PhoneTab.init(rawValue:)) ?? (arguments.contains("--fixture-project-page") ? .projects : nil)
        newSession = value("--fixture-new")
        project = value("--fixture-project")
        projectPage = value("--fixture-project-page")
        projectSessions = arguments.contains("--fixture-project-sessions")
        projectAt = value("--fixture-project-at")
        text = value("--fixture-text")
        worktree = arguments.contains("--fixture-worktree")
        send = arguments.contains("--fixture-send")
        session = value("--fixture-session") ?? value("--fixture-bg").map { "Background: \($0)" }
        bgPage = value("--fixture-bg-page")
        bgSubagent = value("--fixture-bg-subagent")
        run = value("--fixture-run")
        chatSay = value("--fixture-say")
        chatSayDelay = value("--fixture-say-delay").flatMap(Int.init) ?? 500
        chatAgentSheet = arguments.contains("--fixture-agent-sheet")
        chatInfo = arguments.contains("--fixture-chat-info")
        chatAnswer = value("--fixture-answer")
        chatAnswerDelay = value("--fixture-answer-delay").flatMap(Int.init) ?? 1500
        folder = value("--fixture-folder")
        feedScroll = value("--fixture-feed-scroll").flatMap(Double.init).map { CGFloat($0) }
        feedUp = value("--fixture-feed-up").flatMap(Double.init).map { CGFloat($0) }
        chatFocus = arguments.contains("--fixture-focus")
        chatDraft = value("--fixture-draft")
        chatAttach = arguments.contains("--fixture-attach")
        chatAttachFailed = arguments.contains("--fixture-attach-failed")
        chatHostDown = arguments.contains("--fixture-chat-down")
        let plan = (try? JSONSerialization.jsonObject(with: Data(contentsOf: hosts))) as? [String: Any]
        let planned = plan?["hosts"] as? [[String: Any]] ?? []
        let urls = Dictionary(registry.choices.compactMap { choice -> (String, URL)? in
            if case .remote(let record) = choice { (record.name, record.url) } else { nil }
        }, uniquingKeysWith: { first, _ in first })
        for host in planned {
            guard let name = host["name"] as? String, let url = urls[name] else { continue }
            let id = host["serverId"] as? String ?? "fixture-\(name)"
            chips.append(Chip(name: name, link: ServerCode(url: url.absoluteString, id: id).link))
            if host["access"] as? String == "token" {
                chips.append(Chip(name: name + " + token", link: ServerCode(url: url.absoluteString, id: id, token: FixtureHosts.token).link))
            }
        }
        if let older { chips.append(Chip(name: "lab (older)", link: ServerCode(url: older.absoluteString, id: "5e1f0000-0000-4000-8000-0000000000b1").link)) }
        token = value("--fixture-token")
    }

    private var token: String?

    /// Plays `--fixture-enter`: fills the server step as a scan of that fixture would, adds the token when one was given, and tries.
    @MainActor func run(model: ServerEntryModel) async {
        guard let enter, let chip = chips.first(where: { $0.name == enter }) else { return }
        model.fill(chip.link)
        if let token { model.token = token }
        await model.add()
    }
}
