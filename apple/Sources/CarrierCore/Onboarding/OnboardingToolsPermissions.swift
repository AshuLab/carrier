import Foundation

// The two permissions of the first-run flow that are for the agents Carrier starts and not for Carrier itself: Full Disk Access and Screen & System Audio Recording.
// They never count as attention (`permissionsNeedingAttention` does not know them): nothing in Carrier stops working without them.

/// What the app can tell of a permission that macOS gives no direct answer for.
public enum AgentPermission: Equatable, Sendable {
    case allowed
    case notAllowed
    /// The probe could not tell (its file is not there, or it failed in some other way).
    case unknown
}

public enum AgentPermissionKind: CaseIterable, Sendable {
    case fullDiskAccess, screenRecording

    /// The pane of System Settings where the person allows it; a view opens it.
    public var settingsURL: URL {
        switch self {
        case .fullDiskAccess: AgentPermissionKind.fullDiskAccessURL
        case .screenRecording: AgentPermissionKind.screenRecordingURL
        }
    }

    public static let fullDiskAccessURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
    public static let screenRecordingURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!
}

/// What opening the protected file came to: `nil` is that it opened, else the `errno`. A refusal (`EPERM`, which is what macOS answers to a file under its privacy
/// protection, or `EACCES`) is not allowed; a file that is not there (`ENOENT`, `ENOTDIR`) or any other failure says nothing.
public func fullDiskAccess(openErrno: Int32?) -> AgentPermission {
    guard let code = openErrno else { return .allowed }
    switch code {
    case EPERM, EACCES: return .notAllowed
    default: return .unknown
    }
}
