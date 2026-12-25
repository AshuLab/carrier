import CarrierCore
import Foundation
import Observation

/// PROTOTYPE of the voice call (development build only): the person talks to Carrier, and a session of its own (the operator) reaches the other sessions through the sessions MCP.
/// The ears and the voice run on this Mac; the brain is that session, on the provider and model the person picks.
@MainActor @Observable final class CallController {
    static let shared = CallController()

    /// The title of the session of a call, while the sidebar lists it.
    static let operatorTitle = "Operador"
    private(set) var active = false { didSet { CallShortcuts.shared.inCall = active } }
    private(set) var phase = CallPhase.preparing
    private(set) var muted = false
    /// When it was answered, for the card to count from; nil until the first word of the greeting.
    private(set) var answeredAt: Date?
    /// From the end of a turn to the first word of the answer, in seconds.
    private(set) var delay: Double?

    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private(set) var audio: CallAudio?
    @ObservationIgnored private var listener: CallListener?
    @ObservationIgnored private var voice: CallVoice?
    /// What waits to be said. A turn over the voice empties it and moves `round`, which cuts the sentence being made.
    @ObservationIgnored private var queue: [Line] = []
    private struct Line {
        let text: String
        /// Said by the agent, and not by the call itself.
        var answer = false
    }
    /// What the voice had not said when the person took the word; nil while nobody has. It is said after all when it was only a noise.
    @ObservationIgnored private var held: [Line]?
    /// What was given to the speaker, with the moment each line will have sounded.
    @ObservationIgnored private var sounding: [(line: Line, until: Date)] = []
    /// A sentence the person left in the middle, sent by itself when the rest does not come.
    @ObservationIgnored private var half: (words: String, wait: Task<Void, Never>)?
    @ObservationIgnored private var steady = SteadyPhase(.preparing)
    /// The message being written was talked over: the rest of it stays on screen only.
    @ObservationIgnored private var talkedOver = false
    @ObservationIgnored private var round = 0
    @ObservationIgnored private var making: Line?
    @ObservationIgnored private var hearing = false
    @ObservationIgnored private var cutting = CuttingIn()
    @ObservationIgnored private var askedAt: Date?
    @ObservationIgnored private var acknowledged = true
    /// What happened in other sessions, for the agent to know with the next message.
    @ObservationIgnored private var news: [String] = []

    /// Who can take a call. Antigravity has no permission levels, so it cannot drive other sessions.
    static var agents: [ChatAgent] { ReferenceCatalog.of(HostConnections.shared.thisMac.id).agents.filter { $0.found && $0.harness != "agy" } }

    var language: String { callLanguage(saved: AppPreferences().value(Preference.callLanguage)) }
    /// Carrier's own phrases in the language of the call, which may not be the app's.
    private var words: (bundle: Bundle, locale: Locale) { (Copy.bundle(language), Locale(identifier: language)) }

    /// Calls Carrier with what the Calls page of Settings says; pressed again, hangs up.
    func toggle() {
        if active { return hangUp() }
        CallSample.shared.stop()
        active = true
        steady = SteadyPhase(.preparing)
        phase = .preparing
        work = Task { await call() }
    }

    /// What sounds at a moment, for the drawing: the call's voice or the person's.
    func sound(at moment: Date) -> VoiceSound {
        if let said = audio?.said(at: moment), phase == .speaking || said != VoiceTrack.silence { return VoiceSound(bands: said, agent: true) }
        return VoiceSound(bands: muted ? VoiceTrack.silence : audio?.heard(at: moment) ?? VoiceTrack.silence)
    }

    /// Loads the ears and the voice, which takes some twenty seconds the first time after the app opens: the pointer over the button asks for it before the person presses it.
    func prepare() async throws {
        async let ears = CallModels.shared.ears()
        async let mouth = CallModels.shared.mouth(language)
        (listener, voice) = try await (ears, mouth)
    }

    func hangUp() {
        work?.cancel()
        half?.wait.cancel()
        (half, held, sounding) = (nil, nil, [])
        audio?.stop()
        (work, audio, active, muted, delay, queue, news, told) = (nil, nil, false, false, nil, [], [], 0)
        answeredAt = nil
        round += 1
        (hearing, making, acknowledged, talkedOver, askedAt) = (false, nil, true, false, nil)
    }

    func toggleMute() {
        muted.toggle()
        hearing = false
        resume()
        Task { await listener?.reset() }
    }

