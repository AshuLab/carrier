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
        let diagram: CodeBlockView.Diagram = if let image {
            .image(image) { viewer?.shown = DiagramViewer.Diagram(image: image) }
        } else {
            .failed(Copy.chatDiagramFailed())
        }
        CodeBlockView(language: "Mermaid", code: source, diagram: diagram)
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
    /// The page of the agent being looked at large, and the conversation it is in.
    var page: (page: ChatPage, model: ConversationModel)?
}

private struct ViewsDiagrams: ViewModifier {
    @State private var viewer = DiagramViewer()

    func body(content: Content) -> some View {
        content
            .environment(viewer)
            .environment(\.opensPage) { viewer.page = ($0, $1) }
            .sheet(item: $viewer.shown) { DiagramSheet(image: $0.image).themed() }
            .sheet(isPresented: Binding(get: { viewer.page != nil }, set: { if $0 == false { viewer.page = nil } })) {
                if let shown = viewer.page { PageSheet(page: shown.page, model: shown.model).themed() }
            }
    }
}

extension View {
    /// On the root of a window: its diagrams open large over it.
    func viewsDiagrams() -> some View { modifier(ViewsDiagrams()) }
}

/// The agent's page large: it scrolls by itself.
private struct PageSheet: View {
    @Environment(\.dismiss) private var dismiss
    let page: ChatPage
    let model: ConversationModel

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            HStack(spacing: Tokens.Space.s8) {
                Text(page.title).scaledFont(13, weight: .medium).lineLimit(1)
                Spacer(minLength: 0)
                PageBrowserButton(page: page, model: model)
                IconButton(icon: .close, name: Copy.chatClose()) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s10)
            Divider()
            PageContent(page: page, model: model)
        }
        .windowSheetSize(maxWidth: 1200)
    }
}

/// The diagram large: it opens fitted, the slider, shortcuts or a pinch zooms it and it scrolls.
private struct DiagramSheet: View {
    @Environment(\.dismiss) private var dismiss
    let image: NSImage
    /// What the person chose; nil while it is as it opened.
    @State private var zoom: CGFloat?
    @State private var viewport = CGSize.zero
    @GestureState private var pinch: CGFloat = 1

    var body: some View {
        let padding = Tokens.Space.s24 * 2
        let room = CGSize(width: max(0, viewport.width - padding), height: max(0, viewport.height - padding))
        let limits = diagramZoom(of: image.size, in: room)
        let clamped = { (value: CGFloat) in min(max(value, limits.range.lowerBound), limits.range.upperBound) }
        let chosen = zoom ?? limits.fitted
        let shown = clamped(chosen * pinch)
        let percent = "\(Int((shown * 100).rounded()))%"
        VStack(spacing: Tokens.Space.none) {
            HStack(spacing: Tokens.Space.s8) {
                IconButton(icon: .minus, name: Copy.chatDiagramZoomOut()) { zoom = clamped(chosen / 1.25) }
                    .keyboardShortcut("-", modifiers: .command)
                ValueSlider(
                    value: Binding(get: { Double(clamped(chosen)) }, set: { zoom = CGFloat($0) }),
                    range: Double(limits.range.lowerBound)...Double(limits.range.upperBound),
                    shown: percent,
                    name: Copy.chatDiagramZoom(),
                    spoken: percent
                )
                .frame(width: 240)
                IconButton(icon: .plus, name: Copy.chatDiagramZoomIn()) { zoom = clamped(chosen * 1.25) }
                    .keyboardShortcut("=", modifiers: .command)
                Button(Copy.chatDiagramFit()) { zoom = nil }
                    .buttonStyle(CarrierButtonStyle())
                    .disabled(zoom == nil)
                    .keyboardShortcut("0", modifiers: .command)
                Spacer(minLength: 0)
                IconButton(icon: .close, name: Copy.chatClose()) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s10)
            Divider()
            ScrollView([.horizontal, .vertical]) {
                Image(nsImage: image).resizable()
                    .frame(width: image.size.width * shown, height: image.size.height * shown)
                    .padding(Tokens.Space.s24)
                    .accessibilityLabel(image.accessibilityDescription ?? "")
            }
            .defaultScrollAnchor(.center)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
            .gesture(
                MagnifyGesture()
                    .updating($pinch) { value, state, _ in state = value.magnification }
                    .onEnded { zoom = clamped(chosen * $0.magnification) }
            )
        }
        .windowSheetSize(maxWidth: 900)
    }
}
