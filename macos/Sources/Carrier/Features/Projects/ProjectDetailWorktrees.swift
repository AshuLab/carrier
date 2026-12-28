import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

// The Worktrees and disk group of a project's screen (a summary: each category opens its own screen, `ProjectRefsView`) and what deleting the project from disk asks.

extension ProjectDetailView {
    /// The worktrees and branches of this project, kept by its host's model so a removal goes on after the page closes.
    var refs: ProjectRefsModel { model.refs(of: row.path) }

    /// The total and its bar, the main clone, one row for each category that opens its screen, and Finished work.
    @ViewBuilder var worktreesGroup: some View {
        let refs = refs
        let figure = model.disk[hostFolder(row.path, home: model.home)]
        let measuring = model.measuring.contains(hostFolder(row.path, home: model.home))
        SettingsGroup(title: Copy.projectsWorktreesTitle(), accessory: {
            CheckAgainButton(skin: .text, checking: refs.checkingAgain, failed: refs.checkFailed) { Task { await refs.checkAgain(nil) } }
        }) {
            ProjectTotalRow(bytes: refs.total() ?? figure?.bytes, detail: diskTotalWords(figure, measuring: measuring, now: Date()), freed: refs.freedTotal)
            let parts = diskParts(refs)
            if diskShares(parts).isEmpty == false {
                DiskBar(shares: diskShares(parts), color: diskColor)
                    .padding(.vertical, Tokens.Space.s10).frame(maxWidth: .infinity)
                    .overlay(alignment: .top) { SettingsDivider() }
            } else if refs.reply(nil) == nil, refs.problem == nil {
                SkeletonBar(height: 8).padding(.vertical, Tokens.Space.s10).overlay(alignment: .top) { SettingsDivider() }
            }
            if let reply = refs.reply(nil), let main = refs.main {
                ProjectRefRow(ref: main, model: refs, local: model.hostIsHere, dot: diskColor("main")) { asked in
                    pendingRef = PendingRefQuestion(question: refQuestion(asked, defaultBranch: refs.defaultBranch), refs: [asked])
                }
                ForEach(RefCategory.allCases, id: \.self) { category in
                    categoryRow(category, reply: reply, refs: refs)
                }
            } else if refs.problem == nil {
                ProjectRefPlaceholder()
                ForEach(RefCategory.allCases, id: \.self) { category in
                    NavigationRow(title: category.title(), detail: String(repeating: "x", count: 22), action: {}) { EmptyView() }
                        .redacted(reason: .placeholder)
                        .disabled(true)
                }
            }
        }
        .problem(refs.problem)
        ProjectFinishedGroup(model: refs, scope: nil) { pendingRef = $0 }
    }

    private func categoryRow(_ category: RefCategory, reply: ProjectRefsReply, refs: ProjectRefsModel) -> some View {
        let count = reply.count(category)
        let checked = refs.rows(nil).filter { $0.category == category }
        let safe = (refs.finished(nil) ?? []).filter { $0.category == category }.count
        let unsaved = checked.filter { $0.check?.verdict == .unsaved }.count
        let going = refs.jobs.values.filter { $0.busy && $0.ref.category == category }.count
        var words = [refHoldsWords(worktrees: count.worktrees.count, branches: count.branches)]
        if safe > 0 { words.append(Copy.projectsRefsSafeCount(count: safe)) }
        if unsaved > 0 { words.append(Copy.projectsRefsUnsavedCount(count: unsaved)) }
        if going > 0 { words.append(Copy.projectsRefsRemovingCount(count: going)) }
        return NavigationRow(title: category.title(), detail: words.joined(separator: " · "), action: { openRefs(category) }) {
            HStack(spacing: Tokens.Space.s6) {
                Circle().fill(diskColor(category.rawValue)).frame(width: 7, height: 7).accessibilityHidden(true)
                Text(refs.total(count.worktrees).flatMap { $0 > 0 ? formatDiskSize($0) : nil } ?? "—").scaledFont(12).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    /// The bar's parts: the main clone, then each category.
    private func diskParts(_ refs: ProjectRefsModel) -> [(id: String, bytes: Int)] {
        guard let reply = refs.reply(nil), let main = refs.main?.path else { return [] }
        return [("main", refs.total([main]) ?? 0)] + RefCategory.allCases.map { ($0.rawValue, refs.total(reply.count($0).worktrees) ?? 0) }
    }

    /// The main clone the theme's accent, then one colour for each category.
    private func diskColor(_ id: String) -> Color {
        switch RefCategory(rawValue: id) {
        case .sessions: .teal
        case .epics: .orange
        case .other: .pink
        case nil: theme.accent
        }
    }

    /// The question or refusal that stops deleting a project from disk: `canConfirm` when it is unsaved work the person may accept, and not when it is a session that is open or a failure.
    struct DeletionAsk {
        let title: String
        let message: String
        var canConfirm = false
    }

    /// Deletes the folder on a host that is not This Mac, which refuses while anything in it is not saved and touches nothing then.
    func deleteOnHost() async {
        await deleting {
            let blockers = try await model.deleteFolderOnHost(path: row.path)
            if blockers.isEmpty {
                close()
            } else {
                deletionAsk = DeletionAsk(title: Copy.projectsCannotDeleteYet(name: row.name), message: Copy.projectsDeleteBlocked(blockers: blockers.joined(separator: "\n")))
            }
        }
    }

    /// Asks the host again just now (`deletionCheck`) and goes on only when nothing refuses and the unsaved work, if any, was confirmed; a failed move leaves everything where it was.
    func deleteFromDisk(confirmed: Bool) async {
        await deleting {
            let (check, folders) = try await model.deletionCheck(of: row.path)
            if check.canGoOn == false {
                deletionAsk = DeletionAsk(title: Copy.projectsCannotDeleteYet(name: row.name), message: Copy.projectsCannotDeleteMessage(refusals: check.refusals.joined(separator: "\n")))
            } else if check.needsConfirmation && confirmed == false {
                deletionAsk = DeletionAsk(title: Copy.projectsUnsavedTitle(name: row.name), message: Copy.projectsUnsavedMessage(unsaved: check.unsaved.joined(separator: "\n")), canConfirm: true)
            } else {
                try await model.deleteFromDisk(path: row.path, worktrees: folders)
                close()
            }
        }
    }

    /// Runs a delete and says why one that failed left everything where it was.
    private func deleting(_ delete: () async throws -> Void) async {
        deleting = true
        defer { deleting = false }
        do {
            try await delete()
        } catch ControlError.remote(let refusal) {
            deletionAsk = DeletionAsk(title: Copy.projectsNotDeleted(name: row.name), message: refusal.shown())
        } catch let error as ProjectTrashError {
            deletionAsk = DeletionAsk(title: Copy.projectsNotDeleted(name: row.name), message: error.words)
        } catch {
            deletionAsk = DeletionAsk(title: Copy.projectsNotDeleted(name: row.name), message: Copy.projectsHostNoAnswerNothingDeleted())
        }
    }
}

extension WorktreeVerdict.Tone {
    /// The accent for what is going on, warning for work held nowhere else, success for what can go, neutral for the rest.
    var badge: BadgeTone {
        switch self {
        case .accent: .accent
        case .warning: .warning
        case .success: .success
        case .neutral: .neutral
        }
    }
}
