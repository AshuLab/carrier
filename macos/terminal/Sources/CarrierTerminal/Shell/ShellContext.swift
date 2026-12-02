import Foundation
import Security

/// What the shell tells us about itself on every prompt, beyond OSC 7: for the context chips, and where its history
/// file is (`HISTFILE`) for the editor's history.
/// Our shell hooks send `ESC ] 6973 ; <token> ; NAME=value BEL` for each variable here, only when it changed.
enum ShellContext {
    /// Our private OSC number.
    static let oscNumber = "6973"
    /// The variables the hook reports. Allowlist: anything else is ignored. Adding a chip that needs one starts here
    /// and in each shell's hook (`ShellIntegration.hooks`, `bashHooks`, `fishHooks`).
    static let variables: Set<String> = ["PATH", "VIRTUAL_ENV", "CONDA_DEFAULT_ENV", "AWS_PROFILE", "KUBECONFIG", "HISTFILE", "PWD"]
    /// Not a variable: the command about to run, percent-encoded, sent from `preexec` right before its OSC 133 C.
    /// What makes a block the shell's own and not something some output printed.
    static let command = "CMD"
    /// A PATH fits with room to spare; longer reports are dropped.
    static let maxReportBytes = 8192

    /// A fresh secret for one session: 16 random bytes from the system's secure generator, as hex.
    static func makeToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        precondition(status == errSecSuccess, "no secure random source")
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// `6973;<token>;NAME=value` → (NAME, value), or nil for anything else: another OSC, a wrong token,
    /// a variable not asked for, or a value with control characters.
    static func parse(_ content: String, token: String?) -> (name: String, value: String)? {
        guard let token, token.isEmpty == false else { return nil }
        let parts = content.split(separator: ";", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == oscNumber, parts[1] == token else { return nil }
        guard let equals = parts[2].firstIndex(of: "=") else { return nil }
        let name = String(parts[2][..<equals])
        let value = String(parts[2][parts[2].index(after: equals)...])
        guard variables.contains(name) || name == command, value.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F }) else { return nil }
        return (name, value)
    }
}
