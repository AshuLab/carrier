import Foundation

// The Behavior page of Settings (docs/specs/behavior-in-settings.md): the nine values of `EngineConfig` in three groups, with the
// title and description of each and the key it edits, then the Files of the Carrier folder and the Reset card. The view only draws this.

/// How a row is edited.
public enum BehaviorControl: Equatable {
    /// a number field; `minimum` is the least the engine takes
    case number(minimum: Int)
    /// a decimal number of minutes
    case minutes
    /// a number of hours or Unlimited
    case runTime
    case logLevel
    /// A button over a path of the Carrier folder, not a value of the file.
    case file(EngineFile)
}

/// A Files row's path: `shown` is in the person's words (`~`), `path` is what Reveal or Open acts on, and `exists` is false while there is nothing there yet.
public struct EngineFile: Equatable {
    public enum Action: Equatable { case reveal, open }
    public let shown: String
    public let path: String
    public let action: Action
    public let exists: Bool
    /// The button's words: its verb, or "Not created yet" (the button is disabled) while the path is missing.
    public func buttonTitle(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.engineFileButton(which: exists ? (action == .reveal ? .reveal : .open) : .missing, bundle: bundle, locale: locale)
    }
}

public struct BehaviorRow: Equatable {
    /// the `EngineConfig` property the row edits (also the name its problem is reported under); a Files row is known by `carrierFolder`, `logs` or `startLog`
    public let key: String
    public let title: String
    public let detail: String
    public let control: BehaviorControl
    /// the unit said after the number field (`min`, `days`, `s`, `h`), in the language it is asked in; nil when the row has none
    public let unit: String?
}

public struct BehaviorGroup: Equatable {
    /// what the group is known by in Settings (its anchor), whatever its title says
    public let id: String
    public let title: String
    public let rows: [BehaviorRow]
}

/// `folder` is the Carrier folder, `home` the person's, and `exists` says whether a path is there (a folder or a file): what the Files group shows, read by the caller.
public func behaviorGroups(
    folder: String = carrierFolder(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory()), home: String = NSHomeDirectory(),
    exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }, bundle: Bundle? = nil, locale: Locale = .current
) -> [BehaviorGroup] {
    func file(_ key: String, _ title: String, _ detail: String, _ path: String, _ action: EngineFile.Action) -> BehaviorRow {
        BehaviorRow(key: key, title: title, detail: detail, control: .file(EngineFile(shown: tildePath(path, home: home), path: path, action: action, exists: exists(path))), unit: nil)
    }
    let places = CarrierPlaces(environment: ["CARRIER_HOME": folder], home: home)
    return [
        BehaviorGroup(id: "pace", title: Copy.behaviorPace(bundle: bundle, locale: locale), rows: [
            BehaviorRow(
                key: "pollIntervalMinutes", title: Copy.behaviorPollTitle(bundle: bundle, locale: locale), detail: Copy.behaviorPollDetail(bundle: bundle, locale: locale),
                control: .minutes, unit: Copy.behaviorUnit(which: .minutes, bundle: bundle, locale: locale)),
            BehaviorRow(
                key: "maxConcurrentEpics", title: Copy.behaviorConcurrentTitle(bundle: bundle, locale: locale), detail: Copy.behaviorConcurrentDetail(bundle: bundle, locale: locale),
                control: .number(minimum: 1), unit: nil),
        ]),
        BehaviorGroup(id: "when-something-goes-wrong", title: Copy.behaviorWrong(bundle: bundle, locale: locale), rows: [
            BehaviorRow(
                key: "maxReviews", title: Copy.behaviorReviewsTitle(bundle: bundle, locale: locale), detail: Copy.behaviorReviewsDetail(bundle: bundle, locale: locale),
                control: .number(minimum: 1), unit: nil),
            BehaviorRow(
                key: "maxLeadRounds", title: Copy.behaviorLeadTitle(bundle: bundle, locale: locale), detail: Copy.behaviorLeadDetail(bundle: bundle, locale: locale),
                control: .number(minimum: 1), unit: nil),
            BehaviorRow(
                key: "maxExecutionRetries", title: Copy.behaviorRetriesTitle(bundle: bundle, locale: locale), detail: Copy.behaviorRetriesDetail(bundle: bundle, locale: locale),
                control: .number(minimum: 0), unit: nil),
            BehaviorRow(
                key: "maxExecutionHours", title: Copy.behaviorRunTimeTitle(bundle: bundle, locale: locale), detail: Copy.behaviorRunTimeDetail(bundle: bundle, locale: locale),
                control: .runTime, unit: Copy.behaviorUnit(which: .hours, bundle: bundle, locale: locale)),
        ]),
        BehaviorGroup(id: "housekeeping", title: Copy.behaviorHousekeeping(bundle: bundle, locale: locale), rows: [
            BehaviorRow(
                key: "finishedWindowDays", title: Copy.behaviorFinishedTitle(bundle: bundle, locale: locale), detail: Copy.behaviorFinishedDetail(bundle: bundle, locale: locale),
                control: .number(minimum: 1), unit: Copy.behaviorUnit(which: .days, bundle: bundle, locale: locale)),
            BehaviorRow(
                key: "githubCallTimeoutSeconds", title: Copy.behaviorTimeoutTitle(bundle: bundle, locale: locale), detail: Copy.behaviorTimeoutDetail(bundle: bundle, locale: locale),
                control: .number(minimum: 1), unit: Copy.behaviorUnit(which: .seconds, bundle: bundle, locale: locale)),
            BehaviorRow(
                key: "logLevel", title: Copy.behaviorLogTitle(bundle: bundle, locale: locale), detail: Copy.behaviorLogDetail(bundle: bundle, locale: locale),
                control: .logLevel, unit: nil),
        ]),
        BehaviorGroup(id: "files", title: Copy.engineGroupFiles(bundle: bundle, locale: locale), rows: [
            file("carrierFolder", Copy.engineFolderTitle(bundle: bundle, locale: locale), Copy.engineFolderDetail(bundle: bundle, locale: locale), folder, .reveal),
            file("logs", Copy.engineLogsTitle(bundle: bundle, locale: locale), Copy.engineLogsDetail(bundle: bundle, locale: locale), places.engineLogs, .reveal),
            file("startLog", Copy.engineStartLogTitle(bundle: bundle, locale: locale), Copy.engineStartLogDetail(bundle: bundle, locale: locale), places.engineStartLog, .open),
        ]),
    ]
}
