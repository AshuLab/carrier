import CarrierCore
import Foundation
import Observation

/// The voice call: the person talks to Carrier, and a session of its own (the operator) reaches the other sessions through the sessions MCP.
/// The ears and the voice run on this Mac; the brain is that session, on the provider and model the person picks.
@MainActor @Observable final class CallController {
    static let shared = CallController()

    private(set) var active = false { didSet { CallShortcuts.shared.inCall = active } }
    private(set) var phase = CallPhase.preparing
    private(set) var muted = false
    /// When it was answered, for the card to count from; nil until the first word of the greeting.
    private(set) var answeredAt: Date?
    /// When it stopped by itself, which is before the person hangs up.
    @ObservationIgnored private var stoppedAt: Date?
    /// What the person has said, for the log to name the call by.
    @ObservationIgnored private var saidSoFar: [String] = []
    /// What the operator waits for the person to allow or answer.
    private(set) var request: ApprovalCard?
    /// The sentence that sounds, and the sessions it tells about when it is their news.
    private(set) var caption: Caption?
    struct Caption: Equatable {
        var about: String?
        let text: String
    }
    /// The person put the floating control away for this call.
    var widgetHidden = false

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
    /// The other sessions whose turn ended, or that wait for the person, and that the agent has not told yet.
    @ObservationIgnored private var news: [String] = []
    /// The titles of the sessions whose news it is telling.
    @ObservationIgnored private var telling: String?

    /// Who can take a call. Antigravity has no permission levels, so it cannot drive other sessions.
    static var agents: [ChatAgent] { ReferenceCatalog.of(HostConnections.shared.thisMac.id).agents.filter { $0.found && $0.harness != "agy" } }

    var language: String { callLanguage(saved: AppPreferences().value(Preference.callLanguage)) }
    /// Carrier's own phrases in the language of the call, which may not be the app's.
    private var words: (bundle: Bundle, locale: Locale) { (Copy.bundle(language), Locale(identifier: language)) }

    /// Calls Carrier with what the Calls page of Settings says; pressed again, hangs up.
    func toggle() {
        if active { return hangUp() }
        guard mayDownload() else { return }
        CallSample.shared.stop()
        active = true
        steady = SteadyPhase(.preparing)
        phase = .preparing
        (conversation, widgetHidden, stoppedAt, saidSoFar) = (nil, false, nil, [])
        showIcon()
        work = Task { await call() }
    }

    /// What sounds at a moment, for the drawing: the call's voice or the person's.
    func sound(at moment: Date) -> VoiceSound {
        if let said = audio?.said(at: moment), phase == .speaking || said != VoiceTrack.silence { return VoiceSound(bands: said, agent: true) }
        return VoiceSound(bands: muted ? VoiceTrack.silence : audio?.heard(at: moment) ?? VoiceTrack.silence)
    }

    /// Loads the ears and the voice, which takes some ten seconds after a while with no call: the pointer over the button asks for it before the person presses it (`CallModels.warm`).
    func prepare() async throws {
        async let ears = CallModels.shared.ears()
        async let mouth = CallModels.shared.mouth(language)
        (listener, voice) = try await (ears, mouth)
    }

    func hangUp() {
        work?.cancel()
        half?.wait.cancel()
        (half, held, sounding) = (nil, nil, [])
        if active {
            keep()
            CallAudio.tellHeadphones(muted: false)
            CallAudio.onHeadphonesMute(nil)
        }
        audio?.stop()
        (work, audio, active, muted, queue, news) = (nil, nil, false, false, [], [])
        (listener, voice) = (nil, nil)
        CallModels.shared.used()
        calls += 1
        (answeredAt, request, caption, telling) = (nil, nil, nil, nil)
        round += 1
        (hearing, making, acknowledged, talkedOver, askedAt) = (false, nil, true, false, nil)
        showIcon()
        settle()
    }

