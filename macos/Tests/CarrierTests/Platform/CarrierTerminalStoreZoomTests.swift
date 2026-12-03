import AppKit
import CarrierTerminal
import Foundation
import Testing
@testable import Carrier
@testable import CarrierCore

/// ⌘+, ⌘- and ⌘0 on a pane: its own size in the store, applied to its session; the preference and the other panes stay.
@MainActor
struct CarrierTerminalStoreZoomTests {
    private func makeStore(_ prefs: AppPreferences) -> CarrierTerminalStore {
        CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil), preferences: prefs, scheme: .dark, processEnvironment: ["SHELL": "/bin/sh"]
        )
    }

    private func preferences(size: Double? = 14) -> (AppPreferences, cleanup: () -> Void) {
        let suite = "carrier.store.zoom.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let prefs = AppPreferences(defaults: defaults)
        var terminal = prefs.terminal
        terminal.fontSizeOverride = size
        prefs.terminal = terminal
        return (prefs, { defaults.removePersistentDomain(forName: suite) })
    }

    private func size(_ session: TerminalSession) -> CGFloat { session.configuration.appearance.fontSize }

    @Test func aPaneZoomsAloneByOnePointAndActualSizeGivesTheSizeOfThePreferenceBack() throws {
        let (prefs, cleanup) = preferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }
        let first = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId
        let second = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId
        let one = try #require(store.session(for: first))
        let two = try #require(store.session(for: second))

        #expect(store.zoomText(.bigger, paneId: first) && store.zoomText(.bigger, paneId: first))
        #expect(size(one) == 16 && size(two) == 14)
        #expect(store.zoomText(.smaller, paneId: first))
        #expect(size(one) == 15)
        #expect(store.zoomText(.actual, paneId: first))
        #expect(size(one) == 14 && store.fontSizeOverrides[first] == nil)
        // the preference itself is the same
        #expect(prefs.terminal.fontSizeOverride == 14)
        #expect(store.zoomText(.bigger, paneId: UUID()) == false)
    }

    @Test func aStepBackOntoThePreferenceLeavesNoOwnSizeAndThePaneFollowsThePreferenceAgain() throws {
        let (prefs, cleanup) = preferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }
        let pane = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId
        let session = try #require(store.session(for: pane))
        store.zoomText(.bigger, paneId: pane)
        #expect(store.fontSizeOverrides[pane] == 15)
        store.zoomText(.smaller, paneId: pane)
        #expect(size(session) == 14 && store.fontSizeOverrides[pane] == nil)

        var terminal = prefs.terminal
        terminal.fontSizeOverride = 18
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(size(session) == 18)
    }

    @Test func theSizeStopsAtTheEndsOfTheRangeOfThePreference() throws {
        let (prefs, cleanup) = preferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }
        let pane = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId
        let session = try #require(store.session(for: pane))
        for _ in 0..<40 { store.zoomText(.bigger, paneId: pane) }
        #expect(size(session) == CGFloat(TerminalSettings.fontSizeRange.upperBound))
        for _ in 0..<40 { store.zoomText(.smaller, paneId: pane) }
        #expect(size(session) == CGFloat(TerminalSettings.fontSizeRange.lowerBound))
    }

    @Test func aChangeOfThePreferenceKeepsTheZoomAndANewPaneStartsAtThePreference() throws {
        let (prefs, cleanup) = preferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }
        let pane = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId
        let session = try #require(store.session(for: pane))
        store.zoomText(.bigger, paneId: pane)
        #expect(size(session) == 15)

        var terminal = prefs.terminal
        terminal.fontSizeOverride = 18
        prefs.terminal = terminal
        store.syncAppearance(preferences: prefs, scheme: .dark)
        #expect(size(session) == 15)

        let later = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId
        #expect(size(try #require(store.session(for: later))) == 18)
        // one more step counts from the pane's own size, and Actual Size goes to the new preference
        store.zoomText(.bigger, paneId: pane)
        #expect(size(session) == 16)
        store.zoomText(.actual, paneId: pane)
        #expect(size(session) == 18)
    }

    @Test func theZoomIsForgottenWhenThePaneClosesAndCommandEqualsIsBiggerText() async throws {
        let (prefs, cleanup) = preferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }
        let pane = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId
        let session = try #require(store.session(for: pane))
        store.focusedPaneResolverForTests = { pane }
        let equals = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0, context: nil,
            characters: "=", charactersIgnoringModifiers: "=", isARepeat: false, keyCode: 24
        ))
        #expect(store.handleKeyDownEvent(equals) == nil)
        #expect(size(session) == 15)
        #expect(store.fontSizeOverrides[pane] == 15)
        store.tearDown(paneId: pane)
        #expect(store.fontSizeOverrides[pane] == nil)
    }

    @Test func theMonitorTakesCommandEqualsAndLeavesShiftCommandEqualsAndCommandMinusToTheMenuAndPassesThroughWithNoPaneFocused() throws {
        let (prefs, cleanup) = preferences()
        defer { cleanup() }
        let store = makeStore(prefs)
        defer { store.teardownAll() }
        let pane = store.openTab(for: .terminal(UUID()), workingDirectory: "/tmp", command: "true").activePaneId
        let session = try #require(store.session(for: pane))
        func key(_ characters: String, _ flags: NSEvent.ModifierFlags, _ code: UInt16) throws -> NSEvent {
            try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
            ))
        }
        // no pane has the keyboard: nothing is taken
        store.focusedPaneResolverForTests = nil
        #expect(store.handleKeyDownEvent(try key("=", .command, 24)) != nil)
        #expect(size(session) == 14)

        store.focusedPaneResolverForTests = { pane }
        // the menu's ⇧⌘= (and ⌘-) is not the monitor's: one press is one point
        #expect(store.handleKeyDownEvent(try key("+", [.command, .shift], 24)) != nil)
        #expect(store.handleKeyDownEvent(try key("-", .command, 27)) != nil)
        #expect(size(session) == 14)
        #expect(store.handleKeyDownEvent(try key("=", .command, 24)) == nil)
        #expect(size(session) == 15)
    }
}
