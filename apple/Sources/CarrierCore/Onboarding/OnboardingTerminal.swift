import Foundation

// The "Open in Terminal" of a program that is not signed in: a one-use script that runs the fixed command of a row (`onboardingToolCommand`, never a value a probe returned) in Terminal, so the person
// sees what it does and types a password there if it asks for one. The file and the opener are Continue in Terminal's (`openScript`); no AppleScript, so no Automation permission.

/// The script of a command: it removes itself first, then runs the command in an interactive login shell (the person's own `PATH`).
/// The command is not quoted: it is one of the fixed lines and may be a pair (`brew install gh && gh auth login`).
public func onboardingTerminalScript(_ command: String, path: String) -> String {
    "#!/bin/zsh -il\n# Carrier runs this one command in Terminal so you can see what it does. This file deletes itself first.\nrm -f -- \(shellQuote(path))\n\(command)\n"
}

/// Opens Terminal on the command a row has in its state; nil, and nothing written or opened, when it has none.
@discardableResult
public func onboardingInTerminal(_ tool: OnboardingToolID, _ status: OnboardingToolStatus, opener: TerminalOpener, directory: String = NSTemporaryDirectory()) throws -> URL? {
    guard let command = onboardingToolCommand(tool, status) else { return nil }
    return try openScript({ onboardingTerminalScript(command, path: $0) }, opener: opener, directory: directory)
}
