import AVFoundation
import AppKit
import CarrierCore
@testable import CarrierUI
import SwiftUI
import Testing
@testable import Carrier

private let folder = ProcessInfo.processInfo.environment["CARRIER_IT_CALL"]

/// Draws the card in every phase as an image in the folder `CARRIER_IT_CALL` names, to look at it with no call.
@Test(.enabled(if: folder != nil), arguments: [ColorScheme.dark, .light])
@MainActor func theCardIsDrawnInEveryPhase(_ scheme: ColorScheme) throws {
    let speech = try CallFaceSpeech()
    func loud(_ phase: CallPhase) -> VoiceSound { phase == .speaking || phase == .hearing ? VoiceSound(bands: speech.frames[35], agent: phase == .speaking) : VoiceSound() }
    let phases: [(CallPhase, Date?)] = [
        (.preparing, nil), (.calling, nil), (.listening, Date() - 7), (.hearing, Date() - 42), (.thinking, Date() - 65), (.speaking, Date() - 134), (.muted, Date() - 3725), (.stopped("the audio device changed. Call again."), nil),
    ]
    func foot(_ call: CallFace) -> some View {
        HStack(spacing: 8) { IconButton(icon: .settings, name: "", action: {}); call; IconButton(icon: .chartBar, name: "", action: {}) }
    }
    let view = VStack(spacing: 12) {
        foot(CallFace(active: false, phase: .preparing, answeredAt: nil, muted: false, sound: { _ in VoiceSound() }))
        ForEach(phases.indices, id: \.self) { index in
            foot(CallFace(active: true, phase: phases[index].0, answeredAt: phases[index].1, muted: phases[index].0 == .muted, sound: { _ in loud(phases[index].0) }))
        }
        // the narrowest sidebar
        foot(CallFace(active: true, phase: .speaking, answeredAt: Date() - 3725, muted: false, sound: { _ in loud(.speaking) })).frame(width: 224)
    }
    .padding(16).frame(width: 376).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, scheme)
    try draw(view, "card", scheme)
    try draw(CallsTabView().frame(width: 640, height: 980).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, scheme), "settings", scheme)
    try draw(AudioTabView().frame(width: 640, height: 420).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, scheme), "audio", scheme)
    UserDefaults.standard.set(false, forKey: Preference.audioShared.name)
    UserDefaults.standard.set("gone\nAirPods Pro", forKey: Preference.audioCallInput.name)
    defer { for key in [Preference.audioShared.name, Preference.audioCallInput.name] { UserDefaults.standard.removeObject(forKey: key) } }
    try draw(AudioTabView().frame(width: 640, height: 560).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, scheme), "audio-apart", scheme)
}

@MainActor private func draw(_ view: some View, _ name: String, _ scheme: ColorScheme) throws {
    let host = NSHostingView(rootView: view)
    host.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
    host.frame = CGRect(origin: .zero, size: host.fittingSize)
    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date() + 0.6)
    waves(host).forEach { wave in for _ in 0..<3 { wave.follow() } }
    let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: image)
    try #require(image.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: folder!).appending(path: "\(name)-\(scheme == .dark ? "dark" : "light").png"))
}

/// A sentence said by the voice (`CARRIER_IT_CALL` holds what `theVoiceIsUnderstoodByTheEars` leaves).
private struct CallFaceSpeech {
    let frames: [[Float]]
    init() throws {
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: folder!).appending(path: "kokoro-2.wav"))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        var bands = VoiceBands(sampleRate: file.fileFormat.sampleRate)
        frames = bands.add(Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))))
    }
}

@MainActor private func waves(_ view: NSView) -> [VoiceWaveView] { ([view as? VoiceWaveView].compactMap(\.self)) + view.subviews.flatMap(waves) }

