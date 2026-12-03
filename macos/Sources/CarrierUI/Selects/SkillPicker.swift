import CarrierCore
import SwiftUI

/// The line at the foot of the picker that says whose list it is, how many skills it holds and when it was read, with the button that reads it again; off while it is being read.
public struct SkillPickerFooter {
    public let line: String
    public let refreshing: Bool
    public let refresh: () -> Void

    public init(line: String, refreshing: Bool, refresh: @escaping () -> Void) { (self.line, self.refreshing, self.refresh) = (line, refreshing, refresh) }
}

/// The skill of a stage as a select: the skill's name in the face of `SelectButtonStyle`, which opens `SkillPickerPanel` in a popover. Choosing a row closes it and hands what the row writes to `pick`;
/// the rows that create a skill hand the name typed (nil for a new skill with none) to `create`, which is nil for an engine that cannot create one.
public struct SkillPicker: View {
    let list: SkillListState?
    let stage: ResolvedStage
    let which: SkillStage
    /// the name of the button for VoiceOver (the stage and "Skill")
    let label: String
    let pick: (String) -> Void
    let create: ((String?) -> Void)?
    let footer: SkillPickerFooter?
    @State private var open = false

    public init(list: SkillListState?, stage: ResolvedStage, which: SkillStage, label: String, create: ((String?) -> Void)? = nil, footer: SkillPickerFooter? = nil, pick: @escaping (String) -> Void) {
        (self.list, self.stage, self.which, self.label, self.create, self.footer, self.pick) = (list, stage, which, label, create, footer, pick)
    }

    public var body: some View {
        Button { open.toggle() } label: {
            HStack(spacing: Tokens.Space.s6) {
                Text(stage.shown()).scaledFont(12, design: .monospaced).lineLimit(1).truncationMode(.middle)
                SelectChevron()
            }
            .frame(maxWidth: 190, alignment: .trailing)
        }
        .buttonStyle(SelectButtonStyle())
        .popover(isPresented: $open, arrowEdge: .bottom) {
            SkillPickerPanel(list: list, stage: stage, which: which, footer: footer, create: create == nil ? nil : { name in
                open = false
                create?(name)
            }) { writes in
                open = false
                pick(writes)
            }
        }
        // a namespaced name is longer than the button: the whole of it in the tip
        .help(stage.shown())
        .accessibilityLabel(label)
        .accessibilityValue(stage.spoken())
    }
}

/// What the picker opens: a filter, the count and the skills of the list by where they come from, with the way back to Solve's default, none on a publish stage and the typed name that is not on the list.
/// Up and Down move through the rows that can be chosen from the filter, Return chooses the one they are on and Escape closes it; a skill that is off is drawn and cannot be reached.
/// `query` is what the filter starts with (the gallery draws a filtered menu); `choose` gets what the row writes. With `create` the menu also has New skill and Create «name», which hand it the name (nil for none) instead.
public struct SkillPickerPanel: View {
    @Environment(\.pieceTheme) private var theme
    let list: SkillListState?
    let stage: ResolvedStage
    let which: SkillStage
    let choose: (String) -> Void
    let create: ((String?) -> Void)?
    let footer: SkillPickerFooter?
    @State private var query: String
    @State private var highlighted: String?
    @FocusState private var filtering: Bool

    public init(list: SkillListState?, stage: ResolvedStage, which: SkillStage, query: String = "", footer: SkillPickerFooter? = nil, create: ((String?) -> Void)? = nil, choose: @escaping (String) -> Void) {
        (self.list, self.stage, self.which, self.footer, self.create, self.choose) = (list, stage, which, footer, create, choose)
        _query = State(initialValue: query)
    }

    private var menu: SkillPickerMenu { SkillPickerMenu(list: list, stage: stage, which: which, query: query, canCreate: create != nil) }

    /// The row the keyboard is on: the one it moved to, else the one the filter leads to.
    private func current(in menu: SkillPickerMenu) -> String? {
        menu.choosable.contains { $0.id == highlighted } ? highlighted : menu.firstMatch?.id
    }

