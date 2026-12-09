import Foundation

/// Where a "Check again" button is: resting, running, or showing how the last check ended. The button's words and mark follow it.
public enum CheckPhase: Equatable, Sendable {
    case idle, checking, done, failed

    /// How long the result stays before the button rests again.
    public static let resultSeconds = 3.0

    /// The phase after `checking` changed. A check that starts is running. One that ends shows how it ended only when the person asked for it
    /// (`asked`): a page that checks by itself when it opens ends back at rest, with nothing to claim.
    public func moving(checking: Bool, failed: Bool, asked: Bool) -> CheckPhase {
        if checking { return .checking }
        guard self == .checking else { return self }
        guard asked else { return .idle }
        return failed ? .failed : .done
    }

    /// A click does something at rest and after a failure (it tries again); while it runs or shows its result it does nothing.
    public var accepts: Bool { self == .idle || self == .failed }
}

extension DoctorState {
    /// The doctor gave no answer (it could not run, or refused the config): a check that failed, not one that found problems.
    public var failedToAnswer: Bool {
        switch self {
        case .unknown, .refused: true
        case .idle, .running, .checks: false
        }
    }

    /// The checks that failed, which the Health row of the sidebar counts. A doctor that gave no answer has none: that is not a failed check, and a warning is not a failure.
    public var failedCount: Int {
        guard case .checks(let checks) = self else { return 0 }
        return checks.filter { $0.status == .fail }.count
    }

    /// One line over a host's checks: how many failed, else how many warn, else that all passed; nil while there are no checks to count. The host sheet of Remote Hosts says it (docs/macos/settings-servers.md).
    public func summary(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        guard case .checks(let checks) = self else { return nil }
        let warned = checks.filter { $0.status == .warn }.count
        if failedCount > 0 { return Copy.healthSidebarFailedChecks(count: failedCount, bundle: bundle, locale: locale) }
        if warned > 0 { return Copy.healthWarnedChecks(count: warned, bundle: bundle, locale: locale) }
        return Copy.healthAllPassed(count: checks.count, bundle: bundle, locale: locale)
    }

    /// The Health row's badge: what Carrier is missing (`missing`, as the Engine row counts it) and the doctor's failed checks.
    public func healthBadge(missing: Int) -> Int { missing + failedCount }

    /// The Health row's tooltip: how many checks failed when some did, and the page's own detail otherwise.
    public func healthRowHelp(detail: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        failedCount > 0 ? Copy.healthSidebarFailedChecks(count: failedCount, bundle: bundle, locale: locale) : detail
    }
}

/// Showing the Settings window asks the doctor once, when the window was closed; asking for another page of one already open does not.
public func shouldRunSettingsDoctor(windowShown: Bool) -> Bool { windowShown == false }
