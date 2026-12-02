import Carbon

/// Secure Keyboard Entry is one switch for the whole app: each pane asks for it while it needs it, and it goes off when
/// the last one lets go. macOS counts the calls, so they are kept balanced here.
@MainActor
enum SecureInput {
    private static var owners = Set<ObjectIdentifier>()

    static func set(_ on: Bool, for owner: AnyObject) {
        let wasOn = owners.isEmpty == false
        if on { owners.insert(ObjectIdentifier(owner)) } else { owners.remove(ObjectIdentifier(owner)) }
        let isOn = owners.isEmpty == false
        guard isOn != wasOn else { return }
        if isOn { EnableSecureEventInput() } else { DisableSecureEventInput() }
    }

    static var isOn: Bool { owners.isEmpty == false }
}
