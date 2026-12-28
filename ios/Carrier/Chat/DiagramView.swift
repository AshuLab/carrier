import CarrierCore
import CarrierUI
import MermaidRender
import PDFKit
import SwiftUI

/// A Mermaid diagram as a page of vectors, which the large view zooms, and the small image of it that the feed shows. The library's own image is not used: at the phone's
/// scale a big diagram is hundreds of megabytes.
/// shortcut: drawn on the main thread, move it to the feed's prefetch if a conversation with many diagrams hitches.
@MainActor final class DrawnDiagram: Identifiable {
    let document: PDFDocument
    let image: UIImage
    let canvas: UIColor

    /// What was drawn, and what could not be (nil), by theme and source: a row asks each time it is drawn.
    private final class Kept { let diagram: DrawnDiagram?; init(_ diagram: DrawnDiagram?) { self.diagram = diagram } }
    private static let kept: NSCache<NSString, Kept> = {
        let cache = NSCache<NSString, Kept>()
        cache.totalCostLimit = 64 << 20
        return cache
    }()

    static func of(_ source: String, dark: Bool, accent: Color) -> DrawnDiagram? {
        let base = DiagramTheme(prefersDark: dark)
        // the library paints it under the labels and as the page, so it is the color the block has over the window (`CodeBlockView`'s flat fill)
        let canvas = UIColor(Color.themeWindow.mix(with: .black, by: dark ? 0.28 : 0.05, in: .device))
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light))
        let theme = DiagramTheme(
            ink: base.ink, secondaryTextColor: base.secondaryTextColor, tertiaryTextColor: base.tertiaryTextColor,
            canvas: canvas, accent: UIColor(accent), hairline: base.hairline, prefersDark: dark
        )
        let key = "\(theme.fingerprint)\n\(source)" as NSString
        if let known = kept.object(forKey: key) { return known.diagram }
        let diagram = isDrawableDiagram(source) ? DrawnDiagram(source, theme: theme) : nil
        let pixels = diagram.map { $0.image.size.width * $0.image.size.height * $0.image.scale * $0.image.scale } ?? 0
        kept.setObject(Kept(diagram), forKey: key, cost: Int(pixels) * 4)
        return diagram
    }

    private init?(_ source: String, theme: DiagramTheme) {
        guard let data = MermaidRenderer.pdfData(source: source, theme: theme), let document = PDFDocument(data: data), let page = document.page(at: 0)?.pageRef else { return nil }
        let size = page.getBoxRect(.mediaBox).size
        // as tall as the block shows it, and no wider than a phone on its side
        let scale = min(1, CodeBlockView.drawingHeight / size.height, 1_000 / size.width)
        let fitted = CGSize(width: size.width * scale, height: size.height * scale)
        self.document = document
        canvas = theme.canvas
        let format = UIGraphicsImageRendererFormat.preferred()
        // 4 bytes a pixel, which is what the cache counts
        format.preferredRange = .standard
        image = UIGraphicsImageRenderer(size: fitted, format: format).image { renderer in
            // a PDF page counts up from its foot
            renderer.cgContext.translateBy(x: 0, y: fitted.height)
            renderer.cgContext.scaleBy(x: scale, y: -scale)
            renderer.cgContext.drawPDFPage(page)
        }
        image.accessibilityLabel = MermaidRenderer.altText(source: source)
    }
}

/// Gives the messages under it their diagrams and opens the one tapped, or a page of the agent, over the whole screen. It is the stack's and not the row's: a row that scrolls away would take the screen with it.
struct DrawsDiagrams: ViewModifier {
    @State private var shown: DrawnDiagram?
    @State private var page: (page: ChatPage, model: ConversationModel)?

    func body(content: Content) -> some View {
        content
            .environment(\.drawsDiagram) { source, dark, accent in
                guard let diagram = DrawnDiagram.of(source, dark: dark, accent: accent) else { return .failed(Copy.chatDiagramFailed()) }
                return .image(diagram.image) { shown = diagram }
            }
            .environment(\.opensPage) { page = ($0, $1) }
            .fullScreenCover(item: $shown) { DiagramScreen(diagram: $0).themed() }
            .fullScreenCover(isPresented: Binding(get: { page != nil }, set: { if $0 == false { page = nil } })) {
                if let page { PageScreen(page: page.page, model: page.model).themed() }
            }
    }
}

/// The agent's page over the whole screen: it scrolls by itself.
private struct PageScreen: View {
    let page: ChatPage
    let model: ConversationModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PageContent(page: page, model: model)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(page.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(Copy.chatClose())
                    }
                }
        }
    }
}

/// A diagram over the whole screen: it opens fitted, and a pinch zooms it.
private struct DiagramScreen: View {
    let diagram: DrawnDiagram
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            DiagramPage(diagram: diagram)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(diagram.image.accessibilityLabel ?? "Mermaid")
                .background { Color(uiColor: diagram.canvas).ignoresSafeArea() }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(Copy.chatClose())
                    }
                }
        }
    }
}

private struct DiagramPage: UIViewRepresentable {
    let diagram: DrawnDiagram

    func makeCoordinator() -> EdgeCover { EdgeCover(color: diagram.canvas) }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePage
        view.pageShadowsEnabled = false
        view.backgroundColor = diagram.canvas
        // before the document: the view asks for the overlay as it takes the page
        view.pageOverlayViewProvider = context.coordinator
        view.document = diagram.document
        view.autoScales = true
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}

    /// PDFKit lays the page on white, which shows as a line where its edge falls between pixels: a frame of the page's own color goes over that edge.
    final class EdgeCover: NSObject, PDFPageOverlayViewProvider {
        private let color: UIColor

        init(color: UIColor) { self.color = color }

        func pdfView(_ view: PDFView, overlayViewFor page: PDFPage) -> UIView? {
            let overlay = UIView()
            overlay.isUserInteractionEnabled = false
            let edge = UIView(frame: overlay.bounds.insetBy(dx: -2, dy: -2))
            edge.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            edge.layer.borderWidth = 4
            edge.layer.borderColor = color.cgColor
            overlay.addSubview(edge)
            return overlay
        }
    }
}
