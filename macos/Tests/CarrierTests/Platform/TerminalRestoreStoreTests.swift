import CarrierTerminal
import Foundation
import Testing
@testable import Carrier
@testable import CarrierCore

/// Restoring a setting of Settings › Terminal reaches an open pane at once, for each kind of row: the row's ↺ takes the stored value out, and the pane has what an untouched
/// setting gives (`TerminalRestore`).
@MainActor
@Suite struct TerminalRestoreStoreTests {
    private func restored<Value: Equatable>(
        _ row: String, stored: Any, _ setting: KeyPath<TerminalConfiguration, Value>, sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let suite = "carrier.terminal.restorestore.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(defaults: defaults)
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: preferences, scheme: .dark, processEnvironment: ["SHELL": "/bin/sh"]
        )
        defer { store.teardownAll() }
        let session = try #require(store.session(for: store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId), sourceLocation: sourceLocation)
        let untouched = session.configuration[keyPath: setting]
        let row = try #require(TerminalRestore.row(id: row), sourceLocation: sourceLocation)
        #expect(TerminalRestore.isModified(row, in: defaults) == false, sourceLocation: sourceLocation)

        defaults.set(stored, forKey: try #require(row.keys.first, sourceLocation: sourceLocation))
        store.syncAppearance(preferences: preferences, scheme: .dark)
        #expect(TerminalRestore.isModified(row, in: defaults), sourceLocation: sourceLocation)
        #expect(session.configuration[keyPath: setting] != untouched, "the pane took the value", sourceLocation: sourceLocation)

        TerminalRestore.restore([row], in: defaults)
        store.syncAppearance(preferences: preferences, scheme: .dark)
        #expect(TerminalRestore.isModified(row, in: defaults) == false, sourceLocation: sourceLocation)
        #expect(session.configuration[keyPath: setting] == untouched, "the pane has its default again", sourceLocation: sourceLocation)
    }

    @Test func aSwitchComesBack() throws { try restored("blink-cursor", stored: !Preference.terminalCursorBlink.defaultValue, \.appearance.cursorBlink) }
    @Test func aSliderComesBack() throws { try restored("horizontal-padding", stored: 40.0, \.appearance.horizontalPadding) }
    @Test func aChoiceComesBack() throws { try restored("cursor-style", stored: "bar", \.appearance.cursorShape) }
    @Test func aPopUpThatFollowsComesBack() throws { try restored("size", stored: 20.0, \.appearance.fontSize) }
    @Test func aColourThatFollowsComesBack() throws { try restored("cursor-color", stored: "#ff0000", \.appearance.theme.cursor) }
    @Test func anOpacityThatFollowsComesBack() throws { try restored("terminal-opacity", stored: 0.5, \.appearance.backgroundOpacity) }
    @Test func aTextComesBack() throws { try restored("word-separators", stored: "xyz", \.behavior.wordSeparators) }
    @Test func anOrderedListComesBack() throws { try restored("fallback-font-list", stored: "Menlo", \.appearance.fallbackFonts) }
}
