import Foundation

extension AppPreferences {
    /// Settings for the embedded terminal (theme override, font overrides, cursor, padding, contrast, panes, input, scrollback, close confirmation).
    public var terminal: TerminalSettings {
        get {
            TerminalSettings(
                themeOverride: value(Preference.terminalTheme),
                fontFamilyOverride: value(Preference.terminalFontFamily),
                fontSizeOverride: value(Preference.terminalFontSize),
                fontLigaturesOverride: value(Preference.terminalFontLigatures),
                fontThicken: value(Preference.terminalFontThicken),
                boldAsBright: value(Preference.terminalColorsBoldAsBright),
                style: value(Preference.terminalStyle),
                shellPath: value(Preference.terminalShellPath),
                shell: shell,
                opacity: value(Preference.terminalOpacity),
                cursorStyle: value(Preference.terminalCursorStyle),
                cursorBlink: value(Preference.terminalCursorBlink),
                cursorBlinkInterval: value(Preference.terminalCursorBlinkInterval),
                fallbackFonts: TerminalFallbackFonts.fonts(from: value(Preference.terminalFontFallbacks)),
                paddingX: value(Preference.terminalPaddingX),
                paddingY: value(Preference.terminalPaddingY),
                minimumContrast: value(Preference.terminalMinimumContrast),
                dimInactivePanes: value(Preference.terminalPanesDimInactive),
                focusFollowsMouse: value(Preference.terminalPanesFocusFollowsMouse),
                optionAsAlt: value(Preference.terminalInputOptionAsAlt),
                copyOnSelect: value(Preference.terminalInputCopyOnSelect),
                scrollbackLimit: TerminalScrollbackLimit(rawValue: value(Preference.terminalScrollbackLimit)) ?? TerminalSettings.defaultScrollbackLimit,
                confirmCloseRunningProcess: value(Preference.terminalConfirmCloseRunningProcess),
                colors: colors,
                blocks: blocks,
                input: input,
                behavior: behavior,
                look: look
            )
        }
        nonmutating set {
            store(newValue.themeOverride, for: Preference.terminalTheme)
            store(TerminalSettings.cleanFontFamily(newValue.fontFamilyOverride), for: Preference.terminalFontFamily)
            store(newValue.fontSizeOverride.map(TerminalSettings.clampFontSize), for: Preference.terminalFontSize)
            store(newValue.fontLigaturesOverride, for: Preference.terminalFontLigatures)
            store(newValue.fontThicken, for: Preference.terminalFontThicken)
            store(newValue.boldAsBright, for: Preference.terminalColorsBoldAsBright)
            store(newValue.style, for: Preference.terminalStyle)
            store(newValue.shellPath, for: Preference.terminalShellPath)
            storeShell(newValue.shell)
            store(newValue.opacity.map(TerminalSettings.clampOpacity), for: Preference.terminalOpacity)
            store(newValue.cursorStyle, for: Preference.terminalCursorStyle)
            store(newValue.cursorBlink, for: Preference.terminalCursorBlink)
            store(TerminalSettings.clampCursorBlinkInterval(newValue.cursorBlinkInterval), for: Preference.terminalCursorBlinkInterval)
            store(TerminalFallbackFonts.stored(newValue.fallbackFonts), for: Preference.terminalFontFallbacks)
            store(TerminalSettings.clampPadding(newValue.paddingX), for: Preference.terminalPaddingX)
            store(TerminalSettings.clampPadding(newValue.paddingY), for: Preference.terminalPaddingY)
            store(TerminalSettings.clampMinimumContrast(newValue.minimumContrast), for: Preference.terminalMinimumContrast)
            store(newValue.dimInactivePanes, for: Preference.terminalPanesDimInactive)
            store(newValue.focusFollowsMouse, for: Preference.terminalPanesFocusFollowsMouse)
            store(newValue.optionAsAlt, for: Preference.terminalInputOptionAsAlt)
            store(newValue.copyOnSelect, for: Preference.terminalInputCopyOnSelect)
            store(newValue.scrollbackLimit.rawValue, for: Preference.terminalScrollbackLimit)
            store(newValue.confirmCloseRunningProcess, for: Preference.terminalConfirmCloseRunningProcess)
            storeColors(newValue.colors)
            storeBlocks(newValue.blocks)
            storeInput(newValue.input)
            storeBehavior(newValue.behavior)
            storeLook(newValue.look)
        }
    }

    /// A colour stored as `#rrggbb`; nothing stored, or a value that is not a colour, follows the theme.
    private func color(_ key: OptionalPreferenceKey<String>) -> RGBA? { value(key).flatMap(RGBA.init(hexString:)) }

