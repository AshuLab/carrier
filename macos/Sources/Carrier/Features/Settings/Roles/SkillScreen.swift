import CarrierCore
import CarrierUI
import SwiftUI

/// The button beside a stage's title in the Skills group: it opens the stage's own screen (`SkillScreen`), a place of the Settings window, so ‹ comes back to the role.
struct StageInfoButton: View {
    let guide: SkillGuide
    let open: () -> Void

    var body: some View {
        IconButton(icon: .info, name: Copy.rolesGuideOpen(stage: guide.title), action: open)
    }
}

/// The screen of a stage, a page of Settings and not a sheet: how it fits (what a stage gives the agent, what the person's skill does and what Carrier expects back) and, when the engine can create a skill (`model` is not nil),
/// the two steps after it: writing the skill and a summary that ends in Create and use. Without a model it only reads, and Back or ‹ returns to the role; nothing is written until the last step's button.
struct SkillScreen: View {
    let guide: SkillGuide
    /// back to the role's screen
    let leave: () -> Void
    @State private var model: NewSkillSheet?
    @State private var showsFile = false
    @FocusState private var nameFocused: Bool
    @Environment(\.pieceTheme) private var theme

    init(guide: SkillGuide, model: NewSkillSheet?, leave: @escaping () -> Void) {
        self.guide = guide
        self.leave = leave
        _model = State(initialValue: model)
    }

    var body: some View {
        // not in a form (`RolesTabView.showsStage`): the groups are laid in a column, each its own card
        VStack(alignment: .leading, spacing: Tokens.Space.s20) {
            // the steps only mean something where a skill can be written; a screen that only reads has the one
            if let model { SkillStepRail(current: model.step.rawValue) { number in while model.step.rawValue > number { model.back() } } }
            heading
            switch model?.step ?? .fits {
            case .fits: fits
            case .write: if let model { writing(model) }
            case .create: if let model { summary(model) }
            }
            footer
        }
    }

    /// The step's name over the line that says what it is for: the one title of the screen's content, under the toolbar's own (the stage and the role).
    private var heading: some View {
        let step = model?.step ?? .fits
        let words: (title: String, line: String) = switch step {
        case .fits: (Copy.rolesGuideFits(), Copy.rolesGuideLead())
        case .write: (Copy.rolesNewStepName(which: .write), Copy.rolesNewStepLine(which: .write, stage: guide.title))
        case .create: (Copy.rolesNewStepName(which: .create), Copy.rolesNewStepLine(which: .create, stage: guide.title))
        }
        return VStack(alignment: .leading, spacing: Tokens.Space.s2) {
            Text(words.title).scaledFont(17, weight: .semibold).accessibilityAddTraits(.isHeader)
            Text(words.line).scaledFont(12.5).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Tokens.Space.s4)
    }

    // Step 1

    @ViewBuilder private var fits: some View {
        SkillGuideBoxes(boxes: guide.boxes)
        // the three ways in, one row each, with what each does under it; leaving to pick a skill that exists goes back to the role
        if let model {
            SettingsGroup(title: Copy.rolesNewStartHeading()) {
                NavigationRow(
                    title: Copy.rolesNewStartTitle(which: .template), detail: Copy.rolesNewStartDetail(which: .template), leading: startMark(.sparkles, accent: true), first: true,
                    action: { model.start(from: true) }
                ) { StatusChip(text: Copy.rolesNewStartRecommended(), tint: theme.accent) }
                NavigationRow(title: Copy.rolesNewStartTitle(which: .nothing), detail: Copy.rolesNewStartDetail(which: .nothing), leading: startMark(.file), action: { model.start(from: false) }) { EmptyView() }
                NavigationRow(title: Copy.rolesNewStartTitle(which: .existing), detail: Copy.rolesNewStartDetail(which: .existing), leading: startMark(.list), action: leave) { EmptyView() }
            }
        }
    }

