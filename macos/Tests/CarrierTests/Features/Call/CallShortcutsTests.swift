@testable import Carrier
import CarrierCore
import Foundation
import Testing

@MainActor private final class Board: GlobalShortcut {
    final class Key {}
    struct Entry { weak var key: Key?; let text: String; let pressed: () -> Void }
    var taken: Set<String> = []
    private var entries: [Entry] = []
    var live: [String] { entries.filter { $0.key != nil }.map(\.text).sorted() }

    func register(_ shortcut: DictationShortcut, pressed: @escaping () -> Void, released: @escaping () -> Void) -> AnyObject? {
        guard taken.contains(shortcut.text) == false else { return nil }
        let key = Key()
        entries.append(Entry(key: key, text: shortcut.text, pressed: pressed))
        return key
    }

    func press(_ text: String) { entries.last { $0.key != nil && $0.text == text }?.pressed() }
}

@Test @MainActor func aCallTakesTheKeysOfMuteAndHangUpOnlyWhileItLasts() throws {
    let name = "call-shortcuts-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let (board, preferences) = (Board(), AppPreferences(defaults: defaults))
    var ran: [CallAction] = []
    let keys = CallShortcuts(shortcuts: board, preferences: preferences) { ran.append($0) }
    keys.refresh()
    #expect(board.live.isEmpty)
    defaults.set("6:8:C", forKey: "call.shortcut.call")
    keys.refresh()
    #expect(board.live == ["⌥⇧ C"])
    board.press("⌥⇧ C")
    keys.inCall = true
    #expect(board.live == ["⌥⇧ H", "⌥⇧ M"])
    board.press("⌥⇧ M")
    // one combination for Call and Hang up does whichever is due
    preferences.setCallShortcut(.hangUp, preferences.callShortcut(.call))
    keys.refresh()
    board.press("⌥⇧ C")
    #expect(ran == [.call, .mute, .hangUp])
    keys.recording = true
    #expect(board.live.isEmpty)
    (keys.recording, board.taken) = (false, ["⌥⇧ C"])
    keys.inCall = false
    #expect(board.live.isEmpty && keys.problems[.call] != nil)
}
