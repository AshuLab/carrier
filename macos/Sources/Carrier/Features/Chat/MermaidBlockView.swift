import CarrierCore
import CarrierUI
import SwiftUI

/// A diagram of an agent's message: drawn in the card of a code block, with the code a click away. One that cannot be drawn is its code, and says so.
struct MermaidBlockView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme
    @Environment(DiagramViewer.self) private var viewer: DiagramViewer?
    let source: String

    var body: some View {
        let image = mermaidImage(source, dark: scheme == .dark, accent: NSColor(theme.accent))
        CodeBlockView(language: "Mermaid", code: source, drawing: image, problem: image == nil ? Copy.chatDiagramFailed() : nil, expand: {
            viewer?.shown = image.map(DiagramViewer.Diagram.init)
        })
    }
}

/// The diagram being looked at large. It is the window's and not its row's: a row of a lazy list that scrolls away, as the conversation does while the agent
/// writes, would take a sheet of its own with it.
@Observable final class DiagramViewer {
    struct Diagram: Identifiable {
        let id = UUID()
        let image: NSImage
    }

    var shown: Diagram?
}

private struct ViewsDiagrams: ViewModifier {
    @State private var viewer = DiagramViewer()

    func body(content: Content) -> some View {
        content
            .environment(viewer)
            .sheet(item: $viewer.shown) { DiagramSheet(image: $0.image).themed() }
    }
}

extension View {
    /// On the root of a window: its diagrams open large over it.
    func viewsDiagrams() -> some View { modifier(ViewsDiagrams()) }
}

/// The diagram large: it opens fitted, the slider or a pinch zooms it and it scrolls.
private struct DiagramSheet: View {
    @Environment(\.windowSize) private var window
    @Environment(\.dismiss) private var dismiss
    let image: NSImage
    /// What the person chose; nil while it is as it opened.
    @State private var zoom: CGFloat?
    @GestureState private var pinch: CGFloat = 1

    var body: some View {
        let size = sheetSize(windowWidth: window.width, windowHeight: window.height, maxWidth: 900)
        let limits = diagramZoom(of: image.size, in: CGSize(width: size.width - 48, height: size.height - 96))
        let clamped = { (value: CGFloat) in min(max(value, limits.range.lowerBound), limits.range.upperBound) }
        let chosen = zoom ?? limits.fitted
        let shown = clamped(chosen * pinch)
        VStack(spacing: Tokens.Space.none) {
            HStack {
                Slider(value: Binding(get: { clamped(chosen) }, set: { zoom = $0 }), in: limits.range) { Text(Copy.chatDiagramZoom()) }.labelsHidden().frame(width: 180)
                Spacer()
                IconButton(icon: .close, name: Copy.chatClose()) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(Tokens.Space.s12)
            ScrollView([.horizontal, .vertical]) {
                Image(nsImage: image).resizable()
                    .frame(width: image.size.width * shown, height: image.size.height * shown)
                    .padding(Tokens.Space.s24)
                    .accessibilityLabel(image.accessibilityDescription ?? "")
            }
            .defaultScrollAnchor(.center)
            .gesture(
                MagnifyGesture()
                    .updating($pinch) { value, state, _ in state = value.magnification }
                    .onEnded { zoom = clamped(chosen * $0.magnification) }
            )
        }
        .frame(width: size.width, height: size.height)
    }
}
