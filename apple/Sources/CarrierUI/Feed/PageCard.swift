import CarrierCore
import OSLog
import SwiftUI

extension EnvironmentValues {
    /// Opens a page large: the window's on the Mac and the stack's on the iPhone, since a row that scrolls away would take the view with it.
    @Entry public var opensPage: ((ChatPage, ConversationModel) -> Void)? = nil
}

/// An HTML page the agent shows (`html_show`): its title and Expand over the page itself, as tall as its content up to a limit. The look of the page is the agent's.
public struct PageCard: View {
    let page: ChatPage
    let rowId: String
    @Environment(\.feedActions) private var actions
    @Environment(\.opensPage) private var opensPage
    @State private var local = FeedRowState()

    public init(page: ChatPage, rowId: String) {
        self.page = page
        self.rowId = rowId
    }

    private var state: FeedRowState { actions.model?.state(ofRow: rowId) ?? local }

    public var body: some View {
        VStack(spacing: Tokens.Space.none) {
            HStack(spacing: Tokens.Space.s8) {
                Text(page.title).scaledFont(11.5, weight: .medium).lineLimit(1)
                Spacer(minLength: 0)
                #if os(macOS) // macOS only: the host's file is on the Mac's disk
                if let model = actions.model { PageBrowserButton(page: page, model: model) }
                #endif
                if let model = actions.model, let opensPage {
                    IconButton(icon: .arrowsMaximize, name: "\(Copy.chatPageExpand()), \(page.title)") { opensPage(page, model) }.fingerTall()
                }
            }
            .padding(.leading, Tokens.Space.s14).padding(.trailing, Tokens.Space.s6).padding(.vertical, Tokens.Space.s6)
            .background(Color.primary.opacity(0.045))
            PageSpace(height: Binding(get: { state.pageHeight }, set: { state.pageHeight = $0 })) { PageContent(page: page, model: actions.model, measured: $0) }
        }
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card))
        .glassSurface(.regular, flat: Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: Tokens.Radius.card))
        .accessibilityElement(children: .contain)
    }
}

#if os(macOS) // macOS only: the host's file is on the Mac's disk, and `NSWorkspace` opens it
/// Opens the host's copy of the page in the person's browser, once they know it has a network there; nothing when that file is not on this Mac.
public struct PageBrowserButton: View {
    let page: ChatPage
    let model: ConversationModel
    @State private var asks = false

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "dev.ashulab.carrier", category: "html-pages")

    public init(page: ChatPage, model: ConversationModel) { (self.page, self.model) = (page, model) }

    public var body: some View {
        if let file = model.file(of: page) {
            IconButton(icon: .externalLink, name: "\(Copy.chatPageLinkOpen()), \(page.title)") { asks = true }
                .alert(Copy.chatPageBrowserTitle(), isPresented: $asks) {
                    Button(Copy.alertCancel(), role: .cancel) {}
                    Button(Copy.chatPageLinkOpen()) { Self.open(file) }
                } message: {
                    Text(Copy.chatPageBrowserNote())
                }
        }
    }

    /// In the browser and not in the app of `.html` files, which can be an editor.
    private static func open(_ file: URL) {
        guard let browser = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!) else {
            log.error("a page was not opened: this Mac has no browser")
            return
        }
        NSWorkspace.shared.open([file], withApplicationAt: browser, configuration: NSWorkspace.OpenConfiguration()) { @Sendable _, error in
            if let error { log.error("a page was not opened in the browser: \(error.localizedDescription, privacy: .public)") }
        }
    }
}
#endif

/// As tall as the page says, and as it said last while a row that came back draws it again.
/// Each web view measures from the same height: a page of `100vh` and a margin measured from the kept one would grow each time its row came back.
struct PageSpace<Content: View>: View {
    @Binding var height: CGFloat?
    @ViewBuilder let content: (@escaping (CGFloat) -> Void) -> Content
    @State private var measured = false

    private static var first: CGFloat { 240 }
    private static var tallest: CGFloat { 600 }

    var body: some View {
        content {
            height = min(max($0.rounded(.up), 40), Self.tallest)
            measured = true
        }
        .frame(height: measured ? height : Self.first)
        .frame(height: height ?? Self.first, alignment: .top)
        .clipped()
    }
}

/// The page once the host gave it, a spinner until then, or why it cannot be shown with Try again.
public struct PageContent: View {
    let page: ChatPage
    let model: ConversationModel?
    let measured: ((CGFloat) -> Void)?
    @State private var html: String?
    @State private var problem: String?
    @State private var attempt = 0
    @State private var link: URL?
    @Environment(\.openURL) private var openURL

    public init(page: ChatPage, model: ConversationModel?, measured: ((CGFloat) -> Void)? = nil) {
        self.page = page
        self.model = model
        self.measured = measured
    }

    /// An address is shown whole or not opened: a cut one could hide what it carries.
    private static func fits(_ link: URL) -> Bool { link.absoluteString.count <= 2000 }

    public var body: some View {
        Group {
            if let html {
                WebPage(html: html, measured: measured, opens: { link = $0 }, failed: {
                    self.html = nil
                    problem = Copy.chatPageNotDrawn()
                }).accessibilityLabel(page.title)
            } else if let problem {
                VStack(spacing: Tokens.Space.s8) {
                    Text(problem).scaledFont(12).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button(Copy.pieceTryAgain()) { self.problem = nil; attempt += 1 }.buttonStyle(.carrier(.secondary, size: .small)).fingerTall()
                }
                .padding(Tokens.Space.s14)
            } else {
                ProgressView().controlSize(.small).accessibilityLabel(Copy.chatPageLoading())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // the page can dress a link as anything and put what it knows in the address, so the person sees where it goes
        .alert(Copy.chatPageLinkTitle(host: link?.host() ?? ""), isPresented: Binding(get: { link != nil }, set: { if $0 == false { link = nil } }), presenting: link) { link in
            Button(Copy.alertCancel(), role: .cancel) {}
            if Self.fits(link) { Button(Copy.chatPageLinkOpen()) { openURL(link) } }
        } message: { link in
            Text(Self.fits(link) ? link.absoluteString : Copy.chatPageLinkTooLong())
        }
        .task(id: attempt) {
            guard html == nil, let model else { return }
            switch await model.html(of: page) {
            case .success(let read): html = read
            case .failure(let why): if Task.isCancelled == false { problem = why.words }
            }
        }
    }
}