    private func call() async {
        do {
            guard await MicrophoneAccess.system.request() else { throw DictationFailure(.microphoneBlocked) }
            let agents = Self.agents
            let preferences = AppPreferences()
            guard let agent = agents.first(where: { $0.name == preferences.value(Preference.callProvider) }) ?? agents.first else { throw DictationFailure(Copy.callsNoProvider()) }
            try await prepare()
            await listener?.listen(in: language)
            // only a model of that provider: the saved one may be of another
            let catalog = ReferenceCatalog.of(HostConnections.shared.thisMac.id)
            await catalog.loadOffer(agent.name)
            let models = modelOptions(catalog.offers[agent.name]).map(\.id)
            let brain = models.first { $0 == preferences.value(Preference.callModel) } ?? models.first { $0.contains("haiku") || $0.contains("luna") }
            try Task.checkCancellation()
            let audio = CallAudio()
            // held before it starts: hanging up meanwhile stops it as soon as it has
            self.audio = audio
            let heard = try await audio.start()
            try Task.checkCancellation()
            show(.calling)
            let (model, seen) = try await connect(agent, brain)
            try Task.checkCancellation()
            conversation = model
            async let ears: Void = listen(to: heard, model)
            async let mouth: Void = speak()
            async let eyes: Void = follow(model, after: seen)
            async let face: Void = watch(model)
            _ = await (ears, mouth, eyes, face)
        } catch is CancellationError {
        } catch {
            guard Task.isCancelled == false else { return }
            audio?.stop()
            // the card keeps the reason until the person hangs up
            show(.stopped((error as? DictationFailure)?.shown() ?? error.localizedDescription))
        }
    }

    @ObservationIgnored private(set) var conversation: ConversationModel?

    /// The operator's conversation, told that a call begins, and the last event before that. Its answer is the greeting, so a brain that does not answer is not heard as ready.
    private func connect(_ agent: ChatAgent, _ brain: String?) async throws -> (ConversationModel, Int) {
        let mac = HostConnections.shared.thisMac
        func open(_ id: String) -> ConversationModel {
            let key = SessionKey(host: mac.id, id: id)
            return OpenConversations.shared.model(for: key) { ConversationView.makeModel(key: key) }
        }
        let last = ReferenceCatalog.of(mac.id).sessions.filter(\.call).max { $0.lastActiveAt < $1.lastActiveAt }
        if let last, continuesCall(last, agent: agent.name, now: Date()) {
            let model = open(last.id)
            await model.poll()
            let (seen, reach) = (model.lastEventId, reachable(from: model.key))
            if let brain { await model.setOption("model", brain) }
            guard await model.say(opening(reach, again: true), naming: reach) else { throw DictationFailure(model.refusal?.shown() ?? "the operator did not take the message") }
            return (model, seen)
        }
        var reach = reachable(from: SessionKey(host: mac.id, id: last?.id ?? ""))
        var options = agent.harness == "codex" ? ["sandbox": "workspace-write", "approvalPolicy": "on-request"] : ["permissionMode": "auto"]
        options["effort"] = "low"
        options["model"] = brain
        var plan = SessionPlan(agent: agent.name, workspace: .scratch, options: options, text: opening(reach, before: last))
        // the host takes 20: the last call has a place among them, for the agent to read when the person speaks of it
        if let last { reach = reach.prefix(19) + [.session(last.id, token: "@" + Self.operatorTitle)] }
        plan.references = reach
        plan.call = true
        let id = try await mac.client.open(plan: plan)
        try await mac.client.rename(id, Self.operatorTitle)
        // one call in the list; the clock of the scratch sessions deletes the archived ones
        for old in ReferenceCatalog.of(mac.id).sessions where old.call && old.id != id { try? await mac.client.archive(old.id, true) }
        return (open(id), 0)
    }

    // MARK: - Ears

