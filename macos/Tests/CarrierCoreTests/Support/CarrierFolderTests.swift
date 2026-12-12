import Foundation
import Testing
@testable import CarrierCore

@Test func theConfigFileIsInCarrierHomeWhenSetElseInTheHomeFolder() {
    #expect(configFilePath(environment: ["CARRIER_HOME": "/tmp/c"], home: "/Users/ana") == "/tmp/c/engine.json")
    #expect(configFilePath(environment: [:], home: "/Users/ana") == "/Users/ana/.carrier/engine.json")
}

@Test func theSocketIsUnderTheEnginesStateFolderOfTheCarrierFolder() {
    #expect(controlSocketPath(environment: ["CARRIER_HOME": "/tmp/c"], home: "/Users/ana") == "/tmp/c/engine/state/control.sock")
    #expect(controlSocketPath(environment: ["CARRIER_HOME": ""], home: "/Users/ana") == "/Users/ana/.carrier/engine/state/control.sock")
    #expect(controlSocketPath(environment: [:], home: "/Users/ana") == "/Users/ana/.carrier/engine/state/control.sock")
    #expect(engineFolder(environment: ["CARRIER_HOME": "/tmp/c"], home: "/Users/ana") == "/tmp/c/engine")
}

@Test func theSocketNeverReadsAConfigFile() throws {
    let folder = "/tmp/cc-home-\(UUID().uuidString.prefix(8))"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: folder) }
    try Data("{\"keep\":\"/data/solve\"}".utf8).write(to: URL(fileURLWithPath: folder + "/engine.json"))
    #expect(controlSocketPath(environment: ["CARRIER_HOME": folder], home: "/Users/ana") == folder + "/engine/state/control.sock")
}

@Test func theTopHoldsTheEditedFilesAndEachProcessSplitsItsFolderByLifecycle() {
    let places = CarrierPlaces(folder: "/h")
    #expect([places.engineConfig, places.sessionsConfig, places.providers, places.projects] == ["/h/engine.json", "/h/sessions.json", "/h/providers.json", "/h/projects.json"])
    #expect(places.projectsFolder == "/h/projects")
    #expect([places.engineLogs, places.engineStartLog, places.controlSocket] == ["/h/engine/logs", "/h/engine/logs/app-start.log", "/h/engine/state/control.sock"])
    #expect([places.sessionsSocket, places.sessionsStartLog, places.sessionsWorktrees, places.sessionsPending] == [
        "/h/sessions/state/sessions.sock", "/h/sessions/logs/app-start.log", "/h/sessions/worktrees", "/h/sessions/pending",
    ])
    #expect([places.terminals, places.dictations, places.dictationStatistics, places.dictationAudio] == [
        "/h/app/state/terminals.json", "/h/app/state/dictations.jsonl", "/h/app/state/dictation-statistics.json", "/h/app/state/audio",
    ])
    #expect([places.dictationLog, places.speechModels, places.terminalShell, places.sessionsIcons, places.backgrounds] == [
        "/h/app/logs/dictation.log", "/h/app/cache/models", "/h/app/cache/terminal-shell", "/h/sessions/project-icons", "/h/app/backgrounds",
    ])
}

@Test func theAppCacheIsMadeAndKeptOutOfBackups() throws {
    let folder = NSTemporaryDirectory() + "carrier-cache-" + UUID().uuidString
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let places = CarrierPlaces(folder: folder)
    #expect(prepareAppCache(places))
    let values = try URL(fileURLWithPath: places.appCache).resourceValues(forKeys: [.isExcludedFromBackupKey])
    #expect(values.isExcludedFromBackup == true)
}
