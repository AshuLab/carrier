import Foundation

// The Node.js a script `carrier` runs under (the engine inside the app needs none): the app does not bundle one, so the person's own has to be new enough (`engines` of the engine's package.json).

/// The oldest major version of Node.js the engine runs on.
public let nodeMinimumMajor = 22

/// A version as `node --version` prints it (`v22.3.0`).
public struct NodeVersion: Equatable, Sendable {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init(major: Int, minor: Int = 0, patch: Int = 0) { (self.major, self.minor, self.patch) = (major, minor, patch) }

    /// `22.3.0`, without the `v`.
    public var text: String { "\(major).\(minor).\(patch)" }

    /// Whether the engine runs on it.
    public var isSupported: Bool { major >= nodeMinimumMajor }
}

/// The version in the first line of what `node --version` prints: `v22.3.0`, with or without the `v`, and a pre-release tail (`v23.0.0-nightly2024`) is ignored.
/// nil for anything else, such as an empty answer or the complaint of a shim.
public func parseNodeVersion(_ output: String) -> NodeVersion? {
    guard let line = output.split(whereSeparator: \.isNewline).first else { return nil }
    let text = line.trimmingCharacters(in: .whitespaces).trimmingPrefix("v")
    let core = text.prefix { $0.isASCII && ($0.isNumber || $0 == ".") }
    let tail = text.dropFirst(core.count)
    guard tail.isEmpty || tail.first == "-" || tail.first == "+" else { return nil }
    let parts = core.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 3 else { return nil }
    let numbers = parts.compactMap { Int($0) }
    guard numbers.count == 3 else { return nil }
    return NodeVersion(major: numbers[0], minor: numbers[1], patch: numbers[2])
}
