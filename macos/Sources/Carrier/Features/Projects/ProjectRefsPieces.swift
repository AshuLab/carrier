import CarrierCore
import CarrierUI
import SwiftUI

// What the project's page and its screens of worktrees and branches share: the question before something goes, the total's row, "Finished work", and the bar and the toast over the page.

/// A question waiting for its answer, with what its removals are of (nil for several, which the model knows).
struct PendingRefQuestion: Identifiable {
    let question: RefQuestion
    var refs: [ProjectRef]?
    var id: String { question.title + question.message }
}

extension View {
    /// The system's dialog, one button for each answer.
    func refDialog(_ pending: Binding<PendingRefQuestion?>, model: ProjectRefsModel, scope: RefCategory?) -> some View {
        confirmationDialog(
            pending.wrappedValue?.question.title ?? "", isPresented: Binding(get: { pending.wrappedValue != nil }, set: { if $0 == false { pending.wrappedValue = nil } }),
            titleVisibility: .visible, presenting: pending.wrappedValue
        ) { asked in
            ForEach(asked.question.answers, id: \.title) { answer in
                Button(answer.title, role: .destructive) { model.remove(answer, scope: scope, refs: asked.refs) }
            }
            Button(Copy.projectsCancel(), role: .cancel) {}
        } message: { asked in
            Text(asked.question.message)
        }
    }
}

/// The disk taken by what the screen shows: the number counts down as folders go.
struct ProjectTotalRow: View {
    let bytes: Int?
    let detail: String
    var freed = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SettingsTabRow(title: Copy.projectsTotal(), detail: freed > 0 ? "" : detail, first: true, below: freed > 0 ? AnyView(Text(Copy.projectsRefsFreed(size: formatDiskSize(freed))).scaledFont(11).foregroundStyle(.green)) : nil) {
            Text(bytes.map(formatDiskSize) ?? "—").fontWeight(.medium).monospacedDigit()
                .contentTransition(.numericText())
                .animation(reduceMotion ? nil : .easeOut(duration: 0.7), value: bytes)
        }
    }
}

/// A row while its list is being read: the real row's own shape, greyed, so nothing moves when the rows arrive.
struct ProjectRefPlaceholder: View {
    var index = 0
    var first = false
    var box = false

    var body: some View {
        // never read: only its lengths show
        let words = { (length: Int) in String(repeating: "x", count: length) }
        SettingsTabRow(
            title: words([17, 12, 21][index % 3]), detail: words(19), first: first, mono: true, leading: box ? AnyView(CheckMarkBox(on: false)) : nil,
            below: AnyView(Text(words([24, 30, 18][index % 3])).scaledFont(11.5, design: .monospaced))
        ) { EmptyView() }
            .redacted(reason: .placeholder)
            .accessibilityHidden(true)
    }
}

/// "Finished work": what Clean up takes, and what the last one did.
struct ProjectFinishedGroup: View {
    let model: ProjectRefsModel
    let scope: RefCategory?
    let readOnly: String?
    let ask: (PendingRefQuestion) -> Void

    var body: some View {
        let finished = model.finished(scope) ?? []
        let report = model.bulk.flatMap { $0.scope == scope && $0.running == false ? $0 : nil }
        if finished.isEmpty == false || report != nil {
            SettingsGroup(title: Copy.projectsRefsFinished()) {
                if finished.isEmpty == false {
                    SettingsTabRow(title: Copy.projectsRefsFinishedTitle(branch: model.defaultBranch ?? "main"), detail: finishedWords(finished, size: model.size(of: finished)), first: true) {
                        Button { ask(PendingRefQuestion(question: cleanUpQuestion(finished, defaultBranch: model.defaultBranch))) } label: { Text(Copy.projectsCleanUp()) }
                            .buttonStyle(CarrierButtonStyle())
                            .disabled(readOnly != nil || model.bulk?.running == true).help(readOnly ?? "")
                    }
                }
                if let report {
                    SettingsTabRow(title: Copy.projectsLastCleanUp(), detail: model.report(report), first: finished.isEmpty, wrapsDetail: true) { EmptyView() }
                }
            }
        }
    }
}

/// Over the page: what is picked, or how far a removal of many is, and the word at its end.
struct ProjectRefsOverlay: View {
    let model: ProjectRefsModel
    /// The screen whose rows can be picked; nil on the summary.
    let scope: RefCategory?

    @State private var pending: PendingRefQuestion?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How the bar and the word come in and leave: up from the window's edge, or only a fade with Reduce Motion.
    private var rise: AnyTransition { reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity) }

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            if let toast = model.toast {
                Toast(toast).padding(.bottom, Tokens.Space.s8).transition(rise)
                    .task(id: toast) {
                        try? await Task.sleep(for: .seconds(4))
                        if Task.isCancelled == false { model.dismissToast() }
                    }
            }
            // the room under it is the bar's own, so with nothing to show nothing is taken from the page
            if barShows { bar.padding(.bottom, Tokens.Space.s14).transition(rise) }
        }
        .frame(maxWidth: .infinity)
        .animation(.smooth(duration: 0.25), value: model.toast)
        .animation(.smooth(duration: 0.25), value: barShows)
        .refDialog($pending, model: model, scope: scope)
    }

    private var counting: BulkRemoval? { model.bulk.flatMap { $0.running && $0.total > 1 ? $0 : nil } }
    private var barShows: Bool { counting != nil || scope != nil && model.picked.isEmpty == false }

    @ViewBuilder private var bar: some View {
        if let bulk = counting {
            FloatingActionBar(title: Copy.projectsRefsRemovingOf(done: min(bulk.total, bulk.done + bulk.failed + 1), total: bulk.total), name: Copy.projectsRefsSelection(), actions: [])
        } else if let scope, model.picked.isEmpty == false {
            selection(scope)
        }
    }

    private func selection(_ scope: RefCategory) -> FloatingActionBar {
        let hidden = model.picked.subtracting(model.rows(scope).map(\.id)).count
        let all = model.pickableIds(scope)
        var title = Copy.projectsRefsSelected(count: model.picked.count)
        if hidden > 0 { title += " · " + Copy.projectsRefsNotShown(count: hidden) }
        var actions: [FloatingActionBar.Action] = []
        if all.contains(where: { model.picked.contains($0) == false }) { actions.append(.init(Copy.projectsRefsSelectAll(count: all.count)) { model.pickAll(scope) }) }
        actions.append(.init(Copy.projectsRefsRemoveSelected(), icon: .trash) {
            Task { if let question = await model.askPicked() { pending = PendingRefQuestion(question: question) } }
        })
        return FloatingActionBar(
            title: model.checkingPicked ? Copy.projectsRefsCheckingPicked() : title, name: Copy.projectsRefsSelection(), actions: model.checkingPicked ? [] : actions,
            closeName: Copy.projectsRefsClearSelection(), close: model.clearPicked)
    }
}
