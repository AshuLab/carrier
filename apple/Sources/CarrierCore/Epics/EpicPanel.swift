import Foundation

// The right panel of an epic as plain values: how its pull request, the comments left on it and its slices are on GitHub now.
// What happened and who did it is the timeline's; the view maps these one to one.

public struct EpicPanel: Equatable {
    public enum Mark: Equatable { case good, bad, running, waiting }

    /// With a `url` the whole row is one link.
    public struct Row: Equatable {
        public var mark: Mark?
        public var title: String
        public var detail: String?
        public var value: String?
        public var url: String?
    }

    public struct Slices: Equatable {
        public var done: Int
        public var total: Int
        /// The ones under way.
        public var rows: [Row]
    }

    /// Draft, open, merged, closed or not yet; nil while it is not known.
    public var state: String?
    public var pullRequest: [Row]
    /// Stands in for the rows of a pull request that is not open yet or not read.
    public var line: String?
    /// The unresolved ones, in GitHub's order.
    public var comments: [Row]
    /// The pull request has more comments than the engine reads.
    public var partial: Bool
    /// nil for an epic with none.
    public var slices: Slices?
    /// When GitHub was read; nil when it is not known.
    public var read: String?
}

public func epicPanel(
    _ subject: EpicSubject, reply: EpicReply?, off: Bool = false, now: Int, time: TimeFormat = .stored(), bundle: Bundle? = nil, locale: Locale = .current
) -> EpicPanel {
    var active: PanelEpic?
    var ended: PanelSnapshot.FinishedEpic?
    if case .active(let epic) = subject { active = epic }
    if case .ended(let epic) = subject { ended = epic }
    let working = active?.status == .running && off == false

    let all = (reply?.slices ?? []).filter { $0.state != "skipped" }.sorted { $0.number < $1.number }
    let counts = all.isEmpty ? active?.slices.map { ($0.done, $0.total) } : (all.filter { $0.state == "closed" }.count, all.count)
    let slices = counts.flatMap { done, total in
        total == 0 ? nil : EpicPanel.Slices(done: done, total: total, rows: ended != nil ? [] : all.filter { $0.state == "in_progress" }.map { slice in
            EpicPanel.Row(
                mark: working ? .running : .waiting, title: slice.title,
                detail: "#\(slice.number)" + (working ? " · \(slice.activity ?? Copy.epicsWorking(bundle: bundle, locale: locale))" : ""),
                url: "https://github.com/\(subject.repo)/" + (slice.prNumber.map { "pull/\($0)" } ?? "issues/\(slice.number)")
            )
        })
    }

    let pull = reply?.pr
    let url = epicHeader(subject, reply: reply, off: off, now: now, bundle: bundle, locale: locale).prURL
    var state: Copy.EpicsPanelPrState?
    var rows: [EpicPanel.Row] = []
    var line: String?
    if let pull {
        state = switch pull.state {
        case "merged": .merged
        case "closed": .closed
        default: ended?.status == .merged ? .merged : pull.draft ? .draft : .open
        }
        rows.append(checksRow(pull, url: url, live: off == false && ended == nil, bundle: bundle, locale: locale))
        // GitHub says nothing of the conflicts of one that is not open
        if state == .open || state == .draft {
            let conflicts: EpicPanel.Row = switch pull.mergeState.uppercased() {
            case "DIRTY": .init(mark: .bad, title: Copy.epicsPanelConflicts(bundle: bundle, locale: locale))
            case "UNKNOWN": .init(mark: .waiting, title: Copy.epicsPanelConflictsUnknown(bundle: bundle, locale: locale))
            default: .init(mark: .good, title: Copy.epicsPanelNoConflicts(bundle: bundle, locale: locale))
            }
            rows.append(conflicts)
        }
        if let files = pull.files {
            rows.append(.init(title: Copy.epicsPanelFiles(bundle: bundle, locale: locale), value: "\(files)", url: url.map { $0 + "/files" }))
        }
    } else if url != nil {
        line = Copy.epicsPanelPrUnread(bundle: bundle, locale: locale)
    } else {
        state = Copy.EpicsPanelPrState.none
        let over = switch subject {
        case .finished, .ended: true
        case .active, .queued: false
        }
        line = over
            ? Copy.epicsPanelPrNone(bundle: bundle, locale: locale)
            : slices.map { Copy.epicsPanelPrAfterSlices(count: $0.total, bundle: bundle, locale: locale) } ?? Copy.epicsPanelPrAfterBuild(bundle: bundle, locale: locale)
    }

    let comments = (reply?.threads ?? []).filter { $0.resolved == false }.map { thread in
        let place = thread.line.map { "\(thread.path):\($0)" } ?? thread.path
        let name = thread.author ?? Copy.epicsThreadUnknown(bundle: bundle, locale: locale)
        let author = thread.bot ? Copy.epicsThreadBot(name: name, bundle: bundle, locale: locale) : name
        return EpicPanel.Row(
            mark: .waiting, title: thread.firstLine.isEmpty ? place : plainForQuote(thread.firstLine), detail: thread.firstLine.isEmpty ? author : "\(place) · \(author)", url: thread.url
        )
    }
    let readAt = pull == nil ? all.map(\.readAt).max() : pull?.readAt
    return EpicPanel(
        state: state.map { Copy.epicsPanelPrState(state: $0, bundle: bundle, locale: locale) }, pullRequest: rows, line: line, comments: comments,
        partial: reply?.threadsTruncated == true, slices: slices,
        read: readAt.map { Copy.epicsPanelRead(when: agoLine($0, now: now, time: time, bundle: bundle, locale: locale), bundle: bundle, locale: locale) }
    )
}

private func checksRow(_ pull: EpicReply.PullRequest, url: String?, live: Bool, bundle: Bundle?, locale: Locale) -> EpicPanel.Row {
    let link = url.map { $0 + "/checks" }
    guard let checks = pull.checks, checks.passing + checks.failing + checks.pending > 0 else {
        return .init(mark: .waiting, title: Copy.epicsPanelChecksNone(bundle: bundle, locale: locale))
    }
    if checks.failing > 0 {
        let names = pull.failing ?? []
        let shown = names.prefix(2).joined(separator: ", ")
        let detail = names.count > 2 ? Copy.epicsPanelMoreNames(names: shown, count: names.count - 2, bundle: bundle, locale: locale) : shown
        return .init(mark: .bad, title: Copy.epicsPanelChecksFail(count: checks.failing, bundle: bundle, locale: locale), detail: detail.isEmpty ? nil : detail, url: link)
    }
    if checks.pending > 0 { return .init(mark: live ? .running : .waiting, title: Copy.epicsPanelChecksRun(count: checks.pending, bundle: bundle, locale: locale), url: link) }
    return .init(mark: .good, title: Copy.epicsPanelChecksPass(count: checks.passing, bundle: bundle, locale: locale), url: link)
}
