import Foundation
import GhosttyVt

/// What a program in the terminal asks the host to notice, for a sidebar row or a badge ("needs you", "done").
/// Every string comes from whatever runs in the terminal: it is cut to `maxLength` and its control characters are
/// dropped, and a host shows it as text, never as markup or a link.
public struct ProgramSignals: Equatable, Sendable {
    /// The last BEL.
    public internal(set) var bellAt: Date?
    /// The last desktop notification (OSC 9, OSC 777).
    public internal(set) var notification: Notification?
    /// The running program's progress (OSC 9;4), nil once it removed it.
    public internal(set) var progress: Progress?
    /// The latest program status report (OSC 7501): idle, working, done, blocked on the person, failed.
    /// Cleared by the program, at the next prompt for working and blocked ones, and by a reset.
    public internal(set) var status: Status?

    public struct Notification: Equatable, Sendable {
        public let title: String
        public let body: String
        public let at: Date
    }

    public struct Progress: Equatable, Sendable {
        public enum State: Sendable { case set, error, indeterminate, paused }
        public let state: State
        /// 0 to 100; nil when the program gave none.
        public let percent: Int?
    }

    public struct Status: Equatable, Sendable {
        public enum State: Sendable { case idle, working, done, blocked, error }
        /// What a blocked program needs.
        public enum Need: Sendable { case none, permission, question, auth }
        public let state: State
        public let need: Need
        public let percent: Int?
        public let id: String
        public let app: String
        public let title: String
        public let message: String
        public let at: Date
    }

    static let maxLength = 512

    /// Untrusted text from a program, made safe to show: no control characters, at most `maxLength` characters.
    static func clean(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F && ($0.value < 0x80 || $0.value > 0x9F) })
            .prefix(maxLength))
    }

    static func percent(_ value: Int8) -> Int? { value < 0 ? nil : min(Int(value), 100) }
}

extension ProgramSignals.Progress {
    init?(_ report: GhosttyTerminalProgressReport) {
        let state: State
        switch report.state {
        case GHOSTTY_TERMINAL_PROGRESS_STATE_SET: state = .set
        case GHOSTTY_TERMINAL_PROGRESS_STATE_ERROR: state = .error
        case GHOSTTY_TERMINAL_PROGRESS_STATE_INDETERMINATE: state = .indeterminate
        case GHOSTTY_TERMINAL_PROGRESS_STATE_PAUSE: state = .paused
        default: return nil
        }
        self.init(state: state, percent: ProgramSignals.percent(report.progress))
    }
}

extension ProgramSignals.Status {
    /// nil for a CLEAR report.
    init?(_ report: GhosttyTerminalProgramStatus, at: Date) {
        let state: State
        switch report.state {
        case GHOSTTY_PROGRAM_STATUS_STATE_IDLE: state = .idle
        case GHOSTTY_PROGRAM_STATUS_STATE_WORKING: state = .working
        case GHOSTTY_PROGRAM_STATUS_STATE_DONE: state = .done
        case GHOSTTY_PROGRAM_STATUS_STATE_BLOCKED: state = .blocked
        case GHOSTTY_PROGRAM_STATUS_STATE_ERROR: state = .error
        default: return nil
        }
        let need: Need = switch report.kind {
        case GHOSTTY_PROGRAM_STATUS_KIND_PERMISSION: .permission
        case GHOSTTY_PROGRAM_STATUS_KIND_QUESTION: .question
        case GHOSTTY_PROGRAM_STATUS_KIND_AUTH: .auth
        default: .none
        }
        self.init(state: state, need: need, percent: ProgramSignals.percent(report.progress),
                  id: ProgramSignals.clean(report.id.string), app: ProgramSignals.clean(report.app.string),
                  title: ProgramSignals.clean(report.title.string), message: ProgramSignals.clean(report.message.string), at: at)
    }
}
