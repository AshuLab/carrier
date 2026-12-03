import CarrierCore
import CarrierUI
import SwiftUI

/// The button beside a stage's title in the Skills group: it opens the stage's sheet, and when the sheet closes the focus comes back to the button.
/// The sheet is presented by `open`, which the page also sets from the other ways in (the picker's New skill, the sentence's Create, the group's New skill).
struct StageInfoButton<Sheet: View>: View {
    let guide: SkillGuide
    @Binding var open: Bool
    @ViewBuilder let sheet: Sheet
    @FocusState private var focused: Bool

    var body: some View {
        IconButton(icon: .info, name: Copy.rolesGuideOpen(stage: guide.title), pressed: open) { open = true }
            .focused($focused)
            .sheet(isPresented: $open, onDismiss: { focused = true }) { sheet.themed() }
    }
}

/// The info button of a screen that only reads (a read-only extra reviewer's): its own sheet, which has no steps after the first.
struct StageInfoReader: View {
    let guide: SkillGuide
    @State private var open = false

    var body: some View { StageInfoButton(guide: guide, open: $open) { SkillSheet(guide: guide, model: nil) } }
}

/// The sheet of a stage: how it fits (what a stage gives the agent, what the person's skill does and what Carrier expects back) and, when the engine can create a skill (`model` is not nil), the two steps after it: writing the skill
/// and a summary that ends in Create and use. Without a model it only reads and closes (Escape or the close button); nothing is written until the last step's button.
struct SkillSheet: View {
    let guide: SkillGuide
    @State private var model: NewSkillSheet?
    @State private var showsFile = false
    @FocusState private var nameFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(guide: SkillGuide, model: NewSkillSheet?) {
        self.guide = guide
        _model = State(initialValue: model)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s14) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.s14) {
                    switch model?.step ?? .fits {
                    case .fits: fits
                    case .write: if let model { writing(model) }
                    case .create: if let model { summary(model) }
                    }
                }
            }
            if let model { footer(model) }
        }
        .padding(Tokens.Space.s20)
        .windowSheetSize(maxWidth: 620)
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: Tokens.Space.s12) {
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(Copy.rolesGuideStep(step: model?.step.rawValue ?? 1, count: 3, name: stepName)).sectionLabel()
                Text(guide.title).scaledFont(15, weight: .semibold).accessibilityAddTraits(.isHeader)
                Text(guide.detail).scaledFont(12).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            IconButton(icon: .close, name: Copy.rolesGuideClose()) { dismiss() }.keyboardShortcut(.cancelAction)
        }
    }

    private var stepName: String {
        switch model?.step ?? .fits {
        case .fits: Copy.rolesGuideFits()
        case .write: Copy.rolesNewStepName(which: .write)
        case .create: Copy.rolesNewStepName(which: .create)
        }
    }

    // Step 1

    @ViewBuilder private var fits: some View {
        Text(Copy.rolesGuideLead()).scaledFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        SkillGuideBoxes(boxes: guide.boxes)
    }

    // Step 2

    private func writing(_ model: NewSkillSheet) -> some View {
        @Bindable var model = model
        let nameWords = model.nameWords()
        let descriptionWords = model.descriptionWords()
        let instructionsWords = model.instructionsWords()
        return VStack(alignment: .leading, spacing: Tokens.Space.s14) {
            if case .refused(let words) = model.outcome { ProblemLine(text: words).textSelection(.enabled) }
            SettingsTabCard {
                SettingsStackedRow(title: Copy.rolesNewName(), detail: Copy.rolesNewNameDetail(), first: true) {
                    field(problem: nameWords) {
                        TextField(Copy.rolesNewNamePrompt(), text: $model.name).scaledFont(13, design: .monospaced).settingsField(focused: $nameFocused)
                            .accessibilityLabel(Copy.rolesNewName())
                            .onSubmit { model.next() }
                    }
                }
                SettingsStackedRow(title: Copy.rolesNewDescription(), detail: Copy.rolesNewDescriptionDetail()) {
                    field(problem: descriptionWords) {
                        TextField("", text: $model.description).scaledFont(13).settingsField().accessibilityLabel(Copy.rolesNewDescription())
                            .onSubmit { model.next() }
                    }
                }
                SettingsStackedRow(title: Copy.rolesNewInstructions(), detail: Copy.rolesNewInstructionsDetail()) {
                    field(problem: instructionsWords) {
                        TextEditor(text: $model.instructions).scaledFont(12, design: .monospaced).scrollContentBackground(.hidden).frame(height: 200)
                            .settingsField().writingToolsBehavior(.disabled).accessibilityLabel(Copy.rolesNewInstructions())
                    }
                }
            }
            hintsCard(model.hints, mentioned: model.hintsMentioned)
            DisclosureGroup(Copy.rolesNewFile(), isExpanded: $showsFile) {
                Text(model.file).scaledFont(11, design: .monospaced).foregroundStyle(.secondary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Tokens.Space.s10).settingsCard()
            }
            .scaledFont(12)
        }
        .onChange(of: model.name) { model.edited() }
        .onChange(of: model.description) { model.edited() }
        .onChange(of: model.instructions) { model.edited() }
        .onAppear { nameFocused = true }
    }

    /// A field with the words under it that say what is wrong, and the orange ring while something is.
    private func field<Content: View>(problem: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            content().environment(\.settingsInvalid, problem != nil)
            if let problem { ProblemLine(text: problem, size: 11).textSelection(.enabled) }
        }
    }

    /// Which of the things Carrier expects the text mentions: "n of m", and a mark for each, never a block.
    private func hintsCard(_ hints: [SkillHint], mentioned: Int) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            HStack {
                Text(Copy.rolesNewHintsTitle()).scaledFont(12.5, weight: .semibold).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(Copy.rolesNewHintsCount(found: mentioned, total: hints.count)).scaledFont(12).foregroundStyle(.secondary)
            }
            ForEach(hints) { hint in
                HStack(spacing: Tokens.Space.s8) {
                    if hint.mentioned { Disc(color: .green, mark: "", symbol: .check, size: 10) } else { Disc(color: .gray, mark: "", symbol: .dots, size: 10) }
                    Text(hint.text()).scaledFont(12).foregroundStyle(hint.mentioned ? .primary : .secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(hint.spoken())
            }
            Text(Copy.rolesNewHintsNote()).scaledFont(11).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Space.s12).settingsCard()
    }

    // Step 3

    private func summary(_ model: NewSkillSheet) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s14) {
            SettingsTabCard {
                SettingsTabRow(title: Copy.rolesNewSummary(which: .stage), detail: model.stageTitle, first: true) { EmptyView() }
                SettingsTabRow(title: Copy.rolesNewSummary(which: .name), detail: model.name, mono: true) { EmptyView() }
                SettingsTabRow(title: Copy.rolesNewSummary(which: .invoked), detail: model.invocation, mono: true) { EmptyView() }
                SettingsTabRow(title: Copy.rolesNewSummary(which: .written), detail: model.written, mono: true) { EmptyView() }
                SettingsTabRow(title: Copy.rolesNewSummary(which: .linked), detail: Copy.rolesNewLinked(), wrapsDetail: true) { EmptyView() }
            }
            Text(Copy.rolesNewLater()).scaledFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            outcome(model)
        }
    }

    @ViewBuilder private func outcome(_ model: NewSkillSheet) -> some View {
        switch model.outcome {
        case .idle:
            Text(Copy.rolesNewNothingYet()).scaledFont(12, weight: .medium)
        case .working:
            HStack(spacing: Tokens.Space.s8) { ProgressView().controlSize(.small); Text(Copy.rolesNewCreating()).scaledFont(12).foregroundStyle(.secondary) }
        case .ready:
            VStack(alignment: .leading, spacing: Tokens.Space.s4) {
                Label(Copy.rolesNewReady(name: model.name, stage: model.stageTitle), icon: .checkCircleFilled).scaledFont(12, weight: .medium).foregroundStyle(.green)
                Text(Copy.rolesNewReadyNote(invocation: model.invocation)).scaledFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .textSelection(.enabled).accessibilityElement(children: .combine)
        case .notListed(let path, let failed):
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                ProblemLine(text: Copy.rolesNewNotListed(path: path)).textSelection(.enabled)
                ForEach(failed, id: \.path) { link in ProblemLine(text: Copy.rolesNewLinkLine(path: link.path, error: link.error ?? "?"), size: 11).textSelection(.enabled) }
                if failed.isEmpty { Text(Copy.rolesNewNoLinkFailed()).scaledFont(12).foregroundStyle(.secondary) }
            }
        case .notChosen(let problem):
            ProblemLine(text: Copy.rolesNewNotChosen(stage: model.stageTitle, problem: problem)).textSelection(.enabled)
        case .failed(let words), .refused(let words):
            ProblemLine(text: words).textSelection(.enabled)
        }
    }

    // Buttons

    @ViewBuilder private func footer(_ model: NewSkillSheet) -> some View {
        let working = model.outcome == .working
        switch model.step {
        case .fits:
            // the three ways in, pinned under the boxes: leaving to pick a skill that exists, or starting from nothing or from the stage's template; each says what it does in its tip
            HStack {
                Button { dismiss() } label: { Label(Copy.rolesNewStartTitle(which: .existing), icon: .search).labelStyle(.titleAndIcon) }
                    .buttonStyle(SecondaryCapsuleButtonStyle()).help(Copy.rolesNewStartDetail(which: .existing)).accessibilityHint(Copy.rolesNewStartDetail(which: .existing))
                Spacer(minLength: 8)
                Button { model.start(from: false) } label: { Label(Copy.rolesNewStartTitle(which: .nothing), icon: .arrowRight).labelStyle(.titleAndIcon) }
                    .buttonStyle(SecondaryCapsuleButtonStyle()).help(Copy.rolesNewStartDetail(which: .nothing)).accessibilityHint(Copy.rolesNewStartDetail(which: .nothing))
                Button { model.start(from: true) } label: { Label(Copy.rolesNewStartTitle(which: .template), icon: .arrowRight).labelStyle(.titleAndIcon) }
                    .buttonStyle(PrimaryCapsuleButtonStyle()).help(Copy.rolesNewStartDetail(which: .template)).accessibilityHint(Copy.rolesNewStartDetail(which: .template))
            }
        case .write:
            HStack {
                Button { model.back() } label: { Label(Copy.rolesNewBack(), icon: .arrowLeft).labelStyle(.titleAndIcon) }.buttonStyle(SecondaryCapsuleButtonStyle())
                Spacer(minLength: 8)
                Button { model.next() } label: { Label(Copy.rolesNewContinue(), icon: .arrowRight).labelStyle(.titleAndIcon) }
                    .buttonStyle(PrimaryCapsuleButtonStyle()).disabled(model.canContinue == false)
            }
        case .create:
            HStack {
                switch model.outcome {
                case .ready, .notChosen:
                    Spacer(minLength: 8)
                    Button { dismiss() } label: { Label(Copy.rolesNewDone(), icon: .check).labelStyle(.titleAndIcon) }.buttonStyle(PrimaryCapsuleButtonStyle())
                case .notListed:
                    Button { dismiss() } label: { Label(Copy.rolesNewDone(), icon: .close).labelStyle(.titleAndIcon) }.buttonStyle(SecondaryCapsuleButtonStyle())
                    Spacer(minLength: 8)
                    Button { Task { await model.tryAgain() } } label: { Label(Copy.rolesNewTryAgain(), icon: .refresh).labelStyle(.titleAndIcon) }.buttonStyle(PrimaryCapsuleButtonStyle())
                case .idle, .working, .failed, .refused:
                    Button { model.back() } label: { Label(Copy.rolesNewBack(), icon: .arrowLeft).labelStyle(.titleAndIcon) }.buttonStyle(SecondaryCapsuleButtonStyle()).disabled(working)
                    Spacer(minLength: 8)
                    Button { Task { await model.create() } } label: { Label(Copy.rolesNewCreate(), icon: .plus).labelStyle(.titleAndIcon) }
                        .buttonStyle(PrimaryCapsuleButtonStyle()).disabled(working)
                }
            }
        }
    }
}
