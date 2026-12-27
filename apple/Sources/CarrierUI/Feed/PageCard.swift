import CarrierCore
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

    private static let tallest: CGFloat = 600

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
                if let model = actions.model, let opensPage {
                    IconButton(icon: .arrowsMaximize, name: "\(Copy.chatPageExpand()), \(page.title)") { opensPage(page, model) }.fingerTall()
                }
            }
            .padding(.leading, Tokens.Space.s14).padding(.trailing, Tokens.Space.s6).padding(.vertical, Tokens.Space.s6)
            .background(Color.primary.opacity(0.045))
            PageContent(page: page, model: actions.model) { state.pageHeight = min(max($0.rounded(.up), 40), Self.tallest) }
                .frame(height: state.pageHeight ?? 240)
        }
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card))
        .glassSurface(.regular, flat: Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: Tokens.Radius.card))
        .accessibilityElement(children: .contain)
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

    public var body: some View {
        Group {
            if let html {
                WebPage(html: html, measured: measured) { link = $0 }.accessibilityLabel(page.title)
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
            Button(Copy.chatPageLinkOpen()) { openURL(link) }
        } message: { link in
            Text(link.absoluteString.count > 300 ? link.absoluteString.prefix(300) + "…" : link.absoluteString)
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
