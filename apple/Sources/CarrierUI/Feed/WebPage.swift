import CarrierCore
import OSLog
import SwiftUI
import WebKit

/// A page the agent wrote, run apart from the app: its scripts work, but it has no network, no storage and nowhere to navigate (docs/specs/html-pages.md).
/// A link is handed to `opens` when the person clicks it, never when a script does.
@MainActor struct WebPage {
    let html: String
    /// Told how tall the content is, for a page that stands in the feed, which then does not scroll; nil for one that scrolls by itself.
    var measured: ((CGFloat) -> Void)?
    var opens: (URL) -> Void = { _ in }
    /// The page cannot be drawn: its network rules failed, or its process ended twice.
    var failed: () -> Void = {}

    static let address = URL(string: "https://page.invalid/")!
    static let policy = [
        "sandbox allow-scripts", "default-src 'none'", "script-src 'unsafe-inline' 'unsafe-eval' data: blob:", "style-src 'unsafe-inline' data:",
        "img-src data: blob:", "font-src data:", "media-src data: blob:", "worker-src blob:",
    ].joined(separator: "; ")
    /// The policy does not cover WebRTC, which reaches any server.
    private static let noCalls = "delete window.RTCPeerConnection; delete window.webkitRTCPeerConnection;"
    /// Nor `<link rel="preconnect">`: the rules refuse whatever would leave.
    private static let rules = #"[{"trigger":{"url-filter":"^https?:"},"action":{"type":"block"}},{"trigger":{"url-filter":"^wss?:"},"action":{"type":"block"}}]"#
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "dev.ashulab.carrier", category: "html-pages")
    private static var compiled: WKContentRuleList?

    /// Before every page: without a doctype it is as tall as its view, and without a viewport a phone draws it 980 px wide and shrinks it. The page's own viewport wins.
    private static let opening = #"<!doctype html><meta name="viewport" content="width=device-width, initial-scale=1">"#

    /// `isTrusted` is false for a click a script made. The link of a drawing (SVG) has its address in `baseVal`.
    private static let links = """
    document.addEventListener('click', (event) => {
      const link = event.isTrusted && event.composedPath().find((node) => /^(a|area)$/i.test(node.tagName) && node.href);
      if (link) webkit.messageHandlers.page.postMessage({ link: String(link.href.baseVal ?? link.href) });
    }, true);
    """
    /// The content can be taller than a root of `height: 100%`, and a page with nothing in its flow (all of it absolute) is as tall as what scrolls.
    /// One that grows only as much as the view did follows the view (`100vh` and a margin), and answering it would grow the row without end.
    private static let height = """
    (() => {
      const { documentElement: root, body } = document;
      let last = null;
      const measure = () => {
        if (!body) return root.getBoundingClientRect().height;
        const box = body.getBoundingClientRect();
        return Math.max(root.getBoundingClientRect().height, box.top + scrollY + body.scrollHeight, box.height ? 0 : root.scrollHeight);
      };
      const say = () => {
        if (!innerHeight) return;
        const now = { height: measure(), view: innerHeight };
        const follows = last && now.view !== last.view && Math.abs((now.height - last.height) - (now.view - last.view)) < 1;
        const same = last && now.height === last.height;
        last = now;
        if (!follows && !same) webkit.messageHandlers.page.postMessage({ height: now.height });
      };
      const sizes = new ResizeObserver(say);
      const watch = (nodes) => { for (const node of nodes) if (node instanceof Element) sizes.observe(node); };
      watch([root, body, ...(body?.children ?? [])]);
      new MutationObserver((changes) => {
        for (const change of changes) if (change.target === body) watch(change.addedNodes);
        say();
      }).observe(root, { childList: true, subtree: true });
      addEventListener('load', say);
      say();
    })();
    """

    func makeCoordinator() -> Coordinator { Coordinator() }

    func make(_ coordinator: Coordinator) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        // a world of its own: the page's scripts cannot reach the handler
        configuration.userContentController.add(coordinator, contentWorld: .defaultClient, name: "page")
        configuration.userContentController.addUserScript(WKUserScript(source: Self.noCalls, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page))
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.links + (measured == nil ? "" : Self.height), injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        let view = PageWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = coordinator
        #if os(iOS)
        view.uiDelegate = coordinator
        view.scrollView.isScrollEnabled = measured == nil
        #else
        // a preview loads the address before the person chose to open it
        view.allowsLinkPreview = false
        view.passesScroll = measured != nil
        #endif
        return view
    }

    private func update(_ view: WKWebView, _ coordinator: Coordinator) {
        coordinator.measured = measured
        coordinator.open = opens
        coordinator.failed = failed
        guard coordinator.html != html else { return }
        coordinator.html = html
        coordinator.load(in: view)
    }

    /// The rules, compiled once for every page.
    private static func network() async throws -> WKContentRuleList? {
        if let compiled { return compiled }
        compiled = try await WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "html-pages", encodedContentRuleList: rules)
        return compiled
    }

    private static func dismantle(_ view: WKWebView) {
        view.stopLoading()
        view.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var measured: ((CGFloat) -> Void)?
        var open: ((URL) -> Void)?
        var failed: (() -> Void)?
        var html: String?
        /// The one navigation that is allowed: the page's own load.
        private var loads = false
        private var crashed = false

        /// Without its rules a page is not loaded: it is blank before it has a network.
        func load(in view: WKWebView) {
            Task { [weak view] in
                do {
                    guard let rules = try await WebPage.network(), let view else { return }
                    view.configuration.userContentController.add(rules)
                } catch {
                    WebPage.log.error("a page was not loaded, its network rules failed: \(error.localizedDescription, privacy: .public)")
                    failed?()
                    return
                }
                guard let view else { return }
                loads = true
                // the last header keeps the names of its links from being looked up
                let headers = ["Content-Type": "text/html; charset=utf-8", "Content-Security-Policy": WebPage.policy, "X-DNS-Prefetch-Control": "off"]
                let response = HTTPURLResponse(url: WebPage.address, statusCode: 200, httpVersion: nil, headerFields: headers)!
                view.loadSimulatedRequest(URLRequest(url: WebPage.address), response: response, responseData: Data((WebPage.opening + (html ?? "").trimmingPrefix("\u{FEFF}")).utf8))
            }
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

        /// The system ends the process of a page to get memory back: it is drawn again once.
        func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
            guard crashed == false else { failed?(); return }
            crashed = true
            load(in: view)
        }
    }
}

#if os(iOS)
extension WebPage.Coordinator: WKUIDelegate {
    /// Only what stays on the phone: the system's own menu, which a nil answer brings, opens the address, shares it or loads its preview.
    func webView(_ view: WKWebView, contextMenuConfigurationForElement element: WKContextMenuElementInfo, completionHandler: @escaping (UIContextMenuConfiguration?) -> Void) {
        guard let link = element.linkURL else { return completionHandler(nil) }
        completionHandler(UIContextMenuConfiguration(actionProvider: { _ in
            UIMenu(children: [UIAction(title: Copy.chatPageLinkCopy()) { _ in UIPasteboard.general.string = link.absoluteString }])
        }))
    }
}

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

    /// Only what stays on the Mac: Download Linked File and the like reach the network past every rule of the page.
    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        menu.items.removeAll { ["WKMenuItemIdentifierCopy", "WKMenuItemIdentifierCopyLink"].contains($0.identifier?.rawValue) == false }
    }

    override func scrollWheel(with event: NSEvent) {
        if passesScroll { nextResponder?.scrollWheel(with: event) } else { super.scrollWheel(with: event) }
    }
}
#endif
