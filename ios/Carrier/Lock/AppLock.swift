import CarrierCore
import LocalAuthentication
import Observation
import SwiftUI
import UIKit
import os

/// The app's lock: when it is locked (`CarrierCore`'s `LockGate` over the setting), the cover that hides the content, and the Face ID (or passcode) prompt that opens it.
/// The scene's own notifications drive it, not `scenePhase`: they arrive synchronously on leaving, so the cover is up before the system takes the app switcher's picture.
/// The cover is a window of its own over the app's (`LockWindow`), because a sheet (New session) is not under a SwiftUI overlay.
@MainActor @Observable final class AppLock {
    private(set) var gate: LockGate
    /// Whether a Face ID or passcode prompt is open; the button waits and the content stays covered.
    private(set) var evaluating = false
    /// Whether the iPhone can ask at all: with no passcode it cannot, and the app never locks (nobody is shut out of their own phone).
    private(set) var canAsk: Bool
    /// The scene left the front (inactive or background) while the lock is on: the content is covered even before any delay passes.
    private(set) var privacyCover = false

    var locked: Bool { gate.locked }
    var showsCover: Bool { gate.locked || privacyCover }

    /// Fixture mode never locks unless `--fixture-lock` asks, so the other screens' screenshots stay open.
    private let armed: Bool
    /// `--fixture-lock-hold`: the Locked screen stays up with no prompt, for a screenshot.
    private let holds = CommandLine.arguments.contains("--fixture-lock-hold")
    private let preferences = AppPreferences()
    private let window = LockWindow()
    private var active = false
    private var observers: [any NSObjectProtocol] = []
    private let log = Logger(subsystem: "dev.ashulab.carrier.ios", category: "lock")

    init() {
        let arguments = CommandLine.arguments
        armed = arguments.contains("--fixture") == false || arguments.contains("--fixture-lock")
        let canAsk = Self.deviceCanAsk()
        self.canAsk = canAsk
        // the servers are read from the registry `PhoneServers` set up, which `CarrierApp` makes first
        gate = LockGate(rule: LockRule(enabled: armed && canAsk && preferences.lockRequired, delay: preferences.lockDelay, hasServers: Self.keepsServer()))
    }

    private var rule: LockRule {
        canAsk = Self.deviceCanAsk()
        return LockRule(enabled: armed && canAsk && preferences.lockRequired, delay: preferences.lockDelay, hasServers: Self.keepsServer())
    }

    /// The iPhone has no This Mac, so any choice is a server the person added; read each time, a first server added or the last removed counts at once.
    private static func keepsServer() -> Bool { ServerRegistry.shared.choices.isEmpty == false }

    /// How this device knows its person; the names are Apple's, the same in every language.
    static let method: String = {
        let context = LAContext()
        // the kind is only there once it was asked, whatever the answer
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return context.biometryType == .touchID ? "Touch ID" : "Face ID"
    }()

    private static func deviceCanAsk() -> Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }

    /// Called by the view that finds the app's scene, once; from then on the scene's changes drive the lock.
    func install(in scene: UIWindowScene) {
        guard observers.isEmpty else { return }
        window.install(in: scene, lock: self)
        let center = NotificationCenter.default
        func watch(_ name: Notification.Name, _ change: @escaping @MainActor (AppLock) -> Void) {
            observers.append(center.addObserver(forName: name, object: scene, queue: .main) { [weak self] _ in MainActor.assumeIsolated { if let self { change(self) } } })
        }
        watch(UIScene.willDeactivateNotification) { $0.wentInactive() }
        watch(UIScene.didEnterBackgroundNotification) { $0.wentToBackground() }
        watch(UIScene.didActivateNotification) { $0.becameActive() }
        if scene.activationState == .foregroundActive { becameActive() } else { wentInactive() }
    }

    private func wentInactive() {
        active = false
        privacyCover = rule.applies
        refresh()
    }

    private func wentToBackground() {
        active = false
        privacyCover = rule.applies
        gate.wentToBackground(at: Date())
        refresh()
    }

    private func becameActive() {
        active = true
        privacyCover = false
        let rule = rule
        gate.becameActive(rule: rule, now: Date())
        // the setting went away while locked (the passcode was removed, or the last server): nobody is shut out
        if gate.locked && rule.applies == false { gate.unlock() }
        refresh()
        askIfDue()
    }

    private func refresh() { window.show(showsCover, locked: gate.locked) }

    /// The automatic ask: once per lock or return, never from the scene turning active after the sheet itself closed.
    private func askIfDue() {
        guard active, evaluating == false, holds == false, gate.takeAsk() else { return }
        run()
    }

    /// The Unlock button.
    func unlock() {
        guard active, gate.locked, evaluating == false else { return }
        run()
    }

    private func run() {
        evaluating = true
        Task {
            let outcome = await ask(reason: Copy.phoneLockReasonOpen())
            evaluating = false
            if outcome != .refused { gate.unlock() }
            refresh()
            // a return from the background that came while the prompt was still open
            askIfDue()
        }
    }

    /// Turning the lock off asks first, so whoever picks up an unlocked phone cannot lift it. True when it may be turned off.
    func confirmTurnOff() async -> Bool { await ask(reason: Copy.phoneLockReasonTurnOff()) != .refused }

    /// For the Security group: whether the iPhone can ask, read again each time the view opens (a passcode may have been set in Settings).
    func refreshAvailability() { canAsk = Self.deviceCanAsk() }

    private enum Outcome { case opened, refused, unavailable }

    private func ask(reason: String) async -> Outcome {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return .unavailable }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) ? .opened : .refused
        } catch let error as LAError where error.code == .passcodeNotSet {
            return .unavailable
        } catch {
            // a cancel is the person's choice; anything else is worth a line (no secret in it)
            if (error as? LAError)?.code != .userCancel { log.error("evaluation failed: \(String(describing: (error as? LAError)?.code.rawValue))") }
            return .refused
        }
    }
}
