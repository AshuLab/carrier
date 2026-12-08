import Foundation
import Testing

// The View sheet of Settings > Remote Hosts (docs/macos/settings-servers.md) has the switch "Notify me about this host": the person's mute of the host, kept with Save. A view is not drawn here, so the sheet's
// source is read for what it must hold: the row, its words and the one place a mute is written.

@Test func theViewSheetHasTheSwitchThatMutesTheHostAndKeepsItWithSave() throws {
    let files = try swiftFiles(under: testPaths().sources, minimum: 100).filter { $0.lastPathComponent == "HostSheet.swift" }
    #expect(files.count == 1)
    let code = try String(contentsOf: #require(files.first), encoding: .utf8)
    #expect(code.contains("Copy.serversNotifyTitle()") && code.contains("Copy.serversNotifyDetail()"), "the row and its detail")
    #expect(code.contains(".toggleStyle(.switch)") && code.contains("$notifies"), "a switch, on while the host is not muted")
    #expect(code.contains("setMuted(notifies == false"), "kept through the preference, by host id, where This Mac and a host that is gone cannot be muted")
    #expect(code.contains("isMuted(record.id.uuidString"), "and read from it")
}
