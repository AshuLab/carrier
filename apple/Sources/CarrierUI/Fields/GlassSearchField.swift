import CarrierCore
import SwiftUI

/// The search of a Settings page's list (Providers, Projects): drawn to the size of the window sidebar's search, a 28 pt glass capsule with the loupe and the text at 13, the
/// system's xmark.circle.fill to clear it and the system's focus colour as its ring. Escape clears it and gives the focus back. It rests on the panel's background at a card's
/// width: put it in a card-less `SettingsGroup(title: "", card: false)`.
///
/// `large` is the field that heads a sheet in place of its title: 40 pt, the text at 15, the theme's accent as its ring, orange inside `\.settingsInvalid`. A caller that
/// gives its own `focus` owns Escape too (a sheet's Escape does more than clear). `onSubmit` and `onKeyPress` are put on the field from outside.
public struct GlassSearchField: View {
    public enum Size {
        case regular, large

        var height: CGFloat { self == .large ? Tokens.Space.s40 : Tokens.Space.s28 }
        var font: CGFloat { self == .large ? 15 : 13 }
        var side: CGFloat { self == .large ? Tokens.Space.s14 : Tokens.Space.s8 }
        var spacing: CGFloat { self == .large ? Tokens.Space.s8 : Tokens.Space.s6 }
    }

    @Binding var text: String
    let prompt: String
    let size: Size
    let icon: AppIcon
    /// What VoiceOver calls the field; its prompt when nil.
    let label: String?
    let external: FocusState<Bool>.Binding?
    @FocusState private var own: Bool
    @Environment(\.pieceTheme) private var theme
    @Environment(\.settingsInvalid) private var invalid

    private var focus: FocusState<Bool>.Binding { external ?? $own }
    /// The large one has circular ends: a continuous capsule's 2 pt ring at 40 pt leaves a nub at each end.
    private var shape: Capsule { Capsule(style: size == .large ? .circular : .continuous) }

    public init(text: Binding<String>, prompt: String, size: Size = .regular, icon: AppIcon = .search, label: String? = nil, focus: FocusState<Bool>.Binding? = nil) {
        self._text = text
        self.prompt = prompt
        self.size = size
        self.icon = icon
        self.label = label
        self.external = focus
    }

    public var body: some View {
        HStack(spacing: size.spacing) {
            Glyph(icon, size: size.font).foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("", text: $text, prompt: Text(prompt))
                .textFieldStyle(.plain)
                .labelsHidden()
                .scaledFont(size.font)
                .multilineTextAlignment(.leading)
                .focused(focus)
                .focusEffectDisabled()
                .accessibilityLabel(label ?? prompt)
                .writingToolsBehavior(.disabled)
                .onKeyPress(.escape) {
                    guard external == nil else { return .ignored }
                    text = ""
                    focus.wrappedValue = false
                    return .handled
                }
            if text.isEmpty == false {
                ClearButton(name: Copy.pieceClear()) {
                    text = ""
                    focus.wrappedValue = true
                }
            }
        }
        .padding(.horizontal, size.side)
        .frame(height: size.height)
        .glassSurface(in: shape)
        .overlay { ring }
        .contentShape(shape)
        .onTapGesture { focus.wrappedValue = true }
        // a page that opens does not put the cursor in its search
        .defaultFocus($own, false)
    }

    @ViewBuilder private var ring: some View {
        if invalid {
            shape.strokeBorder(Color.orange, lineWidth: 2)
        } else if focus.wrappedValue {
            shape.strokeBorder(size == .large ? theme.accent : Color.systemFocusRing, lineWidth: 2)
        }
    }
}