/// The wave with a real sentence: how it moves, twenty pictures a second apart, what it costs the app, and that nothing runs once the window cannot be seen.
@Test(.enabled(if: folder != nil))
@MainActor func theWaveMovesOnlyWhileItIsSeen() throws {
    let speech = try CallFaceSpeech()
    var start = Date()
    let view = VoiceWave(sound: { moment in
        let index = Int(moment.timeIntervalSince(start) * VoiceBands.rate)
        return VoiceSound(bands: speech.frames.indices.contains(index) ? speech.frames[index] : VoiceTrack.silence, agent: true)
    }) { Text("0:42").padding(6) }
        .frame(width: 260, height: 24).padding(8).background(Color.black).environment(\.colorScheme, .dark)
    let host = NSHostingView(rootView: view)
    host.frame = CGRect(x: 0, y: 0, width: 276, height: 40)
    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date() + 0.2)
    let wave = try #require(waves(host).first)
    // the screen may be locked: the test says who sees it
    wave.windowVisible = true
    #expect(wave.interval == VoiceWaveView.idle)
    start = Date()
    let sheet = NSImage(size: CGSize(width: 276, height: 800))
    var pictures = Set<[CGFloat]>()
    for index in 0..<20 {
        RunLoop.main.run(until: Date() + 0.1)
        pictures.insert(wave.bars.map(\.bounds.height))
        let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        sheet.lockFocus()
        image.draw(in: CGRect(x: 0, y: 760 - index * 40, width: 276, height: 40))
        sheet.unlockFocus()
    }
    let tiff = try #require(sheet.tiffRepresentation)
    let whole = try #require(NSBitmapImageRep(data: tiff))
    try #require(whole.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: folder!).appending(path: "wave.png"))
    #expect(pictures.count > 15 && wave.interval == VoiceWaveView.tick)
    func cost(_ seconds: Double) -> Double {
        let before = clock()
        RunLoop.main.run(until: Date() + seconds)
        return Double(clock() - before) / Double(CLOCKS_PER_SEC) / seconds * 100
    }
    start = Date()
    print(String(format: "WAVE speaking: %.2f%% of a core", cost(3)))
    start = .distantPast
    RunLoop.main.run(until: Date() + 1)
    #expect(wave.interval == VoiceWaveView.idle)
    print(String(format: "WAVE silence: %.2f%%", cost(3)))
    wave.windowVisible = false
    #expect(wave.interval == nil && wave.bars.allSatisfy { $0.animationKeys() == nil })
    print(String(format: "WAVE hidden: %.2f%%", cost(3)))
}

/// Choosing a voice model: it says that it is downloading (when it is not on this Mac yet), then activating, then ready. Draws the group each time it changes.
@Test(.enabled(if: folder != nil))
@MainActor func aVoiceModelSaysHowFarItIs() async throws {
    UserDefaults.standard.set("kokoro", forKey: Preference.callVoiceModel.name)
    defer { UserDefaults.standard.removeObject(forKey: Preference.callVoiceModel.name) }
    let models = CallModels.shared
    let before = models.state(.kokoro, "es")
    var states: [CallModels.State] = []
    let load = Task { try await models.mouth("es") }
    let begun = Date()
    while states.last != .ready, Date().timeIntervalSince(begun) < 60 {
        try await Task.sleep(for: .milliseconds(20))
        let state = models.state(.kokoro, "es")
        if case .failed(let reason) = state { Issue.record("\(reason)"); break }
        guard state != states.last else { continue }
        states.append(state)
        let name = switch state { case .downloading(let part): part > 0.3 ? "downloading" : ""; case .activating: "activating"; case .ready: "ready"; default: "" }
        if name.isEmpty == false { try draw(CallVoiceModelGroup(language: "es").frame(width: 640).padding(12).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, .dark), "model-\(name)", .dark) }
    }
    _ = try await load.value
    print("STATES from \(before): \(states)")
    #expect(states.last == .ready && states.contains { if case .activating = $0 { true } else { false } })
}

@MainActor @Observable private final class Pressed { var active = false }
private struct PressedFace: View {
    let state: Pressed
    var body: some View { CallFace(active: state.active, phase: .preparing, answeredAt: nil, muted: false, sound: { _ in VoiceSound() }) }
}

/// The button becoming the call and back, a picture every 40 ms: `morph.png`.
@Test(.enabled(if: folder != nil))
@MainActor func theButtonBecomesTheCall() throws {
    let state = Pressed()
    let host = NSHostingView(rootView: PressedFace(state: state).padding(4).frame(width: 288, height: 40).background(Color.black).environment(\.colorScheme, .dark))
    host.frame = CGRect(x: 0, y: 0, width: 288, height: 40)
    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date() + 0.2)
    let sheet = NSImage(size: CGSize(width: 588, height: 640))
    for (column, active) in [true, false].enumerated() {
        state.active = active
        for index in 0..<16 {
            let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: image)
            sheet.lockFocus()
            image.draw(in: CGRect(x: column * 300, y: 600 - index * 40, width: 288, height: 40))
            sheet.unlockFocus()
            RunLoop.main.run(until: Date() + 0.04)
        }
    }
    let tiff = try #require(sheet.tiffRepresentation)
    let whole = try #require(NSBitmapImageRep(data: tiff))
    try #require(whole.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: folder!).appending(path: "morph.png"))
}
