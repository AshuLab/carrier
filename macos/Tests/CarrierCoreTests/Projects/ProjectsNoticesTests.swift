import Foundation
import Testing
@testable import CarrierCore

// How the app follows a host's projects (docs/adr/server/0081): a host is read when it says its projects changed, when the connection is subscribed again and on a slow safety read, and at a pace while the model is not listening. Each host has its own model, so a notice of one reads that host and no other.

/// A model of a host on this Mac (so its pace is the one asked) over a client of `host`, and the link that client keeps (it asks for it at each request).
@MainActor private func projectsOf(_ host: LiveHost) -> (model: ProjectsModel, link: SessionsLink) {
    let link = SessionsLink(address: .unix(path: host.path), pace: { 0.02 }, looking: { true }, safety: { _ in 60 }, log: { _ in })
    let client = SessionsClient(address: { .unix(path: host.path) }, links: { _ in link })
    return (ProjectsModel(host: client, bundle: english.bundle, locale: english.locale, isLocal: { true }, name: { "Host" }), link)
}

@MainActor private func until(_ done: @MainActor () -> Bool) async -> Bool {
    for _ in 0..<6000 {
        if done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

@MainActor @Test func aBurstOfNoticesIsOneReadUnderWayAndOneMoreAndNeverAQueueOfReads() async throws {
    let host = LiveHost()
    defer { host.stop() }
    host.set(projects: ["/a"])
    let (model, _) = projectsOf(host)
    let following = Task { await model.follow(every: .milliseconds(10)) }
    defer { following.cancel() }
    #expect(await until { model.rows.map(\.path) == ["/a"] && host.projectListening == 1 })
    let before = host.asks("listProjects")
    host.hold(projects: 0.15)
    host.set(projects: ["/a", "/b"])
    host.notifyProjects()
    #expect(await until { host.asks("listProjects") == before + 1 })
    // the rest of the burst comes while that read is under way
    host.set(projects: ["/a", "/b", "/c"])
    for _ in 0..<30 { host.notifyProjects() }
    #expect(await until { model.rows.map(\.path) == ["/a", "/b", "/c"] })
    try await Task.sleep(for: .milliseconds(400))
    #expect(host.asks("listProjects") == before + 2)
}

@MainActor @Test func aHostThatPushesIsReadOnTheSafetyWaitWhenNoNoticeCame() async throws {
    let host = LiveHost()
    defer { host.stop() }
    host.set(projects: ["/a"])
    let (model, _) = projectsOf(host)
    let following = Task { await model.follow(every: .milliseconds(10), safety: .milliseconds(150)) }
    defer { following.cancel() }
    #expect(await until { model.rows.map(\.path) == ["/a"] && host.projectListening == 1 })
    let before = host.asks("listProjects")
    // a hand edit says nothing: the safety read finds it
    host.set(projects: ["/a", "/by-hand"])
    #expect(await until { model.rows.map(\.path) == ["/a", "/by-hand"] })
    // a loaded machine may read more than once while it waits: one is the least that finds the edit
    #expect(host.asks("listProjects") >= before + 1)
}

@MainActor @Test func aHostThatCannotBeAskedIsReadAtAPaceUntilItCanAndThenOnItsNotices() async throws {
    // the first ask finds nobody: the model reads at its pace and asks again for the notices
    let path = NSTemporaryDirectory() + "pj-\(UUID().uuidString.prefix(6)).sock"
    defer { try? FileManager.default.removeItem(atPath: path) }
    let link = SessionsLink(address: .unix(path: path), pace: { 0.02 }, looking: { true }, safety: { _ in 60 }, log: { _ in })
    let client = SessionsClient(address: { .unix(path: path) }, links: { _ in link })
    let model = ProjectsModel(host: client, bundle: english.bundle, locale: english.locale, isLocal: { true }, name: { "Host" })
    let following = Task { await model.follow(every: .milliseconds(20)) }
    defer { following.cancel() }
    #expect(await until { model.loaded && model.isListening == false })
    let host = LiveHost(path: path)
    defer { host.stop() }
    host.set(projects: ["/late"])
    #expect(await until { model.rows.map(\.path) == ["/late"] && model.isListening })
    let reads = host.asks("listProjects")
    try await Task.sleep(for: .milliseconds(400))
    #expect(host.asks("listProjects") == reads)
}

@Test func theNoticeOfTheProjectsAndTheRevisionOfTheListAreWhatTheServiceSays() throws {
    #expect(HostNotice(line: Data(#"{"event":"changed","topic":"projects","rev":"9f3c1a07be42d815"}"#.utf8)) == .projects(rev: "9f3c1a07be42d815"))
    // a notice with no revision says nothing the app can use
    #expect(HostNotice(line: Data(#"{"event":"changed","topic":"projects"}"#.utf8)) == nil)
    let reply = try JSONDecoder().decode(ProjectsListReply.self, from: Data(#"{"rev":"9f3c1a07be42d815","projects":[{"path":"/p","origin":"added","status":"ok","isGit":true,"repo":null}]}"#.utf8))
    #expect(reply.rev == "9f3c1a07be42d815" && reply.projects.count == 1)
    let subscribed = try JSONDecoder().decode(SubscribeReply.self, from: Data(#"{"rev":3,"cursors":{},"projectsRev":"9f3c1a07be42d815"}"#.utf8))
    #expect(subscribed.projectsRev == "9f3c1a07be42d815")
}
