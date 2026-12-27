import AVFoundation
@testable import CarrierCore
import FluidAudio
import Foundation
import Testing
@testable import Carrier

private let samplesFolder = ProcessInfo.processInfo.environment["CARRIER_IT_CALL"]
private let phrases = [
    "Dale, miro.",
    "La sesión de documentación terminó y ya abrió el pull request.",
    "Hay dos sesiones trabajando: una en el worktree de iOS y otra corrigiendo los tests.",
    "Falló el build en main, ¿querés que le pida que lo arregle?",
    "Listo, le mandé el mensaje a la sesión del release. Te aviso cuando conteste.",
]

/// The voice says five sentences, kept as audio files in the folder `CARRIER_IT_CALL` names, and the ears write them back. It downloads the models the first time.
@Test(.enabled(if: samplesFolder != nil), arguments: CallVoiceModel.allCases)
func theVoiceIsUnderstoodByTheEars(_ model: CallVoiceModel) async throws {
    let loading = Date()
    let voice = try await CallVoice(.init(model: model, language: .es))
    print(String(format: "CALL \(model) ready in %.1f s", Date().timeIntervalSince(loading)))
    let ears = try await CallListener()
    let folder = URL(fileURLWithPath: samplesFolder!)
    for (index, phrase) in phrases.enumerated() {
        let start = Date()
        var (first, audio) = (0.0, [Float]())
        for try await samples in try await voice.say(phrase, voice: "") {
            if audio.isEmpty { first = Date().timeIntervalSince(start) }
            audio += samples
        }
        let took = Date().timeIntervalSince(start)
        let format = AVAudioFormat(standardFormatWithSampleRate: CallAudio.voiceRate, channels: 1)!
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(audio.count)))
        buffer.floatChannelData![0].update(from: audio, count: audio.count)
        buffer.frameLength = AVAudioFrameCount(audio.count)
        try AVAudioFile(forWriting: folder.appending(path: "\(model)-\(index + 1).wav"), settings: format.settings).write(from: buffer)

        let heard = try AudioConverter().resample(audio, from: CallAudio.voiceRate)
        let silence = [Float](repeating: 0, count: 16_000)
        var said: [String] = []
        for event in try await ears.hear(silence + heard + silence + silence) { if case .said(let words) = event { said.append(words) } }
        let writing = Date()
        _ = try await ears.write(heard)
        print(String(format: "CALL \(model) %d: first audio %.0f ms, %.1fx real time, written in %.0f ms: %@", index + 1, first * 1000, Double(audio.count) / CallAudio.voiceRate / took, Date().timeIntervalSince(writing) * 1000, said.joined(separator: " | ")))
        #expect(said.isEmpty == false)
        await ears.reset()
    }
}

/// The real microphone and speaker: the call does not hear its own voice, and hears somebody else's (`say`, on the Mac's own speaker). It sounds in the room.
@Test(.enabled(if: samplesFolder != nil))
func aCallHearsThePersonAndNotItself() async throws {
    let (voice, ears, audio) = (try await CallVoice(.init(model: .qwen, language: .es)), try await CallListener(), CallAudio())
    let heard = try await audio.start()
    let listening = Task {
        var (said, count) = ([(Date, String)](), 0)
        for await samples in heard {
            count += samples.count
            for event in try await ears.hear(samples) { if case .said(let words) = event { said.append((Date(), words)) } }
        }
        return (said, count)
    }
    try await Task.sleep(for: .seconds(1))
    for try await samples in try await voice.say(phrases[2], voice: "serena") { audio.play(samples) }
    while audio.playingFor != nil { try await Task.sleep(for: .milliseconds(50)) }
    try await Task.sleep(for: .seconds(2))
    let other = Date()
    let person = Process()
    person.executableURL = URL(fileURLWithPath: "/usr/bin/say")
    person.arguments = ["-v", "Mónica", "-a", "Mac Studio Speakers", "Preguntale a la sesión de documentación cómo va"]
    try person.run()
    while person.isRunning { try await Task.sleep(for: .milliseconds(50)) }
    try await Task.sleep(for: .seconds(2))
    audio.stop()
    let (said, count) = try await listening.value
    print("CALL microphone: \(count) samples; own voice heard: \(said.filter { $0.0 < other }.map(\.1)); person heard: \(said.filter { $0.0 >= other }.map(\.1))")
    #expect(count > 0)
    #expect(said.contains { $0.0 >= other })
}

