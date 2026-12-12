import Foundation

// What the Server page of Settings and the first row of its sidebar say about the server of this Mac (docs/macos/settings-server.md). The server is
// the sessions service for now; the page reads it off its socket (`HostProbe`) and never starts or stops anything itself: the view asks, this says.

/// Where the server of this Mac stands. `reading` is before the first answer; `starting` and `stopping` are what the app itself is doing.
public enum ServerStatus: Equatable, Sendable {
    case reading, running, starting, stopping, stopped
}

/// The colour a state takes in its dot; the word beside the dot says it too, so the colour is never alone.
public enum ServerTone: Equatable, Sendable {
    case good, pending, bad
    /// Answered, and something needs doing: orange.
    case attention
}

/// The state from what the socket said (`nil` before it said anything) and what the app is doing. A server that answers while the app is
/// starting it is running, and one that is being stopped is stopping until it stops answering.
public func serverStatus(facts: HostFacts?, starting: Bool, stopping: Bool) -> ServerStatus {
    if stopping { return .stopping }
    guard let facts else { return starting ? .starting : .reading }
    if facts.hostRunning { return .running }
    return starting ? .starting : .stopped
}

public func serverTone(_ status: ServerStatus) -> ServerTone {
    switch status {
    case .running: .good
    case .stopped: .bad
    case .reading, .starting, .stopping: .pending
    }
}

/// One word: what the sidebar's row says under the name when there is no version to add.
public func serverStatusWord(_ status: ServerStatus, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    switch status {
    case .reading: Copy.serverStatusReading(bundle: bundle, locale: locale)
    case .running: Copy.serverStatusRunning(bundle: bundle, locale: locale)
    case .starting: Copy.serverStatusStarting(bundle: bundle, locale: locale)
    case .stopping: Copy.serverStatusStopping(bundle: bundle, locale: locale)
    case .stopped: Copy.serverStatusStopped(bundle: bundle, locale: locale)
    }
}

/// The line of the sidebar's row: "Running · 0.26.0" while it runs and its version is known, else the word.
public func serverBlockLine(_ status: ServerStatus, version: String?, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    guard status == .running, let version = version?.trimmingCharacters(in: .whitespaces), version.isEmpty == false else { return serverStatusWord(status, bundle: bundle, locale: locale) }
    return Copy.serverBlockRunning(version: version, bundle: bundle, locale: locale)
}

/// The detail of the page's first row: the two states a person can act on say what they mean for the sessions; the others are their word.
public func serverStatusDetail(_ status: ServerStatus, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    switch status {
    case .running: Copy.serverDetailRunning(bundle: bundle, locale: locale)
    case .stopped: Copy.serverDetailStopped(bundle: bundle, locale: locale)
    case .reading, .starting, .stopping: serverStatusWord(status, bundle: bundle, locale: locale)
    }
}

/// How the version the server reports stands against the app's. `1.2` and `1.2.0` are the same; a version that cannot be read, on either side,
/// is `unreadable` and said as nothing, as `hostReplacement` leaves such a host alone.
public enum ServerCompatibility: Equatable, Sendable {
    case compatible, older, newer, unreadable
}

public func serverCompatibility(hostVersion: String?, appVersion: String) -> ServerCompatibility {
    guard let hostVersion, var host = versionNumbers(hostVersion), var app = versionNumbers(appVersion) else { return .unreadable }
    let length = max(host.count, app.count)
    host += Array(repeating: 0, count: length - host.count)
    app += Array(repeating: 0, count: length - app.count)
    if host == app { return .compatible }
    return host.lexicographicallyPrecedes(app) ? .older : .newer
}

/// The words of the Compatibility row's value; nothing (the row shows a dash) when the version could not be compared.
public func serverCompatibilityWord(_ compatibility: ServerCompatibility, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    switch compatibility {
    case .compatible: Copy.serverCompatible(bundle: bundle, locale: locale)
    case .older: Copy.serverCompatibleOlder(bundle: bundle, locale: locale)
    case .newer: Copy.serverCompatibleNewer(bundle: bundle, locale: locale)
    case .unreadable: Copy.serverValueNone(bundle: bundle, locale: locale)
    }
}

/// The Sessions row's value: how many are working and how many there are; a dash while the server cannot say.
public func serverSessionsValue(working: Int?, total: Int?, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    guard let working, let total else { return Copy.serverValueNone(bundle: bundle, locale: locale) }
    return Copy.serverSessionsValue(working: String(working), total: String(total), bundle: bundle, locale: locale)
}

/// The Installed row's value: the version as the server reported it, or a dash while it is not running.
public func serverInstalledValue(_ version: String?, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    guard let version = version?.trimmingCharacters(in: .whitespaces), version.isEmpty == false else { return Copy.serverValueNone(bundle: bundle, locale: locale) }
    return version
}

/// The detail line of the Server status row: status (or uptime when sharing) with version and compatibility inline while running.
public func serverStatusLine(
    _ status: ServerStatus, uptime: Date? = nil, version: String?, appVersion: String, bundle: Bundle? = nil, locale: Locale = .current
) -> String {
    let trimmed = version?.trimmingCharacters(in: .whitespaces)
    let versionText: String? = if let trimmed, trimmed.isEmpty == false {
        switch serverCompatibility(hostVersion: trimmed, appVersion: appVersion) {
        case .unreadable: Copy.serverVersionOnly(version: trimmed, bundle: bundle, locale: locale)
        case let compatibility:
            Copy.serverVersionInline(
                version: trimmed, compatibility: serverCompatibilityWord(compatibility, bundle: bundle, locale: locale),
                bundle: bundle, locale: locale)
        }
    } else {
        nil
    }
    guard status == .running else {
        return [serverStatusDetail(status, bundle: bundle, locale: locale), versionText].compactMap { $0 }.joined(separator: " · ")
    }
    let head = uptime.map { serverUptime(since: $0, bundle: bundle, locale: locale) }
        ?? (versionText == nil ? serverStatusDetail(.running, bundle: bundle, locale: locale) : serverStatusWord(.running, bundle: bundle, locale: locale))
    return [head, versionText].compactMap { $0 }.joined(separator: " · ")
}
