import CarrierCore
import CarrierUI
import SwiftUI

/// A step's whole output or whole diff (what "See all" opens), pushed on the navigation over the chat, which stays under it with its place and what was open: the command or the file in the bar and, under it, how it ended, how many lines and how long;
/// the text (`StepText`) numbered, with long lines that scroll sideways; a find that counts, goes to the next and the previous and marks them; and Copy all.
/// The step is read from the model while it runs, so an output that arrives (or grows) is in the view without the person doing anything, and the text they are reading does not move.
struct StepDetailScreen: View {
    let route: StepRoute
    @State private var call: ToolCall
    @State private var document: StepDocument?
    @State private var revision = 0
    @State private var finder = StepFinder()
    @State private var finding = false
    @State private var copied = false
    @State private var handle = StepTextHandle()
    @FocusState private var focused: Bool

    init(route: StepRoute) {
        self.route = route
        _call = State(initialValue: route.call)
    }

    /// What makes the text another one: the way the step ended and how much of it there is.
    private struct Version: Hashable {
        let status: CallStatus
        let output: Int
        let diff: Int
    }

    var body: some View {
        // while the step runs it is read from the model; once it ended there is nothing to follow
        let live = call.status == .running ? route.model.call(inRow: route.row, id: call.id) : nil
        let shown = document ?? StepDocument(lines: [], isDiff: call.diff.isEmpty == false)
        let header = StepHeader(call, document: shown)
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemBackground).ignoresSafeArea())
            .safeAreaInset(edge: .top, spacing: 0) { if shown.isCut { cutNote } }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if finding { StepFindBar(finder: finder, focus: $focused, close: closeFind).padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8) }
            }
            .navigationTitle(header.title)
            .navigationSubtitle(header.subtitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { toggleFind() } label: { Glyph(.search, size: 18) }
                        .accessibilityLabel(Copy.phoneStepFind())
                        .accessibilityAddTraits(finding ? .isSelected : [])
                        .disabled(shown.lines.isEmpty)
                    Button(action: copyAll) { Glyph(copied ? .check : .copy, size: 18) }
                        .accessibilityLabel(Copy.phoneStepCopyAll())
                        .disabled(call.wholeText == nil)
                        .sensoryFeedback(.success, trigger: copied) { _, now in now }
                }
            }
            .onChange(of: live) { _, now in if let now { call = now } }
            .onChange(of: finder.moves) { _, _ in announce() }
            .task(id: Version(status: call.status, output: call.output.count, diff: call.diff.count)) { await build() }
            .task(id: call.status == .running) { await keepReading() }
            .task { await play() }
    }

    @ViewBuilder private var content: some View {
        if let document {
            if document.lines.isEmpty {
                Text(call.status == .running ? Copy.chatCallRunningDots() : Copy.chatCallNoOutput()).scaledFont(15).foregroundStyle(.secondary)
            } else {
                StepText(document: document, revision: revision, matches: finder.matches, current: finder.current, moves: finder.moves, handle: handle)
            }
        } else {
            ProgressView().accessibilityLabel(Copy.phoneStepReading())
        }
    }

    /// What the server left out: said once at the top, where the person starts, and again on the line where the text is cut.
    private var cutNote: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s8) {
            Glyph(.warning, size: 13).foregroundStyle(.orange).accessibilityHidden(true)
            Text(Copy.phoneStepCut()).scaledFont(13).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s8)
        .background(Color.orange.opacity(0.12), ignoresSafeAreaEdges: [])
        .accessibilityElement(children: .combine)
    }

    // MARK: the text

    /// Makes the text off the main thread: a step of tens of thousands of lines is not made while the screen slides in.
    private func build() async {
        let (output, diff) = (call.output, call.diff)
        let session = call.session == nil ? nil : (call.sessionDetail ?? "")
        let made = await Task.detached(priority: .userInitiated) { StepDocument.make(output: output, diff: diff, session: session) }.value
        guard Task.isCancelled == false else { return }
        document = made
        revision += 1
        finder.use(made.lines)
        StepMeter.shown(lines: made.lines.count)
    }

    /// The conversation under this view is not read while this one covers it, so a step that is still running asks the host for what happened until it ends.
    // shortcut: asks every 2 s instead of following the host's notices, because two `run()` of one model at once (this one and the chat's, while the push or the pop slides) undo each other's subscription; give the model one counted reader if more views need it
    private func keepReading() async {
        while call.status == .running, Task.isCancelled == false {
            try? await Task.sleep(for: .seconds(2))
            guard Task.isCancelled == false else { return }
            await route.model.poll()
        }
    }

    // MARK: the bar

    private func toggleFind() {
        if finding { closeFind() } else {
            finding = true
            focused = true
            // the first match is the one at or below what the person sees
            finder.start(at: handle.firstLine)
        }
    }

    private func closeFind() {
        focused = false
        finding = false
        finder.close()
    }

    private func copyAll() {
        guard let text = call.wholeText else { return }
        UIPasteboard.general.string = text
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }

    /// VoiceOver says which match the person is on when they move to another.
    private func announce() {
        guard finding, finder.matches.isEmpty == false else { return }
        AccessibilityNotification.Announcement(finder.countText()).post()
    }

    // MARK: fixture mode

    /// Fixture mode's flags (`StepFixture`): what a person would do in this view, done with no tapping.
    private func play() async {
        guard let fixture = StepFixture.current else { return }
        while document == nil, Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(50)) }
        try? await Task.sleep(for: .milliseconds(400))
        if fixture.grow { await grow() }
        if let line = fixture.line { handle.scroll(toLine: line) }
        if let query = fixture.find {
            finding = true
            let began = CACurrentMediaTime()
            finder.query = query
            // the main thread is free while it looks: how long the answer took, and how many times the main thread answered meanwhile
            var ticks = 0
            while finder.searching, Task.isCancelled == false {
                try? await Task.sleep(for: .milliseconds(5))
                ticks += 1
            }
            StepMeter.write(String(format: "find \"%@\" matches=%d took=%.0fms mainThreadTicks=%d", query, finder.matches.count, (CACurrentMediaTime() - began) * 1000, ticks))
            for _ in 0..<fixture.next { finder.step(1) }
        }
        if let speed = fixture.scroll {
            try? await Task.sleep(for: .seconds(1))
            await handle.play(speed: speed)
        }
    }

    /// A text that grows by itself, a few lines every moment, as the output of a step that is still being written would: the view's own check that what the person reads stays where it is.
    private func grow() async {
        var lines = (1...60).map { "line \($0) of an output that is still being written, with the word retry in some of them" }
        for round in 0..<300 {
            guard Task.isCancelled == false else { return }
            try? await Task.sleep(for: .milliseconds(150))
            lines += (0..<4).map { "line \(lines.count + $0 + 1) written at round \(round)" }
            let made = StepDocument.output(lines)
            document = made
            revision += 1
            finder.use(made.lines)
        }
    }
}