    public var body: some View {
        let menu = menu
        let on = current(in: menu)
        VStack(spacing: Tokens.Space.none) {
            TextField(Copy.rolesPickerFilter(), text: $query).settingsField(icon: .search).focused($filtering)
                .onKeyPress(.downArrow) { move(1, in: menu) }
                .onKeyPress(.upArrow) { move(-1, in: menu) }
                .onSubmit { if let on, let row = menu.choosable.first(where: { $0.id == on }) { activate(row) } }
                .accessibilityLabel(Copy.rolesPickerFilter())
                .padding(.horizontal, Tokens.Space.s12).padding(.top, Tokens.Space.s10).padding(.bottom, Tokens.Space.s4)
            // while nothing is typed the footer says how many there are
            if let count = menu.count, query.isEmpty == false || footer == nil {
                Text(count).scaledFont(11).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Tokens.Space.s14).padding(.bottom, Tokens.Space.s4)
            }
            if let approximate = menu.approximate {
                Text(approximate).scaledFont(11).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Tokens.Space.s14).padding(.bottom, Tokens.Space.s4)
            }
            ScrollViewReader { proxy in
                // as tall as its rows, up to a height where it scrolls
                ScrollView { rows(menu, on: on) }.frame(maxHeight: 380)
                .onChange(of: on) { if let on { proxy.scrollTo(on) } }
                .onChange(of: query) { highlighted = nil }
            }
            if let footer { foot(footer) }
        }
        .frame(width: 380)
        .writingToolsBehavior(.disabled)
        // the menu opens on what the stage runs now, with the filter ready for typing
        .onAppear {
            highlighted = menu.choosable.first { $0.chosen }?.id
            filtering = true
        }
    }

    private func foot(_ footer: SkillPickerFooter) -> some View {
        VStack(spacing: Tokens.Space.none) {
            SettingsDivider()
            HStack(spacing: Tokens.Space.s10) {
                Text(footer.line).scaledFont(11).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Tokens.Space.s8)
                Button(action: footer.refresh) { Label(Copy.rolesPickerRefresh(), icon: .refresh).labelStyle(.titleAndIcon) }
                    .buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small).disabled(footer.refreshing)
            }
            .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
        }
    }

    private func rows(_ menu: SkillPickerMenu, on: String?) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
            ForEach(menu.sections) { section in
                if let title = section.title {
                    Text(title).scaledFont(11, weight: .semibold).foregroundStyle(.secondary)
                        .padding(.horizontal, Tokens.Space.s10).padding(.top, Tokens.Space.s8).padding(.bottom, Tokens.Space.s2).accessibilityAddTraits(.isHeader)
                }
                ForEach(section.rows) { row($0, highlighted: $0.id == on) }
            }
            if let note = menu.note { noteLine(note) }
        }
        .padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s8)
    }

    /// A row of a skill, Solve's default, none or the typed name writes; the rows that create hand the name over.
    private func activate(_ row: SkillPickerMenu.Row) {
        switch row.kind {
        case .create: create?(row.writes)
        case .new: create?(nil)
        case .solveDefault, .none, .skill, .use: choose(row.writes)
        }
    }

    private func move(_ step: Int, in menu: SkillPickerMenu) -> KeyPress.Result {
        let ids = menu.choosable.map(\.id)
        guard ids.isEmpty == false else { return .ignored }
        let at = current(in: menu).flatMap(ids.firstIndex(of:))
        highlighted = ids[at.map { min(max($0 + step, 0), ids.count - 1) } ?? 0]
        return .handled
    }

    private func row(_ row: SkillPickerMenu.Row, highlighted: Bool) -> some View {
        HoverRow(action: { activate(row) }, fill: row.chosen ? theme.accent.opacity(0.18) : highlighted ? Color.secondary.opacity(0.14) : nil) { _ in
            HStack(alignment: .top, spacing: Tokens.Space.s8) {
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    HStack(spacing: Tokens.Space.s6) {
                        Text(row.title).scaledFont(13, weight: .medium, design: row.kind == .skill ? .monospaced : .default).lineLimit(1).truncationMode(.middle)
                        if row.on == false { StatusChip(text: Copy.rolesOff(), tint: .secondary) }
                    }
                    if row.detail.isEmpty == false { Text(row.detail).scaledFont(11.5).foregroundStyle(.secondary).lineLimit(2) }
                }
                Spacer(minLength: 8)
                if row.chosen { ChosenMark() }
            }
            .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s8)
        }
        .disabled(row.on == false).opacity(row.on ? 1 : 0.5)
        .id(row.id)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(row.spoken())
        .accessibilityAddTraits(row.chosen ? .isSelected : [])
    }

    private func noteLine(_ note: String) -> some View {
        HStack(spacing: Tokens.Space.s8) {
            if case .read = list {} else if case .failed = list {} else { ProgressView().controlSize(.small) }
            Text(note).scaledFont(12).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(Tokens.Space.s16)
    }
}