    private func listen(to heard: AsyncStream<[Float]>, _ model: ConversationModel) async {
        for await samples in heard {
            guard muted == false, let listener else { continue }
            guard let events = try? await listener.hear(samples, follows: held == nil && unsaid.isEmpty == false) else { continue }
            for event in events where Task.isCancelled == false {
                switch event {
                case .began:
                    hearing = true
                    cutting = CuttingIn()
                    half?.wait.cancel()
                case .talking(let words):
                    // the first half second of the voice leaks a little until the echo canceller learns the room
                    if let playing = audio?.playingFor, playing < 0.5 { continue }
                    if cutting.takes(words, over: unsaid.map(\.text)) { interrupt() } else if isMurmur(words) == false { audio?.duck(true) }
                case .nothing:
                    hearing = false
                    resume()
                    if let half { sendLater(half.words, model) }
                case .said(let words):
                    hearing = false
                    // a noise or "ajá" over the voice lets it go on, unless "sí" answers what it had asked
                    let over = unsaid
                    if over.isEmpty == false, takesTheWord(words, over: over.map(\.text)) == false, (isBackchannel(words) && over.contains { $0.text.hasSuffix("?") }) == false {
                        resume()
                        continue
                    }
                    let whole = [half?.words, words].compactMap(\.self).joined(separator: " ")
                    half = nil
                    if isUnfinished(whole), isStopOrder(whole) == false {
                        interrupt()
                        sendLater(whole, model)
                    } else {
                        await answer(whole, model)
                    }
                }
            }
        }
        if Task.isCancelled == false { show(.stopped(Copy.callsDeviceChanged())) }
    }

    /// What the voice still has to say, cut or not.
    private var unsaid: [Line] { held ?? (sounding.filter { $0.until > Date() }.map(\.line) + [making].compactMap(\.self) + queue) }

    /// The person took the word: the voice stops, and what it had not said is kept until it is known what they said.
    private func interrupt() {
        guard held == nil else { return }
        let rest = unsaid
        hush()
        held = rest
    }

    /// It was a noise or a word of attention: the voice goes on, from the sentence it was cut in.
    private func resume() {
        audio?.duck(false)
        queue = (held ?? []) + queue
        held = nil
    }

