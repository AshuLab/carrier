import Foundation
import Testing
import WebKit

@testable import CarrierUI

/// A page runs its scripts and reaches nothing: every way out it tries is refused by the policy it is served with, and it cannot leave for another address.
@MainActor @Test func aPageRunsItsScriptsAndReachesNothing() async throws {
    let page = WebPage(html: """
    <!doctype html><script>
    window.refused = [];
    document.addEventListener('securitypolicyviolation', (event) => refused.push(event.effectiveDirective));
    </script><img src="https://out.invalid/a.png"><script src="https://out.invalid/a.js"></script><link rel="stylesheet" href="https://out.invalid/a.css"><iframe src="https://out.invalid/"></iframe>
    <script>
    fetch('https://out.invalid/').catch(() => {});
    try { localStorage.a = 1; window.storage = 'open' } catch { window.storage = 'closed' }
    setTimeout(() => { location.href = 'https://out.invalid/' }, 50);
    </script>
    """)
    let coordinator = page.makeCoordinator()
    let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
    view.navigationDelegate = coordinator
    coordinator.html = page.html
    coordinator.load(in: view)
    var said: [String] = []
    for _ in 0..<100 where said.count < 5 {
        try await Task.sleep(for: .milliseconds(100))
        said = (try? await view.evaluateJavaScript("window.refused || []")) as? [String] ?? []
    }
    #expect(Set(said) == ["img-src", "script-src-elem", "style-src-elem", "frame-src", "connect-src"])
    #expect(try await view.evaluateJavaScript("window.storage") as? String == "closed")
    try await Task.sleep(for: .milliseconds(300))
    #expect(view.url?.host() == WebPage.address.host())
}
