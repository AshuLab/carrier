import AppKit
import Carbon.HIToolbox
import GhosttyVt

/// macOS key events into libghostty-vt's key model.
enum KeyMapping {
    static func input(for event: NSEvent, optionAsAlt: OptionAsAlt) -> TerminalEngine.KeyInput {
        let flags = event.modifierFlags
        let raw = flags.rawValue
        let mods = Self.mods(flags)

        // Option composes (é, ñ, ∑) unless that Option key is set to send Alt.
        let rightOption = raw & UInt(NX_DEVICERALTKEYMASK) != 0
        let optionIsAlt = switch optionAsAlt {
        case .off: false
        case .both: true
        case .left: flags.contains(.option) && rightOption == false
        case .right: flags.contains(.option) && rightOption
        }
        var textFlags = flags.intersection([.shift, .capsLock])
        if flags.contains(.option), optionIsAlt == false { textFlags.insert(.option) }
        let produced = event.type == .keyDown ? (event.characters(byApplyingModifiers: textFlags) ?? "") : ""
        let text = printable(produced)

        var consumed: GhosttyMods = 0
        if text.isEmpty == false {
            if flags.contains(.shift) { consumed |= GhosttyMods(GHOSTTY_MODS_SHIFT) }
            if textFlags.contains(.option) { consumed |= GhosttyMods(GHOSTTY_MODS_ALT) }
        }
        let base = event.characters(byApplyingModifiers: [])?.unicodeScalars.first
        let unshifted = base.flatMap { printable(String($0)).isEmpty ? nil : $0.value } ?? 0

        return TerminalEngine.KeyInput(
            key: key(Int(event.keyCode)), mods: mods, consumedMods: consumed,
            text: text, unshifted: unshifted
        )
    }

