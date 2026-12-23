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

/// The frame of the screens of a picker sheet: a head of fixed height (a button that goes back, the field and something about where, with a strip under them) over a body and a foot, so
/// nothing moves from one screen to another or while one loads. There is no title on screen: `title` is what VoiceOver calls the head. The foot is `footer`, then Cancel, then `primary`.
/// Escape runs `escape`, whatever has the keyboard.
///
/// It is one view for every screen of `trail`, and everything it is given is of the current one; `strip` and `content` are asked for each screen drawn, with whether it is that one.
/// On a change the head and the foot stay and morph (the field takes what the back button leaves, `place` gives way to the next, the accent button grows in), the strip crossfades,
/// the body pushes (`PushLayers`) and the field takes the keyboard. With Reduce Motion nothing moves.
struct PickerFrame<Screen: PushScreen, Place: View, Strip: View, Content: View, Footer: View>: View {
    @Binding var trail: PushTrail<Screen>
    let title: String
    var back: (name: String, run: () -> Void)?
    let field: PickerField
    let escape: () -> Void
    let cancel: (name: String, run: () -> Void)
    var primary: PickerPrimary?
    @ViewBuilder let place: Place
    @ViewBuilder let strip: (Screen, Bool) -> Strip
    @ViewBuilder let content: (Screen, Bool) -> Content
    @ViewBuilder let footer: Footer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            VStack(alignment: .leading, spacing: Tokens.Space.none) {
                head
                    .frame(height: 40)
                    .animation(reduceMotion ? nil : PickerMotion.field, value: trail.current)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(.isHeader)
                PushLayers(trail, motion: .fade) { screen, current in
                    HStack(spacing: Tokens.Space.s8) { strip(screen, current) }
                }
                .frame(height: 34)
                .padding(.top, Tokens.Space.s10)
            }
            .padding(.horizontal, Tokens.Space.s16)
            .padding(.top, Tokens.Space.s16)
            .padding(.bottom, Tokens.Space.s14)

            SettingsDivider()
            PushLayers(trail, motion: .slide) { screen, current in
                VStack(spacing: Tokens.Space.none) { content(screen, current) }
            }
            SettingsDivider()

            foot
                .padding(.horizontal, Tokens.Space.s16)
                .frame(height: 62)
        }
        // the one Escape of the sheet: a key equivalent wins over the field that has the keyboard, so the screen says what it does first (clear, go back, close)
        .background {
            // no Tab stop: it is a key and nothing to reach
            Button(cancel.name, action: escape).keyboardShortcut(.cancelAction).focusable(false).opacity(0).accessibilityHidden(true)
        }
        // the keyboard stays in the field, so VoiceOver is told the screen changed
        .onChange(of: title) { _, title in AccessibilityNotification.Announcement(title).post() }
        // for the first screen and after each change: the field has the keyboard, and what went out is dropped once it is gone
        .task(id: trail.current) {
            field.focus.wrappedValue = true
            try? await Task.sleep(for: PushMotion.settles)
            if Task.isCancelled == false { trail.settle() }
        }
    }

    private var head: some View {
        HStack(spacing: Tokens.Space.s8) {
            if let back {
                Button(action: back.run) {
                    Glyph(.arrowLeft, size: CarrierButtonStyle.Size.toolbar.iconOnlyGlyph).frame(width: 40, height: 40)
                }
                .buttonStyle(CarrierButtonStyle(.neutralGlass, size: .toolbar, iconOnly: true))
                .accessibilityLabel(back.name)
                .help(back.name)
                .transition(
                    reduceMotion
                        ? .opacity.animation(PickerMotion.host)
                        : .asymmetric(
                            insertion: .scale(scale: 0.4).combined(with: .opacity).animation(PickerMotion.backComes),
                            removal: .scale(scale: 0.4).combined(with: .opacity).animation(PickerMotion.backGoes)))
            }
            GlassSearchField(text: field.text, prompt: field.prompt, size: .large, icon: field.icon, label: field.label, focus: field.focus)
                .environment(\.settingsInvalid, field.invalid)
                .autocorrectionDisabled()
                .onSubmit(field.submit)
                .onKeyPress(.upArrow) { field.step?(-1) ?? .ignored }
                .onKeyPress(.downArrow) { field.step?(1) ?? .ignored }
                // what is inside grows and shrinks with the capsule, instead of being where it will end up before the capsule is
                .geometryGroup()
            // the root's and the deeper screens' are two views: the new one fades in where the old one was
            place
                .id(trail.current.depth == 0)
                .transition(.asymmetric(insertion: .opacity.animation(PickerMotion.host), removal: .identity))
        }
    }

    private var foot: some View {
        HStack(spacing: Tokens.Space.s10) {
            footer
            Button(action: cancel.run) { Text(cancel.name).frame(minWidth: 64) }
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
                // the foot does not move: Cancel takes its place at once, so the button only animates as it comes, into the room already made
                .transition(
                    .asymmetric(
                        insertion: (reduceMotion ? AnyTransition.opacity : .scale(scale: 0.85).combined(with: .opacity)).animation(PickerMotion.primaryComes),
                        removal: .identity))
            }
        }
    }
}

/// The timings of the head and the foot of a picker's frame as its screen changes.
private enum PickerMotion {
    static let field = Animation.timingCurve(0.22, 0.8, 0.3, 1, duration: 0.32)
    static let backComes = Animation.timingCurve(0.22, 0.8, 0.3, 1, duration: 0.3).delay(0.06)
    /// Quicker than it came: the field grows into its place.
    static let backGoes = Animation.timingCurve(0.4, 0, 1, 1, duration: 0.14)
    /// A moment after the field has started to make room.
    static let host = Animation.easeOut(duration: 0.22).delay(0.08)
    static let primaryComes = Animation.timingCurve(0.22, 0.8, 0.3, 1, duration: 0.26).delay(0.12)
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
        .frame(height: 32, alignment: .bottom)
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
