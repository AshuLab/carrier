import AppKit
import CarrierCore

/// The keys that call, mute and hang up from any app. Each is registered only while it does something (`CallAction.isLive`), and a sound tells that it was heard, since Carrier may not be in front.
@MainActor @Observable final class CallShortcuts {
    static let shared = CallShortcuts(shortcuts: SystemGlobalShortcut(), run: run)

    /// Why an action's keys are not registered: another app, or Carrier itself, holds them.
    private(set) var problems: [CallAction: String] = [:]
    /// A recorder of Settings listens: the keys are let go, so pressing them records them.
    @ObservationIgnored var recording = false { didSet { refresh() } }
    @ObservationIgnored var inCall = false { didSet { refresh() } }
    @ObservationIgnored private var held: [CallAction: (keys: DictationShortcut, key: AnyObject?)] = [:]
    @ObservationIgnored private let shortcuts: any GlobalShortcut
    @ObservationIgnored private let preferences: AppPreferences
    @ObservationIgnored private let run: (CallAction) -> Void

    init(shortcuts: any GlobalShortcut, preferences: AppPreferences = AppPreferences(), run: @escaping (CallAction) -> Void) {
        (self.shortcuts, self.preferences, self.run) = (shortcuts, preferences, run)
    }

    func start() {
        refresh()
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        // the app that held the keys may have let them go
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.held = self.held.filter { $0.value.key != nil }
                self.refresh()
            }
        }
    }

    func refresh() {
        let wanted = CallAction.allCases.reduce(into: [CallAction: DictationShortcut]()) { found, action in
            if recording == false, action.isLive(inCall: inCall) { found[action] = preferences.callShortcut(action) }
        }
        // let go first: the keys one action leaves may be the ones another takes
        held = held.filter { wanted[$0.key] == $0.value.keys }
        for (action, keys) in wanted where held[action] == nil {
            held[action] = (keys, shortcuts.register(keys) { [weak self] in MainActor.assumeIsolated { self?.run(action) } })
        }
        let found = held.compactMapValues { $0.key == nil ? Copy.awakeShortcutTaken(keys: $0.keys.text) : nil }
        if problems != found { problems = found }
    }

    private static func run(_ action: CallAction) {
        let call = CallController.shared
        switch action {
        case .call, .hangUp: call.toggle()
        case .mute: call.toggleMute()
        }
        DictationSoundPlayer.play(SoundToPlay(name: action == .hangUp || call.muted ? "Pop" : "Tink", volume: 0.5), for: .call)
    }
}
