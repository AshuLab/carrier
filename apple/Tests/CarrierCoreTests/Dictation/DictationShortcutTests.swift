import Foundation
import Testing
@testable import CarrierCore

private func record(_ keyCode: Int, _ characters: String, _ modifiers: ShortcutModifiers) -> ShortcutRecording {
    recordShortcut(keyCode: keyCode, characters: characters, modifiers: modifiers, bundle: english.bundle, locale: english.locale)
}

@Test func aShortcutIsKeptAsItIsAndAnythingElseReadsAsNothing() throws {
    for shortcut in [DictationShortcut.standard, try #require(DictationShortcut(stored: "9:2:D"))] {
        #expect(DictationShortcut(stored: shortcut.stored) == shortcut)
    }
    // no modifier, an unknown name for the key, a missing part, and text
    for stored in ["0:49:Space", "2:49:Space", "4:49:Spacebar", "4:49", "", "x:y:z", "4:0:"] {
        #expect(DictationShortcut(stored: stored) == nil, "\(stored)")
    }
}

