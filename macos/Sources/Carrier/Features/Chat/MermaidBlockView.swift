import CarrierCore
import CarrierUI
import SwiftUI

/// A diagram of an agent's message: drawn in the card of a code block, with the code a click away. One that cannot be drawn is its code, and says so.
struct MermaidBlockView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme
    @Environment(\.windowSize) private var window
    let source: String
    @State private var large = false

    var body: some View {
        let image = mermaidImage(source, dark: scheme == .dark, accent: NSColor(theme.accent))
        CodeBlockView(language: "Mermaid", code: source, drawing: image, problem: image == nil ? Copy.chatDiagramFailed() : nil, expand: { large = true })
            .sheet(isPresented: $large) {
                if let image {
                    let size = sheetSize(windowWidth: window.width, windowHeight: window.height, maxWidth: 900)
                    DiagramSheet(image: image, size: CGSize(width: size.width, height: size.height)) { large = false }
                }
            }
    }
}

/// The diagram large: it opens fitted, the slider or a pinch zooms it and it scrolls.
private struct DiagramSheet: View {
    let image: NSImage
    let size: CGSize
    let close: () -> Void
    @State private var zoom: CGFloat
    @GestureState private var pinch: CGFloat = 1

    private static let zooms: ClosedRange<CGFloat> = 0.25...4

    init(image: NSImage, size: CGSize, close: @escaping () -> Void) {
        self.image = image
        self.size = size
        self.close = close
        let fit = min((size.width - 48) / image.size.width, (size.height - 96) / image.size.height)
        _zoom = State(initialValue: min(max(fit, Self.zooms.lowerBound), 2))
    }

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            HStack {
                Slider(value: $zoom, in: Self.zooms) { Text(Copy.chatDiagramZoom()) }.labelsHidden().frame(width: 180)
                Spacer()
                IconButton(icon: .close, name: Copy.chatClose(), action: close).keyboardShortcut(.cancelAction)
            }
            .padding(Tokens.Space.s12)
            ScrollView([.horizontal, .vertical]) {
                Image(nsImage: image).resizable()
                    .frame(width: image.size.width * zoom * pinch, height: image.size.height * zoom * pinch)
                    .padding(Tokens.Space.s24)
                    .accessibilityLabel(image.accessibilityDescription ?? "")
            }
            .defaultScrollAnchor(.center)
            .gesture(
                MagnifyGesture()
                    .updating($pinch) { value, state, _ in state = value.magnification }
                    .onEnded { zoom = min(max(zoom * $0.magnification, Self.zooms.lowerBound), Self.zooms.upperBound) }
            )
        }
        .frame(width: size.width, height: size.height)
    }
}
