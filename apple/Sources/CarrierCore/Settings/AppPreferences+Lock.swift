import Foundation

extension AppPreferences {
    /// Whether the iPhone app asks for Face ID (or the passcode) when it comes back after `lockDelay`. On by default.
    public var lockRequired: Bool {
        get { value(Preference.lockRequire) }
        nonmutating set { store(newValue, for: Preference.lockRequire) }
    }

    public var lockDelay: LockDelay {
        get { value(Preference.lockDelay) }
        nonmutating set { store(newValue, for: Preference.lockDelay) }
    }
}
