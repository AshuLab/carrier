import Foundation
import Testing

@testable import CarrierCore

private let fixtures = testPaths().root.appendingPathComponent("ios/Carrier/Fixtures").path

/// The share sheet against the phone's fake servers.
@MainActor private func sharing(_ test: (ShareModel, ServerRegistry) async throws -> Void) async throws {
    let registry = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore(), thisMac: false)
    let hosts = try FixtureHosts(plan: FixtureHosts.Plan(fixtures: fixtures), registry: registry, down: false, reading: false)
    defer { hosts.stop() }
    try await test(ShareModel(registry.shareAccess(asksPerson: false)), registry)
}

@MainActor private func picture() throws -> AttachedFile {
    AttachedFile(path: try #require(droppedImageFile(Data("a picture".utf8), ext: "jpg")).path, kind: .image)
}

@Suite @MainActor struct ShareModelTests {
    @Test func theSessionsOfTheServersComeMostRecentFirstAndTheSilentOnesAreNamed() async throws {
        try await sharing { model, _ in
            await model.read()
            #expect(model.reading == false)
            #expect(Set(model.targets.map(\.host.name)) == ["Mac Studio", "Work Mac"])
            #expect(model.targets.map(\.session.lastActiveAt) == model.targets.map(\.session.lastActiveAt).sorted(by: >))
            #expect(Set(model.silent) == ["Home server", "build-box"], "one asks for a token it has not, the other does not answer")
            let title = try #require(model.targets.last?.title)
            model.search = title.uppercased()
            #expect(model.shown.isEmpty == false && model.shown.allSatisfy { $0.title == title })
        }
    }

    @Test func aPictureAndItsWordsReachTheSessionChosen() async throws {
        try await sharing { model, _ in
            await model.read()
            let target = try #require(model.targets.first { $0.title == "Release 0.36.0" })
            model.files = [try picture()]
            defer { try? FileManager.default.removeItem(atPath: (model.files[0].path as NSString).deletingLastPathComponent) }
            model.text = " look at this "
            model.chosen = target.id
            #expect(model.canSend == false, "still being copied")
            model.attaching = false
            #expect(await model.send(), "\(model.problem ?? "")")
            let client = SessionsClient(address: { .remote(target.host.url, token: target.host.token, service: .sessions) })
            let said = try await client.eventsBefore(target.session.id, before: nil, limit: 20)
            let words = String(describing: said)
            #expect(words.contains("look at this") && words.contains("Image "))
            #expect(words.contains(model.files[0].path) == false, "the message names the server's copy, not the phone's")
        }
    }

    @Test func whatWasHalfWrittenInTheChatIsStillThere() async throws {
        try await sharing { model, _ in
            await model.read()
            let before = try #require(model.targets.first { $0.title == "Release 0.36.0" })
            let client = SessionsClient(address: { .remote(before.host.url, token: before.host.token, service: .sessions) })
            try await client.setDraft(before.session.id, draft: SessionDraftRecord(text: "half written", files: [], references: [], updatedAt: 1))
            let again = ShareModel(ShareAccess(hosts: model.hosts, asksPerson: false))
            await again.read()
            (again.text, again.attaching, again.chosen) = ("from the sheet", false, before.id)
            #expect(await again.send(), "\(again.problem ?? "")")
            let listed = try await client.list(archived: false).first { $0.id == before.session.id }
            #expect(listed?.draft?.text == "half written")
        }
    }

    @Test func whatTheServerRefusesIsToldAndCanBeTriedAgain() async throws {
        try await sharing { model, _ in
            await model.read()
            model.attaching = false
            model.files = [AttachedFile(path: "/nowhere/gone.jpg", kind: .image)]
            model.chosen = model.targets.first?.id
            #expect(await model.send() == false)
            #expect(model.problem != nil && model.canSend)
        }
    }

    @Test func aHiddenServerIsNotOffered() async throws {
        try await sharing { _, registry in
            for case .remote(let record) in registry.choices where record.name == "Work Mac" { registry.setHidden(true, for: record) }
            #expect(registry.shareAccess(asksPerson: true).hosts.map(\.name).contains("Work Mac") == false)
        }
    }
}