/// The play button of the Calls page: the voice sounds and the row goes back by itself; pressed again while it sounds, it stops.
@Test(.enabled(if: samplesFolder != nil))
@MainActor func aVoiceSaysItsSample() async throws {
    let sample = CallSample.shared
    let first = Task { try await sample.play("ef_dora", language: .es) }
    var loudest: Float = 0
    let start = Date()
    while sample.sounding == false, Date().timeIntervalSince(start) < 60 { try await Task.sleep(for: .milliseconds(20)) }
    while sample.sounding { loudest = max(loudest, sample.sound(at: Date()).bands.max()!); try await Task.sleep(for: .milliseconds(20)) }
    try await first.value
    #expect(loudest > 0.1 && sample.voice == nil)
    let second = Task { try await sample.play("ef_dora", language: .es) }
    while sample.sounding == false, Date().timeIntervalSince(start) < 90 { try await Task.sleep(for: .milliseconds(20)) }
    try await sample.play("ef_dora", language: .es)
    #expect(sample.voice == nil)
    try await second.value
}

/// Over the voice, noises, "ajá" and its own echo leave it alone and a sentence takes the word: how many of each, and how long the sentence takes.
@Test(.enabled(if: samplesFolder != nil))
func aNoiseDoesNotTakeTheWord() async throws {
    let (ears, voice) = (try await CallListener(), try await CallVoice(.init(model: .kokoro, language: .es)))
    func say(_ text: String, _ who: String) async throws -> [Float] {
        var audio: [Float] = []
        for try await samples in try await voice.say(text, voice: who) { audio += samples }
        return try AudioConverter().resample(audio, from: CallAudio.voiceRate)
    }
    func noise(_ seconds: Double, _ level: (Double) -> Double) -> [Float] { (0..<Int(16_000 * seconds)).map { Float(Double.random(in: -1...1) * level(Double($0) / 16_000)) } }
    let saying = "Hay dos sesiones trabajando en el release."
    let echo = try await say(saying, "ef_dora").map { $0 * 0.15 }
    let hum = (0..<48_000).map { index -> Float in
        let time = Double(index) / 16_000
        return Float(0.3 * sin(2 * .pi * 180 * time) * abs(sin(time * 1.8)))
    }
    let quiet: [(String, [Float])] = [
        ("claps", noise(3) { 0.8 * exp(-40 * $0.truncatingRemainder(dividingBy: 0.5)) }), ("keyboard", noise(3) { 0.2 * exp(-120 * $0.truncatingRemainder(dividingBy: 0.13)) }),
        ("fan", noise(3) { _ in 0.08 }), ("breath", noise(2) { 0.25 * abs(sin($0 * 3)) }),
        ("hum", hum),
        ("aja", try await say("Ajá, claro.", "ef_dora")), ("ok", try await say("Okey, dale.", "em_alex")), ("aja alone", try await say("Ajá.", "ef_dora")), ("echo", echo),
    ]
    let words = ["Esperá, mejor contame de la otra sesión.", "No, no, eso no.", "Pará.", "¿Y cuánto falta para que termine?"]
    func taken(_ audio: [Float]) async throws -> Double? {
        await ears.reset()
        var (fed, cutting) = (0, CuttingIn(in: .es))
        for start in stride(from: 0, to: audio.count + 16_000, by: 1600) {
            let block = start < audio.count ? Array(audio[start..<min(start + 1600, audio.count)]) : [Float](repeating: 0, count: 1600)
            fed += block.count
            for event in try await ears.hear(block, follows: true) {
                switch event {
                case .talking(let heard): if cutting.takes(heard, over: [saying]) { return Double(fed) / 16_000 }
                case .said(let heard): if takesTheWord(heard, over: [saying], in: .es) { return Double(fed) / 16_000 }
                case .began, .nothing: break
                }
            }
        }
        return nil
    }
    for (name, audio) in quiet {
        let at = try await taken(audio)
        print("BARGE \(name): \(at.map { "takes it at \($0) s" } ?? "left alone")")
        #expect(at == nil, "\(name)")
    }
    for text in words {
        let at = try await taken(try await say(text, "em_alex"))
        print("BARGE \"\(text)\": \(at.map { "takes it at \($0) s" } ?? "NOT heard")")
        #expect(at != nil, "\(text)")
    }
}

