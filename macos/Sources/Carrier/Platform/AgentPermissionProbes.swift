import CarrierCore
import CoreGraphics
import Darwin
import Foundation

/// What macOS says of the two permissions that are for the agents Carrier starts (Full Disk Access, Screen & System Audio Recording). Neither is asked for here: no prompt shows and
/// nothing is requested; the person allows them in System Settings (`AgentPermissionKind.settingsURL`).
///
/// Both answers are about `Carrier.app`, the process that asks, and macOS gives an agent the permissions of the app that is responsible for it, which depends on who started it
/// (an agent started from Terminal is Terminal's). So an answer here says what Carrier itself has, and is the best this app can tell, not a promise about every agent.
enum AgentPermissionProbes {
    /// `CGPreflightScreenCaptureAccess`: true or false, with no prompt. There is no "not asked yet": it is false until the person allows it. macOS can keep answering with
    /// the old value until the app is opened again, since it reads the permission when the process starts.
    static func screenRecording(preflight: () -> Bool = CGPreflightScreenCaptureAccess) -> AgentPermission {
        preflight() ? .allowed : .notAllowed
    }

    /// Full Disk Access has no API to ask. It is probed by opening, read-only, things macOS keeps behind it and that a Mac has: Safari's folder and the system's TCC database. They open with the
    /// permission and are refused (`EPERM`) without it, which asks nothing and shows nothing. The first that answers decides; a path that is not there says nothing, and with none
    /// there (Safari never opened, and the database moved) the answer is `unknown`, never a guess.
    static func fullDiskAccess(files: [String] = defaultFullDiskAccessFiles) -> AgentPermission {
        for file in files {
            let descriptor = open(file, O_RDONLY)
            let answer = CarrierCore.fullDiskAccess(openErrno: descriptor >= 0 ? nil : errno)
            if descriptor >= 0 { close(descriptor) }
            if answer != .unknown { return answer }
        }
        return .unknown
    }

    static var defaultFullDiskAccessFiles: [String] {
        [
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Safari").path,
            "/Library/Application Support/com.apple.TCC/TCC.db",
        ]
    }
}