    private func startMark(_ icon: AppIcon, accent: Bool = false) -> some View {
        Glyph(icon, size: 14).foregroundStyle(accent ? Color.white : .secondary)
            .frame(width: 28, height: 28)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous).fill(accent ? theme.accent : Color.secondary.opacity(0.14)))
    }

    // Step 2

    private func writing(_ model: NewSkillSheet) -> some View {
        @Bindable var model = model
        let nameWords = model.nameWords()
        let descriptionWords = model.descriptionWords()
        let instructionsWords = model.instructionsWords()
        return VStack(alignment: .leading, spacing: Tokens.Space.s20) {
            if case .refused(let words) = model.outcome { ProblemLine(text: words).textSelection(.enabled) }
            SettingsGroup(title: Copy.rolesNewGroupIdentity()) {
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
            }
            SettingsGroup(title: "") {
                SettingsStackedRow(title: Copy.rolesNewInstructions(), detail: Copy.rolesNewInstructionsDetail(), first: true) {
                    field(problem: instructionsWords) {
                        TextEditor(text: $model.instructions).scaledFont(12, design: .monospaced).scrollContentBackground(.hidden).frame(height: 240)
                            .settingsField().writingToolsBehavior(.disabled).accessibilityLabel(Copy.rolesNewInstructions())
                    }
                }
            }
            hints(model.hints, mentioned: model.hintsMentioned)
            fileGroup(model)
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

    /// The file as it will be written, in a card of its own: a row that opens it (the whole row presses, its chevron turns) and, open, the text under a line.
    private func fileGroup(_ model: NewSkillSheet) -> some View {
        SettingsGroup(title: "", card: false) {
            SettingsTabCard {
                VStack(spacing: Tokens.Space.none) {
                    Button { withAnimation(.easeOut(duration: 0.15)) { showsFile.toggle() } } label: {
                        HStack(spacing: Tokens.Space.s8) {
                            Text(Copy.rolesNewFile()).fontWeight(.medium)
                            Spacer(minLength: 0)
                            Glyph(.chevronDown, size: 13, bold: true).foregroundStyle(.tertiary).rotationEffect(.degrees(showsFile ? 180 : 0)).accessibilityHidden(true)
                        }
                        .padding(.vertical, Tokens.Space.s10).frame(maxWidth: .infinity, minHeight: 36).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(.isButton).accessibilityValue(Copy.rolesNewFileState(state: showsFile ? .open : .closed))
                    if showsFile {
                        SettingsDivider()
                        Text(model.file).scaledFont(11, design: .monospaced).foregroundStyle(.secondary).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Tokens.Space.s10)
                    }
                }
            }
        }
    }

    /// Which of the things Carrier expects the text mentions: "n of m" at the group's end, and a mark for each line, never a block.
    private func hints(_ hints: [SkillHint], mentioned: Int) -> some View {
        SettingsGroup(
            title: Copy.rolesNewHintsTitle(), footer: Copy.rolesNewHintsNote(),
            accessory: { Text(Copy.rolesNewHintsCount(found: mentioned, total: hints.count)).scaledFont(11).foregroundStyle(.secondary) }
        ) {
            ForEach(Array(hints.enumerated()), id: \.element.id) { index, hint in
                if index > 0 { SettingsDivider() }
                HStack(spacing: Tokens.Space.s10) {
                    if hint.mentioned { Disc(color: .green, mark: "", symbol: .check, size: 10) } else { Disc(color: .gray, mark: "", symbol: .dots, size: 10) }
                    Text(hint.text()).scaledFont(13).foregroundStyle(hint.mentioned ? .primary : .secondary)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, Tokens.Space.s10)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(hint.spoken())
            }
        }
    }

    // Step 3

    private func summary(_ model: NewSkillSheet) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s20) {
            SettingsGroup(title: Copy.rolesNewGroupWritten(), footer: Copy.rolesNewLater()) {
                SettingsTabRow(title: Copy.rolesNewSummary(which: .stage), detail: model.stageTitle, first: true) { EmptyView() }
                SettingsTabRow(title: Copy.rolesNewSummary(which: .name), detail: model.name, mono: true) { EmptyView() }
                SettingsTabRow(title: Copy.rolesNewSummary(which: .invoked), detail: model.invocation, mono: true) { EmptyView() }
                SettingsTabRow(title: Copy.rolesNewSummary(which: .written), detail: model.written, mono: true) { EmptyView() }
                SettingsTabRow(title: Copy.rolesNewSummary(which: .linked), detail: Copy.rolesNewLinked(), wrapsDetail: true) { EmptyView() }
            }
            SettingsGroup(title: Copy.rolesNewGroupResult()) {
                outcome(model).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Tokens.Space.s12)
            }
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

    /// The buttons of the step under a line: the first step has none (its rows are the ways in), a screen that only reads has Back.
    @ViewBuilder private var footer: some View {
        if let model {
            if model.step != .fits { VStack(spacing: Tokens.Space.s14) { SettingsDivider(); footer(model) } }
        } else {
            HStack {
                Button(action: leave) { Label(Copy.rolesNewBack(), icon: .arrowLeft).labelStyle(.titleAndIcon) }.buttonStyle(SecondaryCapsuleButtonStyle())
                Spacer(minLength: 8)
            }
        }
    }

    @ViewBuilder private func footer(_ model: NewSkillSheet) -> some View {
        let working = model.outcome == .working
        switch model.step {
        case .fits: EmptyView()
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
                    Button(action: leave) { Label(Copy.rolesNewDone(), icon: .check).labelStyle(.titleAndIcon) }.buttonStyle(PrimaryCapsuleButtonStyle())
                case .notListed:
                    Button(action: leave) { Label(Copy.rolesNewDone(), icon: .close).labelStyle(.titleAndIcon) }.buttonStyle(SecondaryCapsuleButtonStyle())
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
