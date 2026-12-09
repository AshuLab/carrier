import Foundation
import Observation

// The engine's setup in the Health tab (docs/specs/health-check-in-the-app.md): the checks of the server's doctor (`listDoctorChecks`, the same checks `carrier doctor --json` prints), asked
// when the tab opens and on Check again, never in the background (the doctor makes GitHub calls and mints tokens), and only with an `engine.json`. The app runs no process for it.

/// One check of the doctor, as the server sends it. The `fix` is shown as text and never run.
public struct DoctorCheck: Decodable, Equatable, Sendable {
    public enum Status: String, Decodable, Equatable, Sendable { case ok, warn, fail }

    public let name: String
    public let status: Status
    public let detail: String?
    public let fix: String?
    /// The text code and parameters of `detail` and of `fix`; nil on a check of a doctor that predates the codes, and on one that passed.
    public let detailCode: String?
    public let detailParams: [String: TextParam]?
    public let fixCode: String?
    public let fixParams: [String: TextParam]?
    /// Set with `profiles` on the checks about one repo; an older doctor leaves both out.
    public let repo: String?
    /// The names under `config.profiles` the check stands for.
    public let profiles: [String]?

    public init(
        name: String, status: Status, detail: String? = nil, fix: String? = nil, repo: String? = nil, profiles: [String]? = nil,
        detailCode: String? = nil, detailParams: [String: TextParam]? = nil, fixCode: String? = nil, fixParams: [String: TextParam]? = nil
    ) {
        self.name = name
        self.status = status
        self.detail = detail
        self.fix = fix
        (self.detailCode, self.detailParams, self.fixCode, self.fixParams) = (detailCode, detailParams, fixCode, fixParams)
        self.repo = repo
        self.profiles = profiles
    }

    /// `detail` and `fix` in the person's language: the copy of their code, else their words.
    public func shownDetail(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        detail.map { shownText($0, code: detailCode, params: detailParams, bundle: bundle, locale: locale) }
    }

    public func shownFix(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        fix.map { shownText($0, code: fixCode, params: fixParams, bundle: bundle, locale: locale) }
    }
}

/// The reply of `listDoctorChecks`.
public struct DoctorChecksRead: Decodable, Equatable, Sendable {
    public let checks: [DoctorCheck]
}

public enum DoctorState: Equatable {
    case idle, running
    case checks([DoctorCheck])
    /// The doctor could not answer, and why. Never a pass.
    case unknown(String)
    /// The doctor refused the config itself, with this reason (its words, the key named).
    case refused(String)
}

/// How long the app waits for the host's doctor: the host stops its run at 120 seconds (`doctor.timedOut`) and says so, so the wait is longer than that and the host's own words are what the person reads.
public let doctorWait: TimeInterval = 135

/// The last run of the doctor. It runs only when asked, with a config, and not again while one is running.
@MainActor @Observable public final class DoctorStore {
    public private(set) var state: DoctorState = .idle

    @ObservationIgnored private let host: SessionsHost

    /// `host` is This Mac's server: the Health page and the Settings pages that show the doctor's checks are its pages (docs/adr/server/0080).
    public init(host: SessionsHost) { self.host = host }

    public func check(configExists: Bool, bundle: Bundle? = nil, locale: Locale = .current) async {
        guard configExists, state != .running else { return }
        state = .running
        do {
            let checks = try await host.doctorChecks()
            state = checks.isEmpty ? .unknown(Copy.healthDoctorNoChecks(bundle: bundle, locale: locale)) : .checks(checks)
        } catch {
            let refusal = ConversationModel.refusal(error)
            let words = refusal.shown(bundle: bundle, locale: locale)
            state = refusal.has("doctor.configInvalid") ? .refused(words) : .unknown(words)
        }
    }
}
