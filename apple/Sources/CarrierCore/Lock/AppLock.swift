import Foundation

/// How long the iPhone app may be away before it asks for Face ID on return.
public enum LockDelay: String, CaseIterable, Sendable {
    case immediately, oneMinute, fiveMinutes, fifteenMinutes, oneHour

    public var seconds: TimeInterval {
        switch self {
        case .immediately: 0
        case .oneMinute: 60
        case .fiveMinutes: 300
        case .fifteenMinutes: 900
        case .oneHour: 3600
        }
    }

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .immediately: Copy.phoneLockDelayImmediately(bundle: bundle, locale: locale)
        case .oneMinute: Copy.phoneLockDelayOneMinute(bundle: bundle, locale: locale)
        case .fiveMinutes: Copy.phoneLockDelayFiveMinutes(bundle: bundle, locale: locale)
        case .fifteenMinutes: Copy.phoneLockDelayFifteenMinutes(bundle: bundle, locale: locale)
        case .oneHour: Copy.phoneLockDelayOneHour(bundle: bundle, locale: locale)
        }
    }
}

/// When the iPhone app is locked: from the setting, when the app went to the background and now. `enabled` is the setting and whether the iPhone can ask at all (a phone with no passcode
/// never locks, so nobody is shut out). `hasServers` is whether the app keeps at least one server: with none there is nothing to protect, and the onboarding is the first thing a person sees.
public struct LockRule: Equatable, Sendable {
    public var enabled: Bool
    public var delay: LockDelay
    public var hasServers: Bool

    public init(enabled: Bool, delay: LockDelay, hasServers: Bool) {
        self.enabled = enabled
        self.delay = delay
        self.hasServers = hasServers
    }

    /// Whether the lock is in force at all: the setting on and something to protect.
    public var applies: Bool { enabled && hasServers }

    /// `leftAt` is nil at a cold launch, which is locked whenever the setting is on. A clock that went back (`now` before `leftAt`) cannot say how long the app was away, so it locks too.
    public func locks(leftAt: Date?, now: Date) -> Bool {
        guard applies else { return false }
        guard let leftAt else { return true }
        return now < leftAt || now.timeIntervalSince(leftAt) >= delay.seconds
    }
}

/// What the app has to remember between the scene's changes to apply a `LockRule`: whether it is locked, when it went to the background, and whether it is due to ask for Face ID by itself.
/// Only a return from the background can lock (the scene is also inactive for Control Center or the Face ID sheet itself, which must not count as time away), and the automatic ask happens once
/// per lock or per return, never from the scene turning active after the sheet closed (that would loop).
public struct LockGate: Equatable, Sendable {
    public private(set) var locked: Bool
    public private(set) var asksByItself: Bool
    private var leftAt: Date?

    /// A cold launch: locked when the rule says so.
    public init(rule: LockRule, now: Date = Date()) {
        locked = rule.locks(leftAt: nil, now: now)
        asksByItself = locked
    }

    /// The scene reached the background. The first time since the app was active counts.
    public mutating func wentToBackground(at now: Date) { leftAt = leftAt ?? now }

    /// The scene is active. After a stay in the background it locks if the rule says so, and a lock still standing (Face ID was cancelled) is asked again.
    public mutating func becameActive(rule: LockRule, now: Date) {
        defer { leftAt = nil }
        guard let leftAt else { return }
        if rule.locks(leftAt: leftAt, now: now) { locked = true }
        asksByItself = locked
    }

    /// Whether the automatic ask is due now; it is spent by asking.
    public mutating func takeAsk() -> Bool {
        defer { asksByItself = false }
        return locked && asksByItself
    }

    /// Face ID or the passcode opened it, or the setting no longer applies (turned off, or the iPhone has no passcode).
    public mutating func unlock() {
        locked = false
        asksByItself = false
    }
}