    /// The keyboard's scrolling, as in Terminal.app and Ghostty: ⇧ or ⌘ with Page Up/Down a page, ⌘Home/⌘End the top
    /// and bottom of the history, ⌘↑/⌘↓ the previous and next command. nil for any other key.
    static func scrollAction(for event: NSEvent) -> ScrollAction? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .function, .numericPad])
        switch (Int(event.keyCode), flags) {
        case (kVK_PageUp, .shift), (kVK_PageUp, .command): return .pageUp
        case (kVK_PageDown, .shift), (kVK_PageDown, .command): return .pageDown
        case (kVK_Home, .command): return .top
        case (kVK_End, .command): return .bottom
        case (kVK_UpArrow, .command): return .previousPrompt
        case (kVK_DownArrow, .command): return .nextPrompt
        default: return nil
        }
    }

    /// The key may make text the system's input methods should see: no Ctrl, no ⌘, and Option only when it composes
    /// (not set to send Alt).
    static func composesText(_ event: NSEvent, optionAsAlt: OptionAsAlt) -> Bool {
        let flags = event.modifierFlags
        guard flags.isDisjoint(with: [.control, .command]) else { return false }
        guard flags.contains(.option) else { return true }
        let rightOption = flags.rawValue & UInt(NX_DEVICERALTKEYMASK) != 0
        return switch optionAsAlt {
        case .off: true
        case .both: false
        case .left: rightOption
        case .right: rightOption == false
        }
    }

    /// Modifier keys with their side, as the encoders want them.
    static func mods(_ flags: NSEvent.ModifierFlags) -> GhosttyMods {
        let raw = flags.rawValue
        var mods: GhosttyMods = 0
        if flags.contains(.shift) { mods |= GhosttyMods(GHOSTTY_MODS_SHIFT); if raw & UInt(NX_DEVICERSHIFTKEYMASK) != 0 { mods |= GhosttyMods(GHOSTTY_MODS_SHIFT_SIDE) } }
        if flags.contains(.control) { mods |= GhosttyMods(GHOSTTY_MODS_CTRL); if raw & UInt(NX_DEVICERCTLKEYMASK) != 0 { mods |= GhosttyMods(GHOSTTY_MODS_CTRL_SIDE) } }
        if flags.contains(.option) { mods |= GhosttyMods(GHOSTTY_MODS_ALT); if raw & UInt(NX_DEVICERALTKEYMASK) != 0 { mods |= GhosttyMods(GHOSTTY_MODS_ALT_SIDE) } }
        if flags.contains(.command) { mods |= GhosttyMods(GHOSTTY_MODS_SUPER); if raw & UInt(NX_DEVICERCMDKEYMASK) != 0 { mods |= GhosttyMods(GHOSTTY_MODS_SUPER_SIDE) } }
        if flags.contains(.capsLock) { mods |= GhosttyMods(GHOSTTY_MODS_CAPS_LOCK) }
        return mods
    }

    /// The encoder wants the plain character: no C0 controls, no DEL, no AppKit function-key codes.
    static func printable(_ text: String) -> String {
        let ok = text.unicodeScalars.allSatisfy { scalar in
            scalar.value >= 0x20 && scalar.value != 0x7F && (0xF700...0xF8FF).contains(scalar.value) == false
        }
        return ok ? text : ""
    }

    static func key(_ code: Int) -> GhosttyKey {
        switch code {
        case kVK_ANSI_A: GHOSTTY_KEY_A
        case kVK_ANSI_B: GHOSTTY_KEY_B
        case kVK_ANSI_C: GHOSTTY_KEY_C
        case kVK_ANSI_D: GHOSTTY_KEY_D
        case kVK_ANSI_E: GHOSTTY_KEY_E
        case kVK_ANSI_F: GHOSTTY_KEY_F
        case kVK_ANSI_G: GHOSTTY_KEY_G
        case kVK_ANSI_H: GHOSTTY_KEY_H
        case kVK_ANSI_I: GHOSTTY_KEY_I
        case kVK_ANSI_J: GHOSTTY_KEY_J
        case kVK_ANSI_K: GHOSTTY_KEY_K
        case kVK_ANSI_L: GHOSTTY_KEY_L
        case kVK_ANSI_M: GHOSTTY_KEY_M
        case kVK_ANSI_N: GHOSTTY_KEY_N
        case kVK_ANSI_O: GHOSTTY_KEY_O
        case kVK_ANSI_P: GHOSTTY_KEY_P
        case kVK_ANSI_Q: GHOSTTY_KEY_Q
        case kVK_ANSI_R: GHOSTTY_KEY_R
        case kVK_ANSI_S: GHOSTTY_KEY_S
        case kVK_ANSI_T: GHOSTTY_KEY_T
        case kVK_ANSI_U: GHOSTTY_KEY_U
        case kVK_ANSI_V: GHOSTTY_KEY_V
        case kVK_ANSI_W: GHOSTTY_KEY_W
        case kVK_ANSI_X: GHOSTTY_KEY_X
        case kVK_ANSI_Y: GHOSTTY_KEY_Y
        case kVK_ANSI_Z: GHOSTTY_KEY_Z
        case kVK_ANSI_0: GHOSTTY_KEY_DIGIT_0
        case kVK_ANSI_1: GHOSTTY_KEY_DIGIT_1
        case kVK_ANSI_2: GHOSTTY_KEY_DIGIT_2
        case kVK_ANSI_3: GHOSTTY_KEY_DIGIT_3
        case kVK_ANSI_4: GHOSTTY_KEY_DIGIT_4
        case kVK_ANSI_5: GHOSTTY_KEY_DIGIT_5
        case kVK_ANSI_6: GHOSTTY_KEY_DIGIT_6
        case kVK_ANSI_7: GHOSTTY_KEY_DIGIT_7
        case kVK_ANSI_8: GHOSTTY_KEY_DIGIT_8
        case kVK_ANSI_9: GHOSTTY_KEY_DIGIT_9
        case kVK_ANSI_Grave: GHOSTTY_KEY_BACKQUOTE
        case kVK_ANSI_Minus: GHOSTTY_KEY_MINUS
        case kVK_ANSI_Equal: GHOSTTY_KEY_EQUAL
        case kVK_ANSI_LeftBracket: GHOSTTY_KEY_BRACKET_LEFT
        case kVK_ANSI_RightBracket: GHOSTTY_KEY_BRACKET_RIGHT
        case kVK_ANSI_Backslash: GHOSTTY_KEY_BACKSLASH
        case kVK_ANSI_Semicolon: GHOSTTY_KEY_SEMICOLON
        case kVK_ANSI_Quote: GHOSTTY_KEY_QUOTE
        case kVK_ANSI_Comma: GHOSTTY_KEY_COMMA
        case kVK_ANSI_Period: GHOSTTY_KEY_PERIOD
        case kVK_ANSI_Slash: GHOSTTY_KEY_SLASH
        case kVK_ISO_Section: GHOSTTY_KEY_INTL_BACKSLASH
        case kVK_Return: GHOSTTY_KEY_ENTER
        case kVK_Tab: GHOSTTY_KEY_TAB
        case kVK_Space: GHOSTTY_KEY_SPACE
        case kVK_Delete: GHOSTTY_KEY_BACKSPACE
        case kVK_ForwardDelete: GHOSTTY_KEY_DELETE
        case kVK_Escape: GHOSTTY_KEY_ESCAPE
        case kVK_Home: GHOSTTY_KEY_HOME
        case kVK_End: GHOSTTY_KEY_END
        case kVK_PageUp: GHOSTTY_KEY_PAGE_UP
        case kVK_PageDown: GHOSTTY_KEY_PAGE_DOWN
        case kVK_LeftArrow: GHOSTTY_KEY_ARROW_LEFT
        case kVK_RightArrow: GHOSTTY_KEY_ARROW_RIGHT
        case kVK_UpArrow: GHOSTTY_KEY_ARROW_UP
        case kVK_DownArrow: GHOSTTY_KEY_ARROW_DOWN
        case kVK_Help: GHOSTTY_KEY_INSERT
        case kVK_F1: GHOSTTY_KEY_F1
        case kVK_F2: GHOSTTY_KEY_F2
        case kVK_F3: GHOSTTY_KEY_F3
        case kVK_F4: GHOSTTY_KEY_F4
        case kVK_F5: GHOSTTY_KEY_F5
        case kVK_F6: GHOSTTY_KEY_F6
        case kVK_F7: GHOSTTY_KEY_F7
        case kVK_F8: GHOSTTY_KEY_F8
        case kVK_F9: GHOSTTY_KEY_F9
        case kVK_F10: GHOSTTY_KEY_F10
        case kVK_F11: GHOSTTY_KEY_F11
        case kVK_F12: GHOSTTY_KEY_F12
        case kVK_ANSI_Keypad0: GHOSTTY_KEY_NUMPAD_0
        case kVK_ANSI_Keypad1: GHOSTTY_KEY_NUMPAD_1
        case kVK_ANSI_Keypad2: GHOSTTY_KEY_NUMPAD_2
        case kVK_ANSI_Keypad3: GHOSTTY_KEY_NUMPAD_3
        case kVK_ANSI_Keypad4: GHOSTTY_KEY_NUMPAD_4
        case kVK_ANSI_Keypad5: GHOSTTY_KEY_NUMPAD_5
        case kVK_ANSI_Keypad6: GHOSTTY_KEY_NUMPAD_6
        case kVK_ANSI_Keypad7: GHOSTTY_KEY_NUMPAD_7
        case kVK_ANSI_Keypad8: GHOSTTY_KEY_NUMPAD_8
        case kVK_ANSI_Keypad9: GHOSTTY_KEY_NUMPAD_9
        case kVK_ANSI_KeypadDecimal: GHOSTTY_KEY_NUMPAD_DECIMAL
        case kVK_ANSI_KeypadMultiply: GHOSTTY_KEY_NUMPAD_MULTIPLY
        case kVK_ANSI_KeypadPlus: GHOSTTY_KEY_NUMPAD_ADD
        case kVK_ANSI_KeypadMinus: GHOSTTY_KEY_NUMPAD_SUBTRACT
        case kVK_ANSI_KeypadDivide: GHOSTTY_KEY_NUMPAD_DIVIDE
        case kVK_ANSI_KeypadEnter: GHOSTTY_KEY_NUMPAD_ENTER
        case kVK_ANSI_KeypadEquals: GHOSTTY_KEY_NUMPAD_EQUAL
        case kVK_ANSI_KeypadClear: GHOSTTY_KEY_NUM_LOCK
        default: GHOSTTY_KEY_UNIDENTIFIED
        }
    }
}
