import Foundation

/// The pages of the phone's `pages` tour: one with a script, and one the host no longer has (`html_show`, docs/specs/html-pages.md).
let fixturePages: [[String: Any]] = [
    ["kind": "page", "page": "d0000000-0000-4000-8000-000000000001", "title": "Sales", "html": """
    <!doctype html><meta name="viewport" content="width=device-width"><body style="margin:0;padding:20px;font:17px system-ui;background:#0f172a;color:#e2e8f0">
    <h1 style="font-size:20px">Sales by month</h1><button onclick="this.textContent='It was tapped'">Tap me</button> <a href="https://example.com/sales?from=page" style="color:inherit">Source</a><div style="height:180px;margin-top:16px;background:#4f46e5"></div></body>
    """],
    ["kind": "page", "page": "d0000000-0000-4000-8000-000000000002", "title": "A page that is gone"],
]

extension FixtureServer {
    /// The page of a `page` event, whose HTML the fixture carries in the event itself (`html`); one with none is a page that is gone.
    static func pageReply(_ id: Int, _ page: String, in events: [[String: Any]]) -> Data {
        guard let html = events.first(where: { $0["page"] as? String == page })?["html"] as? String else { return refused(id, "page.missing", "This page is no longer there") }
        return answer(id, ["data": Data(html.utf8).base64EncodedString()])
    }
}