    private var colors: TerminalColorsSettings {
        TerminalColorsSettings(
            foreground: color(Preference.terminalColorsForeground), background: color(Preference.terminalColorsBackground),
            cursor: color(Preference.terminalColorsCursor), cursorText: color(Preference.terminalColorsCursorText), bold: color(Preference.terminalColorsBold),
            selection: color(Preference.terminalColorsSelection), selectionText: color(Preference.terminalColorsSelectionText), searchMatch: color(Preference.terminalColorsSearchMatch),
            searchCurrent: color(Preference.terminalColorsSearchCurrent), palette: TerminalColorsSettings.paletteRows.map { color($0.key) }
        )
    }

    private func storeColors(_ colors: TerminalColorsSettings) {
        store(colors.foreground?.hexString, for: Preference.terminalColorsForeground)
        store(colors.background?.hexString, for: Preference.terminalColorsBackground)
        store(colors.cursor?.hexString, for: Preference.terminalColorsCursor)
        store(colors.cursorText?.hexString, for: Preference.terminalColorsCursorText)
        store(colors.bold?.hexString, for: Preference.terminalColorsBold)
        store(colors.selection?.hexString, for: Preference.terminalColorsSelection)
        store(colors.selectionText?.hexString, for: Preference.terminalColorsSelectionText)
        store(colors.searchMatch?.hexString, for: Preference.terminalColorsSearchMatch)
        store(colors.searchCurrent?.hexString, for: Preference.terminalColorsSearchCurrent)
        for (row, picked) in zip(TerminalColorsSettings.paletteRows, colors.palette) { store(picked?.hexString, for: row.key) }
    }

    /// The text of the environment rows is stored as it was typed, and nothing is stored for an empty one.
    private var shell: TerminalShellSettings {
        TerminalShellSettings(
            startFolder: value(Preference.terminalShellStartFolder), environment: value(Preference.terminalShellEnvironment) ?? "",
            unsetEnvironment: value(Preference.terminalShellUnsetEnvironment) ?? "", integration: value(Preference.terminalShellIntegration)
        )
    }

    private func storeShell(_ shell: TerminalShellSettings) {
        store(shell.startFolder, for: Preference.terminalShellStartFolder)
        store(shell.environment.isEmpty ? nil : shell.environment, for: Preference.terminalShellEnvironment)
        store(shell.unsetEnvironment.isEmpty ? nil : shell.unsetEnvironment, for: Preference.terminalShellUnsetEnvironment)
        store(shell.integration, for: Preference.terminalShellIntegration)
    }

    private var blocks: TerminalBlocksSettings {
        TerminalBlocksSettings(
            spacing: value(Preference.terminalBlocksSpacing),
            showDividers: value(Preference.terminalBlocksShowDividers),
            dividerOpacity: value(Preference.terminalBlocksDividerOpacity),
            statusBarSucceeded: value(Preference.terminalBlocksStatusBarsSucceeded),
            statusBarFailed: value(Preference.terminalBlocksStatusBarsFailed),
            statusBarRunning: value(Preference.terminalBlocksStatusBarsRunning),
            statusBarWidth: value(Preference.terminalBlocksStatusBarWidth),
            succeededColor: color(Preference.terminalBlocksColorsSucceeded),
            failedColor: color(Preference.terminalBlocksColorsFailed),
            runningColor: color(Preference.terminalBlocksColorsRunning),
            hoverColor: color(Preference.terminalBlocksHoverColor),
            hoverBorder: value(Preference.terminalBlocksHoverBorder),
            hoverMargin: value(Preference.terminalBlocksHoverMargin),
            hoverCornerRadius: value(Preference.terminalBlocksHoverCornerRadius),
            tintFailures: value(Preference.terminalBlocksTintFailures),
            showDuration: value(Preference.terminalBlocksShowDuration),
            pinCommand: value(Preference.terminalBlocksPinCommand),
            showBar: value(Preference.terminalBlocksShowBar),
            copyCommand: value(Preference.terminalBlocksActionsCopyCommand),
            copyOutput: value(Preference.terminalBlocksActionsCopyOutput),
            selectOutput: value(Preference.terminalBlocksActionsSelectOutput),
            runAgain: value(Preference.terminalBlocksActionsRunAgain)
        )
    }

    private var input: TerminalInputSettings {
        TerminalInputSettings(
            chips: TerminalInputSettings.chips(from: value(Preference.terminalInputChips)),
            historySize: value(Preference.terminalInputHistorySize),
            autosuggestions: value(Preference.terminalInputAutosuggestions),
            completions: value(Preference.terminalInputCompletions),
            showStop: value(Preference.terminalInputShowStop)
        )
    }

