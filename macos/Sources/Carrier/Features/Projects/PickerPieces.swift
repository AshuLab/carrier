import CarrierCore
import CarrierUI
import SwiftUI

// What the screens of a picker sheet share. These views name no type of a feature, so they can move to CarrierUI as one unit.

/// The field at the head of a picker's screen. It stands where a title would be, so its prompt starts with what the screen is about.
struct PickerField {
    let text: Binding<String>
    let prompt: String
    /// What VoiceOver calls it.
    let label: String
    var icon: AppIcon = .search
    var invalid = false
    let focus: FocusState<Bool>.Binding
    /// Return.
    let submit: () -> Void
    /// ↑ (-1) and ↓ (+1) from the field, where the screen has something they move through.
    var step: ((Int) -> KeyPress.Result)?
}

/// The accent button at the end of a picker's foot, which Return presses (the screen's field does it, not a shortcut of the button's).
struct PickerPrimary {
    let title: String
    let enabled: Bool
    let action: () -> Void
}

/// The frame of every screen of a picker sheet: a head of fixed height (a button that goes back, the field and something about where, with a strip under them) over a body and a foot, so
/// nothing moves from one screen to another or while one loads. There is no title on screen: `title` is what VoiceOver calls the head. The foot is `footer`, then Cancel, then `primary`.
/// Escape runs `escape`, whatever has the keyboard.
struct PickerFrame<Place: View, Strip: View, Content: View, Footer: View>: View {
    let title: String
    var back: (name: String, run: () -> Void)?
    let field: PickerField
    let escape: () -> Void
    let cancel: (name: String, run: () -> Void)
    var primary: PickerPrimary?
    @ViewBuilder let place: Place
    @ViewBuilder let strip: Strip
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            VStack(alignment: .leading, spacing: Tokens.Space.none) {
                head
                    .frame(height: Tokens.Space.s40)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: Tokens.Space.s8) { strip }.frame(height: Tokens.Space.s34).padding(.top, Tokens.Space.s10)
            }
            .padding(.horizontal, Tokens.Space.s16)
            .padding(.top, Tokens.Space.s16)
            .padding(.bottom, Tokens.Space.s14)

            SettingsDivider()
            VStack(spacing: Tokens.Space.none) { content }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            SettingsDivider()

            foot
                .padding(.horizontal, Tokens.Space.s16)
                .frame(height: Tokens.Space.s34 + Tokens.Space.s28)
        }
        // the one Escape of the sheet: a key equivalent wins over the field that has the keyboard, so the screen says what it does first (clear, go back, close)
        .background {
            Button(cancel.name, action: escape).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
        }
    }

    private var head: some View {
        HStack(spacing: Tokens.Space.s8) {
            if let back {
                Button(action: back.run) {
                    Glyph(.arrowLeft, size: CarrierButtonStyle.Size.toolbar.iconOnlyGlyph).frame(width: Tokens.Space.s40, height: Tokens.Space.s40)
                }
                .buttonStyle(CarrierButtonStyle(.neutralGlass, size: .toolbar, iconOnly: true))
                .accessibilityLabel(back.name)
                .help(back.name)
            }
            GlassSearchField(text: field.text, prompt: field.prompt, size: .large, icon: field.icon, label: field.label, focus: field.focus)
                .environment(\.settingsInvalid, field.invalid)
                .autocorrectionDisabled()
                .onSubmit(field.submit)
                .onKeyPress(.upArrow) { field.step?(-1) ?? .ignored }
                .onKeyPress(.downArrow) { field.step?(1) ?? .ignored }
            place
        }
    }

    private var foot: some View {
        HStack(spacing: Tokens.Space.s10) {
            footer
            Button(action: cancel.run) { Text(cancel.name).frame(minWidth: Tokens.Space.s32 * 2) }
                .buttonStyle(CarrierButtonStyle(.neutralGlass, size: .large))
                .fixedSize()
            if let primary {
                Button(action: primary.action) {
                    HStack(spacing: Tokens.Space.s6) {
                        Text(primary.title).lineLimit(1).truncationMode(.middle)
                        Text(verbatim: "↵").accessibilityHidden(true)
                    }
                }
                .buttonStyle(CarrierButtonStyle(.glass, size: .large))
                .disabled(primary.enabled == false)
            }
        }
    }
}

/// The line at the start of a picker's foot that says what would happen, orange when it is what is wrong. It takes all the room the buttons leave.
struct PickerStatus: View {
    let text: String
    var problem = false
    var mono = false
    /// Whether VoiceOver is told the problem when it appears: for what an action of the person's ran into, not for what the chosen row says.
    var announces = false

    var body: some View {
        Group {
            if problem, text.isEmpty == false {
                ProblemLine(text: text, size: 11, announces: announces)
            } else {
                Text(text).scaledFont(11, design: mono ? .monospaced : .default).foregroundStyle(.secondary).truncationMode(.middle)
            }
        }
        .lineLimit(problem ? 2 : 1)
        .help(text)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The title over a group of a picker's list, with something before it, a quiet note at its end and a spinner while more is on its way (`busy` is what VoiceOver calls it).
/// Its height does not change when the spinner or the note comes and goes.
struct PickerSectionLabel<Leading: View>: View {
    let title: String
    var note: String?
    var busy: String?
    @ViewBuilder let leading: Leading

    var body: some View {
        HStack(spacing: Tokens.Space.s6) {
            leading
            Text(title).sectionLabel().accessibilityAddTraits(.isHeader)
            if let busy { ProgressView().controlSize(.mini).accessibilityLabel(busy) }
            Spacer(minLength: Tokens.Space.s8)
            if let note { Text(note).scaledFont(11).foregroundStyle(.tertiary) }
        }
        .lineLimit(1)
        .frame(height: Tokens.Space.s32, alignment: .bottom)
        .padding(.horizontal, Tokens.Space.s10)
        .padding(.bottom, Tokens.Space.s6)
    }
}

extension PickerSectionLabel where Leading == EmptyView {
    init(_ title: String, note: String? = nil, busy: String? = nil) { self.init(title: title, note: note, busy: busy) {} }
}

/// A group of a picker's list: a card of `count` rows with a line between them.
struct PickerCard<Row: View>: View {
    let count: Int
    @ViewBuilder let row: (Int) -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            ForEach(0..<count, id: \.self) { index in
                if index > 0 { SettingsDivider().padding(.horizontal, Tokens.Space.s10) }
                row(index)
            }
        }
        .padding(Tokens.Space.s4)
        .settingsCard()
    }
}

/// A problem in the place of what is missing: an orange `AlertView` with its one way out, which is off while it runs, so a second press does not start it again.
struct RetryCard: View {
    var icon: AppIcon?
    var title: String?
    let line: String
    let button: String
    /// What VoiceOver calls the button; its words when nil.
    var buttonName: String?
    let act: () async -> Void
    @State private var working = false

    var body: some View {
        AlertView(.warning, icon: icon, title: title, line: line)
            .actions {
                Button(button) {
                    working = true
                    Task {
                        await act()
                        working = false
                    }
                }
                .disabled(working)
                .accessibilityLabel(buttonName ?? button)
            }
    }
}