/// The ears are kept from call to call: what the person was saying when they hung up is not heard in the next one.
@Test(.enabled(if: samplesFolder != nil))
func aNewCallDoesNotHearTheLastOne() async throws {
    let (ears, voice) = (try await CallListener(), try await CallVoice(.init(model: .kokoro, language: .es)))
    var audio: [Float] = []
    for try await samples in try await voice.say("Decile a la sesión del release que borre la rama.", voice: "") { audio += samples }
    let cut = Array(try AudioConverter().resample(audio, from: CallAudio.voiceRate).prefix(32_000))
    func said(_ events: [CallListener.Event]) -> Bool { events.contains { if case .said = $0 { true } else { false } } }
    let silence = [Float](repeating: 0, count: 32_000)
    _ = try await ears.hear(cut)
    #expect(said(try await ears.hear(silence)), "without the reset it is heard")
    _ = try await ears.hear(cut)
    await ears.reset()
    #expect(said(try await ears.hear(silence)) == false)
}

/// Let go, nothing keeps the recognizer in memory, and the next use loads it again.
@Test(.enabled(if: samplesFolder != nil))
@MainActor func theModelsAreLetGo() async throws {
    let models = CallModels()
    weak var ears = try await models.ears()
    #expect(ears != nil)
    models.release()
    try await Task.sleep(for: .milliseconds(200))
    #expect(ears == nil)
    _ = try await models.ears()
}

private let scratchHome = ProcessInfo.processInfo.environment["CARRIER_HOME"]?.hasPrefix("/tmp/carrier.") == true

/// The second time with the other voice model. A whole call to the sessions service of a throwaway Carrier folder: the operator is opened (or found), greets, and the greeting is said. It uses a little of the account's quota.
@Test(.serialized, .enabled(if: samplesFolder != nil && scratchHome), arguments: ["first", "again"])
@MainActor func aCallIsAnsweredWithAGreeting(_ time: String) async throws {
    let hosts = HostConnections.shared
    if time == "first" { hosts.start() } else { UserDefaults.standard.set("qwen", forKey: Preference.callVoiceModel.name) }
    defer { UserDefaults.standard.removeObject(forKey: Preference.callVoiceModel.name) }
    let catalog = ReferenceCatalog.of(hosts.thisMac.id)
    let start = Date()
    while catalog.agents.isEmpty, Date().timeIntervalSince(start) < 20 { try await Task.sleep(for: .milliseconds(100)) }
    try #require(CallController.agents.isEmpty == false)
    let call = CallController.shared
    call.toggle()
    let calling = Date()
    var (states, spoke) = ([String](), false)
    while Date().timeIntervalSince(calling) < 60 {
        if states.last?.hasSuffix("\(call.phase)") != true { states.append(String(format: "%.1f s ", Date().timeIntervalSince(calling)) + "\(call.phase)") }
        spoke = spoke || call.phase == .speaking
        if spoke, call.phase == .listening { break }
        try await Task.sleep(for: .milliseconds(50))
    }
    call.hangUp()
    print("CALL \(time): \(states)")
    #expect(spoke)
    try await Task.sleep(for: .seconds(2))
    #expect(hosts.thisMac.sessions?.active.filter(\.call).count == 1)
}