    /// Writes in the log how long the call lasted and what it was about.
    private func keep() {
        guard let answeredAt, let id = conversation?.key.id else { return }
        let (client, seconds, name) = (HostConnections.shared.thisMac.client, Int((stoppedAt ?? Date()).timeIntervalSince(answeredAt)), callName(saidSoFar))
        Task {
            do {
                try await client.endCall(id, seconds: seconds)
                if let name { try await client.rename(id, String(name.prefix(200))) }
            } catch { callLog("how long the call lasted could not be kept: \(error)") }
        }
    }

    /// Lets go of a call the person deleted.
    func forget(_ key: SessionKey) { if active == false, conversation?.key == key { conversation = nil } }

    func toggleMute() {
        mute(muted == false)
        CallAudio.tellHeadphones(muted: muted)
    }

    private func mute(_ on: Bool) {
        guard active, on != muted else { return }
        muted = on
        hearing = false
        resume()
        Task { await listener?.reset() }
    }

    /// Which call this is, for what was being waited for when one ended not to reach the next.
    @ObservationIgnored private(set) var calls = 0

    private func call() async {
        do {
            guard await MicrophoneAccess.system.request() else { throw DictationFailure(.microphoneBlocked) }
            let agents = Self.agents
            let preferences = AppPreferences()
            guard let agent = agents.first(where: { $0.name == preferences.value(Preference.callProvider) }) ?? agents.first else { throw DictationFailure(Copy.callsNoProvider()) }
            // nothing is opened while a download lasts; with all on disk everything starts at once
            if CallModels.shared.onDisk(language) == false { try await prepare() }
            try Task.checkCancellation()
            let models = Task { try await prepare() }
            let line = Task { try await dial(agent) }
            let audio = CallAudio()
            // held before it starts: hanging up meanwhile stops it as soon as it has
            self.audio = audio
            let heard = try await audio.start()
            CallAudio.onHeadphonesMute { [weak self] on in Task { @MainActor in self?.mute(on) } }
            try await models.value
            try Task.checkCancellation()
            show(.calling)
            await listener?.listen(in: language)
            // the ears are the same from call to call
            await listener?.reset()
            let model = try await line.value
            try Task.checkCancellation()
            audio.gives = true
            conversation = model
            async let ears: Void = listen(to: heard, model)
            async let mouth: Void = speak()
            async let eyes: Void = follow(model)
            async let face: Void = watch(model)
            _ = await (ears, mouth, eyes, face)
        } catch is CancellationError {
        } catch {
            guard Task.isCancelled == false else { return }
            callLog("it stopped: \(error)")
            fail((error as? DictationFailure)?.shown() ?? error.localizedDescription)
        }
    }

    /// The card keeps the reason until the person hangs up.
    private func fail(_ reason: String) {
        stoppedAt = Date()
        show(.stopped(reason))
        showIcon()
        audio?.stop()
        work?.cancel()
    }

    @ObservationIgnored private(set) var conversation: ConversationModel?

    // MARK: - Ears

