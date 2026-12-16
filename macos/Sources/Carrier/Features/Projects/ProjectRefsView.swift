import CarrierCore
import CarrierUI
import SwiftUI

/// One category's screen (docs/macos/projects.md): a search over every name, its disk, its worktrees and its branches a page at a time, and what Clean up takes of it.
struct ProjectRefsView: View {
    @Bindable var model: ProjectRefsModel
    let category: RefCategory
    let readOnly: String?
    let local: Bool
    /// Opens the screen of another category, where the search found more.
    let open: (RefCategory) -> Void

    @State private var pending: PendingRefQuestion?

    var body: some View {
        let reply = model.reply(category)
        let rows = model.rows(category)
        Group {
            SettingsGroup(title: "", card: false) { GlassSearchField(text: $model.query, prompt: Copy.projectsRefsSearch()) }
            SettingsGroup(title: Copy.projectsRefsDisk(), footer: category.about(), accessory: {
                CheckAgainButton(skin: .text, checking: model.checkingAgain, failed: model.checkFailed) { Task { await model.checkAgain(category) } }
            }) {
                ProjectTotalRow(
                    bytes: reply.flatMap { model.total($0.count(category).worktrees) }, detail: refHoldsWords(worktrees: reply?.count(category).worktrees.count ?? 0, branches: reply?.count(category).branches ?? 0),
                    freed: model.freed[category] ?? 0)
            }
            .problem(model.problem)
            if let reply {
                if rows.isEmpty {
                    SettingsGroup(title: "") {
                        SettingsTabRow(title: model.query.isEmpty ? Copy.projectsRefsEmpty() : Copy.projectsRefsNoMatch(), detail: "", first: true) { EmptyView() }
                    }
                } else {
                    groups(rows, total: reply.total)
                }
                others(reply)
                // hidden while searching, and while many go: what it takes is being taken
                if model.query.isEmpty, model.bulk?.running != true || model.bulk?.quiet != true {
                    ProjectFinishedGroup(model: model, scope: category, readOnly: readOnly) { pending = $0 }
                }
            } else if model.problem == nil {
                SettingsGroup(title: Copy.projectsRefsWorktrees()) { skeleton }
                SettingsGroup(title: Copy.projectsRefsBranches()) { skeleton }
            }
        }
        .refDialog($pending, model: model, scope: category)
        .onAppear { model.enter() }
        .task(id: model.query) {
            // a moment after the last letter, so typing asks once
            if model.query.isEmpty == false { try? await Task.sleep(for: .milliseconds(200)) }
            guard Task.isCancelled == false else { return }
            model.limit = ProjectRefsModel.page
            await model.load(category)
        }
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            ForEach(0..<3, id: \.self) { index in
                VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                    SkeletonBar(width: [180, 240, 150][index], height: 12)
                    SkeletonBar(width: 90, height: 10)
                }
            }
        }
        .padding(.vertical, Tokens.Space.s10).frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct Section: Identifiable {
        let title: String
        let rows: [ProjectRef]
        var id: String { title }
    }

    /// Epics by their epic; the others, worktrees and then branches.
    private func sections(_ rows: [ProjectRef]) -> [Section] {
        if category == .epics {
            var order: [String] = []
            for ref in rows where order.contains(ref.feature ?? "") == false { order.append(ref.feature ?? "") }
            return order.map { feature in Section(title: feature, rows: rows.filter { ($0.feature ?? "") == feature }) }
        }
        return [
            Section(title: Copy.projectsRefsWorktrees(), rows: rows.filter { $0.place == .worktree }),
            Section(title: Copy.projectsRefsBranches(), rows: rows.filter { $0.place != .worktree }),
        ].filter { $0.rows.isEmpty == false }
    }

    @ViewBuilder private func groups(_ rows: [ProjectRef], total: Int) -> some View {
        let sections = sections(rows)
        let hidden = total - (model.reply(category)?.refs.count ?? 0)
        ForEach(sections) { section in
            SettingsGroup(title: section.title) {
                ForEach(Array(section.rows.enumerated()), id: \.element.id) { offset, ref in
                    ProjectRefRow(ref: ref, model: model, first: offset == 0, pickable: true, readOnly: readOnly, local: local) { asked in
                        pending = PendingRefQuestion(question: refQuestion(asked, defaultBranch: model.defaultBranch), refs: [asked])
                    }
                }
                if section.id == sections.last?.id, hidden > 0 {
                    SettingsTabRow(title: Copy.projectsRefsShowing(shown: total - hidden, total: total), detail: "") {
                        Button(Copy.projectsRefsShowMore(count: min(hidden, ProjectRefsModel.page))) { Task { await model.showMore(category) } }
                            .buttonStyle(CarrierButtonStyle())
                    }
                }
            }
        }
    }

    @ViewBuilder private func others(_ reply: ProjectRefsReply) -> some View {
        let elsewhere = model.query.isEmpty ? [] : RefCategory.allCases.filter { $0 != category && reply.matching($0) > 0 }
        if elsewhere.isEmpty == false {
            SettingsGroup(title: "") {
                ForEach(Array(elsewhere.enumerated()), id: \.element) { offset, other in
                    SettingsTabRow(title: Copy.projectsRefsMatches(count: reply.matching(other), category: other.title()), detail: "", first: offset == 0) {
                        Button(Copy.projectsRefsShow()) {
                            model.carryQuery()
                            open(other)
                        }
                        .buttonStyle(CarrierButtonStyle())
                    }
                }
            }
        }
    }
}