/// The longest the app stands still as a call starts and ends, with the models loaded: a frame lost is a cut in the button's motion.
@Test(.enabled(if: samplesFolder != nil && scratchHome))
@MainActor func startingACallDoesNotHoldTheApp() async throws {
    let hosts = HostConnections.shared
    hosts.start()
    let call = CallController.shared
    let begun = Date()
    while CallController.agents.isEmpty, Date().timeIntervalSince(begun) < 20 { try await Task.sleep(for: .milliseconds(100)) }
    try await call.prepare()
    var (last, holds) = (Date(), [(Double, Double)]())
    var origin = Date()
    let clock = Timer(timeInterval: 0.004, repeats: true) { _ in
        MainActor.assumeIsolated {
            let gap = Date().timeIntervalSince(last)
            if gap > 0.025 { holds.append((last.timeIntervalSince(origin), gap * 1000)) }
            last = Date()
        }
    }
    RunLoop.main.add(clock, forMode: .common)
    defer { clock.invalidate() }
    try await Task.sleep(for: .milliseconds(300))
    (origin, holds) = (Date(), [])
    call.toggle()
    try await Task.sleep(for: .seconds(4))
    print("HOLD start:", holds.map { String(format: "at %.2f s, %.0f ms", $0.0, $0.1) })
    #expect(holds.allSatisfy { $0.1 < 60 })
    (origin, holds) = (Date(), [])
    call.hangUp()
    try await Task.sleep(for: .seconds(1.5))
    print("HOLD end:", holds.map { String(format: "at %.2f s, %.0f ms", $0.0, $0.1) })
    #expect(holds.allSatisfy { $0.1 < 60 })
}

/// Talks over the voice of a real call, with speech made here and given as the microphone's: "ajá" lets it go on, a sentence takes the word.
@Test(.enabled(if: samplesFolder != nil && scratchHome))
@MainActor func thePersonTalksOverTheVoice() async throws {
    let hosts = HostConnections.shared
    hosts.start()
    let call = CallController.shared
    let start = Date()
    while CallController.agents.isEmpty, Date().timeIntervalSince(start) < 20 { try await Task.sleep(for: .milliseconds(100)) }
    let person = try await CallVoice(.init(model: .qwen, language: .es))
    var said: [String: [Float]] = [:]
    for text in ["Contame en tres frases largas qué es un volcán.", "Ajá.", "Esperá, mejor decime cuánto es dos más dos."] {
        var audio: [Float] = []
        for try await samples in try await person.say(text, voice: "ryan") { audio += samples }
        said[text] = try AudioConverter().resample(audio, from: CallAudio.voiceRate) + [Float](repeating: 0, count: 14_000)
    }
    func wait(_ seconds: Double, _ done: () -> Bool) async throws -> Bool {
        let from = Date()
        while Date().timeIntervalSince(from) < seconds { if done() { return true }; try await Task.sleep(for: .milliseconds(30)) }
        return false
    }
    func mine() -> [String] { call.conversation?.events.filter { $0.kind == "user" }.compactMap(\.text) ?? [] }
    call.toggle()
    defer { call.hangUp() }
    #expect(try await wait(40) { call.phase == .speaking })
    #expect(try await wait(20) { call.phase == .listening })
    let before = mine().count
    call.audio?.continuation?.yield(said["Contame en tres frases largas qué es un volcán."]!)
    #expect(try await wait(20) { call.phase == .speaking })
    try await Task.sleep(for: .seconds(1.5))
    call.audio?.continuation?.yield(said["Ajá."]!)
    try await Task.sleep(for: .seconds(1.5))
    #expect(call.phase == .speaking && mine().count == before + 1)
    call.audio?.continuation?.yield(said["Esperá, mejor decime cuánto es dos más dos."]!)
    #expect(try await wait(3) { call.phase != .speaking })
    #expect(try await wait(20) { call.phase == .speaking })
    #expect(try await wait(20) { call.phase == .listening })
    let messages = mine().dropFirst(before)
    print("CALL over: \(messages.joined(separator: " || ").replacingOccurrences(of: "\n", with: " ")) => \(call.conversation?.answers(after: 0).suffix(2).map(\.text) ?? [])")
    #expect(messages.count == 2 && messages.last!.contains("I talked over you"))
}

@MainActor @Test func theVoiceCanChangeDuringACallOnlyToOneItCanSpeak() {
    let setup = CallController.Setup(model: .kokoro, language: .es, voice: "em_alex")
    #expect(setup.voice(saved: "ef_dora") == "ef_dora")
    // a voice of another language or model, chosen for the next call
    #expect(setup.voice(saved: "af_heart") == "em_alex" && setup.voice(saved: "serena") == "em_alex")
}
