import Foundation

/// An HTML page the agent shows in the conversation, as the host's `page` event says it: `id` is what `sessionPage` takes for its HTML.
public struct ChatPage: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }

    init?(_ event: ChatEvent) {
        guard event.kind == "page", let id = event.page else { return nil }
        self.init(id: id, title: event.title ?? "HTML")
    }
}

/// Why a page cannot be shown, in the person's language.
public struct PageProblem: Error, Equatable { public let words: String }

/// The reply of `sessionPage`.
struct SessionPage: Decodable {
    /// The HTML in base64.
    let data: Data
}

extension SessionsClient {
    /// A page is up to 5 MiB, which over a phone's connection takes a while.
    public func sessionPage(_ id: String, page: String) async throws -> String {
        let reply: SessionPage = try await link.read("sessionPage", fields: ",\"sessionId\":\(jsonString(id)),\"page\":\(jsonString(page))", timeout: 60)
        return String(decoding: reply.data, as: UTF8.self)
    }
}

extension ConversationModel {
    /// The pages read last, so a row that scrolls back or opens large does not ask for its page again.
    private static let pages: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>()
        cache.totalCostLimit = 32 << 20
        return cache
    }()

    /// The host's copy of the page on this Mac's disk; nil for a session of another host, or when it cannot be read.
    public func file(of page: ChatPage, places: CarrierPlaces = CarrierPlaces()) -> URL? {
        // both ids end up in a path
        guard key.host == ServerChoice.thisMacID, UUID(uuidString: key.id) != nil, UUID(uuidString: page.id) != nil else { return nil }
        let path = "\(places.sessionsData)/\(key.id)/pages/\(page.id).html"
        return FileManager.default.isReadableFile(atPath: path) ? URL(fileURLWithPath: path) : nil
    }

    /// The page's HTML, or why there is none in words for the person.
    public func html(of page: ChatPage) async -> Result<String, PageProblem> {
        if let known = Self.pages.object(forKey: page.id as NSString) { return .success(known as String) }
        do {
            let html = try await owner().sessionPage(sessionId, page: page.id)
            Self.pages.setObject(html as NSString, forKey: page.id as NSString, cost: html.utf8.count)
            return .success(html)
        } catch { return .failure(PageProblem(words: Self.words(error))) }
    }
}
