import Foundation
import Network
import Testing
import WebKit

@testable import CarrierUI

/// Counts who connects to it, over the loopback.
private final class Door: @unchecked Sendable {
    private let listener: NWListener
    private let lock = NSLock()
    private var count = 0
    var knocks: Int { lock.withLock { count } }
    var port: UInt16 { listener.port?.rawValue ?? 0 }

    init() async throws {
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionHandler = { [self] in
            lock.withLock { count += 1 }
            $0.cancel()
        }
        listener.start(queue: .global())
        for _ in 0..<50 where port == 0 { try await Task.sleep(for: .milliseconds(20)) }
    }

    func close() { listener.cancel() }
}

@MainActor private func shown(_ page: CarrierUI.WebPage) -> (view: WKWebView, coordinator: CarrierUI.WebPage.Coordinator) {
    let coordinator = page.makeCoordinator()
    let view = page.make(coordinator)
    view.frame = CGRect(x: 0, y: 0, width: 300, height: 240)
    coordinator.measured = page.measured
    coordinator.html = page.html
    coordinator.load(in: view)
    return (view, coordinator)
}

/// A page runs its scripts and reaches nothing: every way out it tries is refused, and it cannot leave for another address.
@MainActor @Test func aPageRunsItsScriptsAndReachesNothing() async throws {
    let door = try await Door()
    defer { door.close() }
    let out = "http://127.0.0.1:\(door.port)"
    let (view, coordinator) = shown(CarrierUI.WebPage(html: """
    <script>
    window.refused = [];
    document.addEventListener('securitypolicyviolation', (event) => refused.push(event.effectiveDirective));
    </script><link rel="preconnect" href="\(out)"><link rel="preconnect" href="https://127.0.0.1:\(door.port)">
    <img src="\(out)/a.png"><script src="\(out)/a.js"></script><link rel="stylesheet" href="\(out)/a.css"><iframe src="\(out)/"></iframe>
    <img id="inside" src="data:image/gif;base64,R0lGODlhAQABAAAAACH5BAEKAAEALAAAAAABAAEAAAICTAEAOw==">
    <script>
    fetch('\(out)/').catch(() => {});
    try { localStorage.a = 1; window.storage = 'open' } catch { window.storage = 'closed' }
    window.calls = typeof RTCPeerConnection + typeof webkitRTCPeerConnection;
    setTimeout(() => { location.href = '\(out)/' }, 50);
    </script>
    """))
    var said: [String] = []
    for _ in 0..<100 where said.count < 5 {
        try await Task.sleep(for: .milliseconds(100))
        said = (try? await view.evaluateJavaScript("window.refused || []")) as? [String] ?? []
    }
    #expect(Set(said) == ["img-src", "script-src-elem", "style-src-elem", "frame-src", "connect-src"])
    #expect(try await view.evaluateJavaScript("window.storage") as? String == "closed")
    #expect(try await view.evaluateJavaScript("window.calls") as? String == "undefinedundefined")
    #expect(try await view.evaluateJavaScript("inside.naturalWidth") as? Int == 1)
    try await Task.sleep(for: .milliseconds(700))
    #expect(door.knocks == 0)
    withExtendedLifetime(coordinator) {}
}

/// The row takes the height a page says: one taller than its root is seen whole, and one as tall as its view does not grow without end.
@MainActor @Test(arguments: [
    ("<style>html,body{height:100%;margin:0}</style><div style='height:500px'></div>", 500, 1),
    ("<style>body{min-height:100vh}</style>one line", 256, 1),
    ("<style>body{margin:0}</style><div style='height:90px'></div>", 90, 1),
])
func aPageSaysHowTallItIs(html: String, tall: CGFloat, times: Int) async throws {
    var heights: [CGFloat] = []
    var resize: (CGFloat) -> Void = { _ in }
    let (view, coordinator) = shown(CarrierUI.WebPage(html: html, measured: { heights.append($0); resize($0) }))
    resize = { [weak view] in view?.frame.size.height = $0 }
    #if os(macOS)
    let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(view)
    window.setFrameOrigin(NSPoint(x: -5000, y: -5000))
    window.orderBack(nil)
    defer { window.close() }
    #endif
    try await Task.sleep(for: .seconds(2))
    #expect(heights.last == tall, "\(heights)")
    #expect(Set(heights).count == times, "\(heights)")
    withExtendedLifetime(coordinator) {}
}