    private func sendLater(_ words: String, _ model: ConversationModel) {
        half = (words, Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard Task.isCancelled == false else { return }
            half = nil
            await answer(words, model)
        })
    }

    private func answer(_ said: String, _ model: ConversationModel) async {
        let cut = unsaid.first { $0.answer }
        hush()
        held = nil
        talkedOver = model.writing.isEmpty == false
        audio?.duck(false)
        if isStopOrder(said) {
            if model.busy { await model.stop() }
            queue.append(Line(text: Copy.callsSayStopped(bundle: words.bundle, locale: words.locale)))
            return
        }
        (askedAt, acknowledged, delay) = (Date(), false, nil)
        let reach = reachable(from: model.key)
        var message = said
        if let cut { message = "(I talked over you. I did not hear from \"\(cut.text)\" on.)\n\n" + message }
        if news.isEmpty == false { message = "(Carrier: \(news.joined(separator: " ")))\n\n" + message }
        if await model.say(message, naming: reach) {
            (news, told) = ([], 0)
        } else if model.queued == nil {
            askedAt = nil
            queue.append(Line(text: Copy.callsSayNotSent(reason: model.refusal?.shown() ?? "", bundle: words.bundle, locale: words.locale)))
        }
    }

    /// The sessions the agent of the call may read and write to: the person gives them by calling. The host takes 20 in a message.
    private func reachable(from key: SessionKey) -> [MessageReference] {
        sessionChoices(ReferenceCatalog.of(key.host).sessions.filter { $0.call == false }, current: key.id, folder: nil, query: "")
            .sorted { $0.lastActiveAt > $1.lastActiveAt }.prefix(20)
            .map { .session($0.id, token: "@" + String($0.title.replacingOccurrences(of: "\n", with: " ").prefix(250))) }
    }

    /// The first message of a call. How to behave in one is in the instructions the host opens the session with (`src/sessions/instructions.ts`); here goes only what changes from call to call.
    private func opening(_ reach: [MessageReference], again: Bool = false, before: SessionRecord? = nil) -> String {
        let sessions = reach.map { "- \"\($0.token.dropFirst())\" (id \($0.target))" }.joined(separator: "\n")
        return """
        (Carrier: \(again ? "the person calls again, a while after hanging up" : "a call starts"). Speak \(language == "es" ? "Spanish" : "English"). \(reach.isEmpty ? "There are no other sessions." : "Their sessions, the most recent first; session_list says how each one is:")
        \(sessions)\(before.map { "\nThe call before this one is the session with id \($0.id): read it only if they speak of something from it." } ?? ""))

        Greet me in one short sentence, without using tools.
        """
    }

    // MARK: - Mouth

    private func hush() {
        round += 1
        (queue, sounding) = ([], [])
        audio?.hush()
    }

    private func speak() async {
        while Task.isCancelled == false {
            guard queue.isEmpty == false, let voice else {
                try? await Task.sleep(for: .milliseconds(30))
                continue
            }
            let (line, mine) = (queue.removeFirst(), round)
            making = line
            let preferences = AppPreferences()
            var (held, headStart) = ([Float](), voice.headStart)
            do {
                for try await samples in try await voice.say(line.text, voice: preferences.value(Preference.callVoice), language: language) {
                    guard mine == round, Task.isCancelled == false else { break }
                    held += samples
                    guard held.count >= headStart else { continue }
                    if let askedAt, line.answer { (delay, self.askedAt) = (Date().timeIntervalSince(askedAt), nil) }
                    audio?.play(held)
                    (held, headStart) = ([], 0)
                }
                if mine == round, Task.isCancelled == false, let audio {
                    audio.play(held)
                    sounding = sounding.filter { $0.until > Date() } + [(line, audio.playsUntil)]
                }
            } catch { FileHandle.standardError.write(Data("carrier: call: could not say a sentence: \(error)\n".utf8)) }
            making = nil
        }
    }

    // MARK: - Eyes

    /// Reads the answer as it is written, and tells what happens in the other sessions when nobody is talking.
    private func follow(_ model: ConversationModel, after start: Int) async {
        var (seen, spoken) = (start, SpokenText())
        var states = Dictionary(uniqueKeysWithValues: others(model.key).map { ($0.id, $0.state) })
        while Task.isCancelled == false {
            await model.poll()
            var sentences: [String] = []
            for message in model.answers(after: seen) {
                let rest = spoken.take(message.text, done: true)
                if talkedOver == false { sentences += rest }
                (spoken, talkedOver) = (SpokenText(), false)
            }
            seen = max(seen, model.lastEventId)
            let written = spoken.take(model.writing, done: false)
            if talkedOver == false { sentences += written }
            if sentences.isEmpty == false {
                acknowledged = true
                let lines = sentences.map { Line(text: $0, answer: true) }
                // while the person talks the answer waits with the rest
                if held == nil { queue += lines } else { held! += lines }
            } else if let askedAt, acknowledged == false, hearing == false, Date().timeIntervalSince(askedAt) > 1.5 {
                acknowledged = true
                queue.append(Line(text: [Copy.callsSayMoment1(bundle: words.bundle, locale: words.locale), Copy.callsSayMoment2(bundle: words.bundle, locale: words.locale), Copy.callsSayMoment3(bundle: words.bundle, locale: words.locale)].randomElement()!))
            }
            for session in others(model.key) {
                if let was = states[session.id], was != session.state, session.createdBySessionId != model.key.id {
                    let title = session.title ?? Copy.callsSayUntitled(bundle: words.bundle, locale: words.locale)
                    if session.state == .waitingApproval { news.append(Copy.callsSayNeedsYou(title: title, bundle: words.bundle, locale: words.locale)) }
                    if session.state == .idle { news.append(Copy.callsSayFinished(title: title, bundle: words.bundle, locale: words.locale)) }
                }
                states[session.id] = session.state
            }
            tellNews(model)
            try? await Task.sleep(for: .milliseconds(model.busy ? 120 : 400))
        }
    }

    /// Says what the call is doing, sixteen times a second and without flicker.
    private func watch(_ model: ConversationModel) async {
        while Task.isCancelled == false {
            let asked = askedAt.map { Date().timeIntervalSince($0) < 3 } ?? false
            // a noise over the voice does not change the drawing: the person has the word once the voice stops
            if hearing, audio?.playingFor == nil { show(.hearing) }
            else if audio?.playingFor != nil { show(.speaking) }
            else if making != nil || queue.isEmpty == false { show(phase == .speaking ? .speaking : .thinking) }
            else if model.busy || asked || half != nil { show(.thinking) }
            else { show(muted ? .muted : .listening) }
            try? await Task.sleep(for: .milliseconds(60))
        }
    }

    private func show(_ new: CallPhase) {
        // what stopped the call stays
        if case .stopped = phase { return }
        steady.show(new, at: Date())
        if phase != steady.shown { phase = steady.shown }
        if answeredAt == nil, phase == .speaking { answeredAt = Date() }
    }

    @ObservationIgnored private var told = 0
    private func tellNews(_ model: ConversationModel) {
        guard news.count > told, hearing == false, model.busy == false, making == nil, queue.isEmpty, audio?.playingFor == nil else { return }
        queue += news[told...].map { Line(text: $0) }
        told = news.count
    }

    private func others(_ key: SessionKey) -> [SessionRecord] {
        ReferenceCatalog.of(key.host).sessions.filter { $0.id != key.id && $0.call == false && $0.archived == false && $0.parentSessionId == nil }
    }
}
