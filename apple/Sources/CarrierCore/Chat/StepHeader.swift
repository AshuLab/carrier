import Foundation

/// What the bar of a step's view says: its title (the command, or the file of a change) and under it how it ended, how many lines it brought and how long it took (a change says how much it added and removed and where the file is).
public struct StepHeader: Equatable, Sendable {
    public let title: String
    public let subtitle: String
    /// It did not end well: the subtitle is drawn in red.
    public let failed: Bool

    public init(_ call: ToolCall, document: StepDocument, bundle: Bundle? = nil, locale: Locale = .current) {
        failed = call.status == .failed
        let ended = switch call.status {
        case .running: Copy.chatCallRunningDots(bundle: bundle, locale: locale)
        case .ok: Copy.chatResultDone(bundle: bundle, locale: locale)
        case .failed: Copy.chatResultFailed(bundle: bundle, locale: locale)
        case .stopped: Copy.chatResultStopped(bundle: bundle, locale: locale)
        }
        if document.isDiff {
            let (folder, file) = Self.split(call.arg)
            title = file.isEmpty ? call.label : file
            subtitle = [call.status == .ok ? nil : ended, "+\(call.added) −\(call.removed)", folder].compactMap { $0 }.filter { $0.isEmpty == false }.joined(separator: " · ")
        } else {
            switch call.kind {
            case .shell: title = Self.oneLine(call.arg, fallback: call.label)
            case .read, .search, .edit, .other: title = Self.split(call.arg).file.isEmpty ? call.label : Self.split(call.arg).file
            default: title = call.label
            }
            let lines = document.lines.count - (document.isCut ? 1 : 0)
            subtitle = [ended, lines > 0 ? Copy.chatResultLines(count: lines, bundle: bundle, locale: locale) : nil, call.durationMs.map(formatCallDuration)].compactMap { $0 }.joined(separator: " · ")
        }
    }

    /// The folder and the name of a path ("src/login", "login.ts"); a name that is not a path has no folder.
    static func split(_ path: String) -> (folder: String, file: String) {
        let name = (path as NSString).lastPathComponent
        let folder = (path as NSString).deletingLastPathComponent
        return (folder == "." || folder == "/" ? "" : folder, name)
    }

    /// A command as one line: its first line, with the runs of spaces folded.
    static func oneLine(_ command: String, fallback: String) -> String {
        let first = command.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let folded = first.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return folded.isEmpty ? fallback : folded
    }
}