    private var behavior: TerminalBehaviorSettings {
        TerminalBehaviorSettings(
            bell: value(Preference.terminalBehaviorBell),
            confirmUnsafePaste: value(Preference.terminalBehaviorConfirmUnsafePaste),
            clipboardWrite: value(Preference.terminalBehaviorClipboardWrite),
            secureKeyboardEntry: value(Preference.terminalBehaviorSecureKeyboardEntry),
            programsUseMouse: value(Preference.terminalInputProgramsUseMouse),
            wordSeparators: value(Preference.terminalInputWordSeparators)
        )
    }

    private var look: TerminalLookSettings {
        var look = TerminalLookSettings()
        for row in TerminalLookSettings.rows { look[keyPath: row.path] = value(row.key) }
        look.chipWeight = value(Preference.terminalInputChipWeight)
        look.findMaterial = value(Preference.terminalFindMaterial)
        return look
    }

    private func storeLook(_ look: TerminalLookSettings) {
        for row in TerminalLookSettings.rows { store(row.clamp(look[keyPath: row.path]), for: row.key) }
        store(look.chipWeight, for: Preference.terminalInputChipWeight)
        store(look.findMaterial, for: Preference.terminalFindMaterial)
    }

    private func storeBehavior(_ behavior: TerminalBehaviorSettings) {
        store(behavior.bell, for: Preference.terminalBehaviorBell)
        store(behavior.confirmUnsafePaste, for: Preference.terminalBehaviorConfirmUnsafePaste)
        store(behavior.clipboardWrite, for: Preference.terminalBehaviorClipboardWrite)
        store(behavior.secureKeyboardEntry, for: Preference.terminalBehaviorSecureKeyboardEntry)
        store(behavior.programsUseMouse, for: Preference.terminalInputProgramsUseMouse)
        store(behavior.wordSeparators, for: Preference.terminalInputWordSeparators)
    }

    private func storeInput(_ input: TerminalInputSettings) {
        store(TerminalInputSettings.stored(input.chips), for: Preference.terminalInputChips)
        store(TerminalInputSettings.clampHistorySize(input.historySize), for: Preference.terminalInputHistorySize)
        store(input.autosuggestions, for: Preference.terminalInputAutosuggestions)
        store(input.completions, for: Preference.terminalInputCompletions)
        store(input.showStop, for: Preference.terminalInputShowStop)
    }

    private func storeBlocks(_ blocks: TerminalBlocksSettings) {
        store(TerminalBlocksSettings.clampSpacing(blocks.spacing), for: Preference.terminalBlocksSpacing)
        store(blocks.showDividers, for: Preference.terminalBlocksShowDividers)
        store(TerminalBlocksSettings.clampDividerOpacity(blocks.dividerOpacity), for: Preference.terminalBlocksDividerOpacity)
        store(blocks.statusBarSucceeded, for: Preference.terminalBlocksStatusBarsSucceeded)
        store(blocks.statusBarFailed, for: Preference.terminalBlocksStatusBarsFailed)
        store(blocks.statusBarRunning, for: Preference.terminalBlocksStatusBarsRunning)
        store(TerminalBlocksSettings.clampStatusBarWidth(blocks.statusBarWidth), for: Preference.terminalBlocksStatusBarWidth)
        store(blocks.succeededColor?.hexString, for: Preference.terminalBlocksColorsSucceeded)
        store(blocks.failedColor?.hexString, for: Preference.terminalBlocksColorsFailed)
        store(blocks.runningColor?.hexString, for: Preference.terminalBlocksColorsRunning)
        store(blocks.hoverColor?.hexString, for: Preference.terminalBlocksHoverColor)
        store(blocks.hoverBorder, for: Preference.terminalBlocksHoverBorder)
        store(TerminalBlocksSettings.clampHoverMargin(blocks.hoverMargin), for: Preference.terminalBlocksHoverMargin)
        store(TerminalBlocksSettings.clampHoverCornerRadius(blocks.hoverCornerRadius), for: Preference.terminalBlocksHoverCornerRadius)
        store(blocks.tintFailures, for: Preference.terminalBlocksTintFailures)
        store(blocks.showDuration, for: Preference.terminalBlocksShowDuration)
        store(blocks.pinCommand, for: Preference.terminalBlocksPinCommand)
        store(blocks.showBar, for: Preference.terminalBlocksShowBar)
        store(blocks.copyCommand, for: Preference.terminalBlocksActionsCopyCommand)
        store(blocks.copyOutput, for: Preference.terminalBlocksActionsCopyOutput)
        store(blocks.selectOutput, for: Preference.terminalBlocksActionsSelectOutput)
        store(blocks.runAgain, for: Preference.terminalBlocksActionsRunAgain)
    }

    /// Clears only embedded terminal settings back to defaults.
    public func resetTerminal() { reset(.terminal) }
}
