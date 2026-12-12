import Foundation

// Reading what git and `gh` print. Only the number or the exit code is kept: nothing of an account (its name, its host, its token) is read or shown.

/// The version in `git --version` (`git version 2.50.1 (Apple Git-155)` is `2.50.1`); nil for anything else, such as the shim's complaint when the developer tools are missing.
public func parseGitVersion(_ output: String) -> String? {
    guard let line = output.split(whereSeparator: \.isNewline).first else { return nil }
    let words = line.split(separator: " ")
    guard words.count >= 3, words[0] == "git", words[1] == "version", words[2].first?.isNumber == true else { return nil }
    return String(words[2])
}

/// What `gh auth status` says: exit 0 is signed in and any other is signed out, except when the command did not get to ask GitHub (it ran out of time, or its
/// output says it could not connect), where nobody can tell and that is `nil`.
public func ghSignedIn(status: Int32, timedOut: Bool, output: String) -> Bool? {
    if status == 0 { return true }
    if timedOut || output.contains("error connecting to") { return nil }
    return false
}

/// The first executable called `name` in the directories of `path` (a `PATH`), the way a shell finds it; nil when none is.
public func findExecutable(_ name: String, path: String, isExecutable: (String) -> Bool) -> String? {
    path.split(separator: ":", omittingEmptySubsequences: true)
        .map { ($0 as NSString).appendingPathComponent(name) }
        .first(where: isExecutable)
}

/// What a run of `node --version` makes of the Node.js row: `output` is what it printed, nil when it did not run or failed (not usable: missing).
/// A version below `nodeMinimumMajor` is too old; one that cannot be read is taken as there, with no version to show.
public func onboardingNodeAnswer(path: String, output: String?) -> OnboardingProgramAnswer {
    guard let output else { return .missing }
    guard let version = parseNodeVersion(output) else { return .found(OnboardingToolDetail(path: path)) }
    return version.isSupported ? .found(OnboardingToolDetail(path: path, version: version.text)) : .tooOld(version: version.text)
}