/// The bar at the foot while the person finds: the field, how many matches there are and which one is on, and the way to the next and the previous. Return goes to the next. A glass bar, as the controls are.
private struct StepFindBar: View {
    @Bindable var finder: StepFinder
    var focus: FocusState<Bool>.Binding
    let close: () -> Void

    var body: some View {
        let count = finder.countText()
        HStack(spacing: Tokens.Space.s4) {
            Glyph(.search, size: 15).foregroundStyle(.secondary).accessibilityHidden(true).padding(.leading, Tokens.Space.s8)
            TextField("", text: $finder.query, prompt: Text(Copy.phoneStepFind()))
                .focused(focus)
                .submitLabel(.search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .writingToolsBehavior(.disabled)
                .onSubmit {
                    finder.step(1)
                    focus.wrappedValue = true
                }
                .accessibilityLabel(Copy.phoneStepFind())
            if finder.searching { ProgressView().controlSize(.small) }
            Text(count).scaledFont(13).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).fixedSize()
                .accessibilityLabel(count).accessibilityAddTraits(.updatesFrequently)
            button(.chevronUp, Copy.pieceFindPrevious()) { finder.step(-1) }
            button(.chevronDown, Copy.pieceFindNext()) { finder.step(1) }
            button(.close, Copy.pieceFindClose(), action: close)
        }
        .padding(.horizontal, Tokens.Space.s4)
        .frame(minHeight: 48)
        .glassSurface(.regular.interactive(), flat: Color(.secondarySystemBackground), in: Capsule())
        .accessibilityElement(children: .contain)
    }

    private func button(_ icon: AppIcon, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Glyph(icon, size: 16).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .disabled(icon != .close && finder.matches.isEmpty)
            .accessibilityLabel(name)
    }
}