    private func listen(to heard: AsyncStream<[Float]>, _ model: ConversationModel) async {
        for await samples in heard {
            guard muted == false, let listener else { continue }
            let events: [CallListener.Event]
            do { events = try await listener.hear(samples, follows: held == nil && unsaid.isEmpty == false) } catch {
                guard Task.isCancelled == false else { return }
                callLog("the recognizer failed: \(error)")
                return fail(error.localizedDescription)
            }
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
                    // a noise or "ajá" over the voice lets it go on, unless "sí" answers what it had asked or it ends a sentence left in the middle
                    let over = unsaid
                    if half == nil, over.isEmpty == false, takesTheWord(words, over: over.map(\.text)) == false, (isBackchannel(words) && over.contains { $0.text.hasSuffix("?") }) == false {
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
        if Task.isCancelled == false { fail(Copy.callsDeviceChanged()) }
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
        let call = calls
        let cut = unsaid.first { $0.answer }
        hush()
        held = nil
        talkedOver = model.writing.isEmpty == false
        audio?.duck(false)
        if isStopOrder(said) {
            if model.busy { await model.stop() }
            guard call == calls else { return }
            queue.append(Line(text: Copy.callsSayStopped(bundle: words.bundle, locale: words.locale)))
            return
        }
        (askedAt, acknowledged, telling) = (Date(), false, nil)
        saidSoFar.append(said)
        let reach = reachable(from: model.key)
        var message = said
        if let cut { message = "(I talked over you. I did not hear from \"\(cut.text)\" on.)\n\n" + message }
        let taken = await model.say(message, naming: reach)
        guard call == calls else { return }
        if taken == false, model.queued == nil {
            askedAt = nil
            queue.append(Line(text: Copy.callsSayNotSent(reason: model.refusal?.shown() ?? "", bundle: words.bundle, locale: words.locale)))
        }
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
                    if line.answer { self.askedAt = nil }
                    audio?.play(held)
                    (held, headStart) = ([], 0)
                }
                if mine == round, Task.isCancelled == false, let audio {
                    audio.play(held)
                    sounding = sounding.filter { $0.until > Date() } + [(line, audio.playsUntil)]
                }
            } catch { callLog("a sentence could not be said: \(error)") }
            making = nil
        }
    }

    // MARK: - Eyes

    /// Reads the answer as it is written, and tells what happens in the other sessions when nobody is talking.
    private func follow(_ model: ConversationModel) async {
        var (seen, spoken) = (0, SpokenText())
        var states = Dictionary(uniqueKeysWithValues: others(model.key).map { ($0.id, $0.state) })
        var asked = false
        while Task.isCancelled == false {
            await model.poll()
            if Task.isCancelled { return }
            let asks = pendingApprovals(model.rows).first
            if request != asks { request = asks }
            var sentences: [String] = []
            if let reason = model.failure(after: seen) {
                (acknowledged, askedAt) = (true, nil)
                queue.append(Line(text: Copy.callsSayFailed(reason: reason, bundle: words.bundle, locale: words.locale)))
            }
            if model.waitsForPermission != asked {
                asked.toggle()
                if asked { queue.append(Line(text: Copy.callsSayAllowMe(bundle: words.bundle, locale: words.locale))) }
            }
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
                // a turn is over when the session stops working: what its agent writes between tools changes nothing here
                if let was = states[session.id], was != session.state, session.state == .waitingApproval || session.state == .idle, news.contains(session.id) == false { news.append(session.id) }
                states[session.id] = session.state
            }
            await tellNews(model)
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
            // kept between two sentences, so the control does not close and open again
            let line = sounding.first { $0.until > Date() }?.line ?? (audio?.playingFor == nil ? nil : making)
            let said = phase == .speaking ? line.map { Caption(about: telling, text: $0.text) } ?? caption : nil
            if caption != said { caption = said }
            showIcon()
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

    /// Has the agent tell what the other sessions ended with, once nobody is talking and it has nothing of its own to say.
    private func tellNews(_ model: ConversationModel) async {
        guard news.isEmpty == false, answeredAt != nil, hearing == false, half == nil, held == nil, model.busy == false, making == nil, queue.isEmpty, audio?.playingFor == nil else { return }
        let (call, about) = (calls, Array(news.prefix(4)))
        news.removeFirst(about.count)
        telling = others(model.key).filter { about.contains($0.id) }.compactMap(\.title).joined(separator: ", ")
        do { _ = try await HostConnections.shared.thisMac.client.tellCall(model.key.id, about: about) } catch {
            guard call == calls, Task.isCancelled == false else { return }
            callLog("the news could not be given to the agent: \(error)")
            for session in others(model.key) where about.contains(session.id) {
                let title = session.title ?? Copy.callsSayUntitled(bundle: words.bundle, locale: words.locale)
                queue.append(Line(text: session.state == .waitingApproval ? Copy.callsSayNeedsYou(title: title, bundle: words.bundle, locale: words.locale) : Copy.callsSayFinished(title: title, bundle: words.bundle, locale: words.locale)))
            }
        }
    }
}
