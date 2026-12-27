import SwiftUI
import WebKit

/// A page the agent wrote, run apart from the app: its scripts work, but it has no network, no storage and nowhere to navigate (docs/specs/html-pages.md).
/// A link opens in the browser when the person clicks it, never when a script does.
@MainActor struct WebPage {
    let html: String
    /// Told how tall the content is, for a page that stands in the feed, which then does not scroll; nil for one that scrolls by itself.
    var measured: ((CGFloat) -> Void)?
    @Environment(\.openURL) private var openURL

    static let address = URL(string: "https://page.invalid/")!
    static let policy = [
        "sandbox allow-scripts", "default-src 'none'", "script-src 'unsafe-inline' 'unsafe-eval' data: blob:", "style-src 'unsafe-inline' data:",
        "img-src data: blob:", "font-src data:", "media-src data: blob:", "worker-src blob:",
    ].joined(separator: "; ")
    /// `isTrusted` is false for a click a script made.
    private static let links = """
    document.addEventListener('click', (event) => {
      const link = event.isTrusted && event.composedPath().find((node) => node.tagName === 'A' && node.href);
      if (link) webkit.messageHandlers.page.postMessage({ link: String(link.href) });
    }, true);
    """
    private static let height = """
    (() => {
      const say = () => webkit.messageHandlers.page.postMessage({ height: document.documentElement.getBoundingClientRect().height });
      new ResizeObserver(say).observe(document.documentElement);
      say();
    })();
    """

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func make(_ coordinator: Coordinator) -> PageWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        // a world of its own: the page's scripts cannot reach the handler
        configuration.userContentController.add(coordinator, contentWorld: .defaultClient, name: "page")
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.links + (measured == nil ? "" : Self.height), injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        let view = PageWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = coordinator
        #if os(iOS)
        view.scrollView.isScrollEnabled = measured == nil
        #else
        view.passesScroll = measured != nil
        #endif
        return view
    }

    private func update(_ view: WKWebView, _ coordinator: Coordinator) {
        coordinator.measured = measured
        coordinator.open = { openURL($0) }
        guard coordinator.html != html else { return }
        coordinator.html = html
        coordinator.load(in: view)
    }

    private static func dismantle(_ view: WKWebView) {
        view.stopLoading()
        view.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var measured: ((CGFloat) -> Void)?
        var open: ((URL) -> Void)?
        var html: String?
        /// The one navigation that is allowed: the page's own load.
        private var loads = false
        private var crashed = false

        func load(in view: WKWebView) {
            loads = true
            let headers = ["Content-Type": "text/html; charset=utf-8", "Content-Security-Policy": WebPage.policy]
            let response = HTTPURLResponse(url: WebPage.address, statusCode: 200, httpVersion: nil, headerFields: headers)!
            view.loadSimulatedRequest(URLRequest(url: WebPage.address), response: response, responseData: Data((html ?? "").utf8))
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let said = message.body as? [String: Any] else { return }
            if let height = said["height"] as? Double, height.isFinite, height > 0 { measured?(height) }
            if let link = said["link"] as? String, let url = URL(string: link), ["http", "https"].contains(url.scheme), url.host() != WebPage.address.host() { open?(url) }
        }

        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            if loads, action.targetFrame?.isMainFrame == true {
                loads = false
                return .allow
            }
            // a jump inside the page
            guard let url = action.request.url, url.host() == WebPage.address.host(), url.fragment != nil else { return .cancel }
            return .allow
        }

        /// The system ends the process of a page to get memory back: it is drawn again once, and one that ends twice stays blank.
        func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
            guard crashed == false else { return }
            crashed = true
            load(in: view)
        }
    }
}

#if os(iOS)
extension WebPage: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { make(context.coordinator) }
    func updateUIView(_ view: WKWebView, context: Context) { update(view, context.coordinator) }
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) { dismantle(view) }
}

private typealias PageWebView = WKWebView
#else
extension WebPage: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { make(context.coordinator) }
    func updateNSView(_ view: WKWebView, context: Context) { update(view, context.coordinator) }
    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) { dismantle(view) }
}

private final class PageWebView: WKWebView {
    /// The wheel moves the conversation and not the page.
    var passesScroll = false

    override func scrollWheel(with event: NSEvent) {
        if passesScroll { nextResponder?.scrollWheel(with: event) } else { super.scrollWheel(with: event) }
    }
}
#endif
