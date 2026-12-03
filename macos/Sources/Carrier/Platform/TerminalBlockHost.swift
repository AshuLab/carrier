import CarrierCore
import CarrierTerminal
import CoreGraphics
import Foundation

/// What the app gives the terminal package's block controls (the bar over a block, its menu and Stop): its words and its clipboard. The package
/// draws them and owns the rules (`macos/terminal/docs/api.md`), and this is all the app keeps of them.
enum TerminalBlockHost {
    /// The words, from the app's copy: they follow the app's language.
    static func strings(bundle: Bundle? = nil, locale: Locale = .current) -> BlockActionStrings {
        BlockActionStrings(
            copyCommand: Copy.terminalBlockCopyCommand(bundle: bundle, locale: locale), copyOutput: Copy.terminalBlockCopyOutput(bundle: bundle, locale: locale),
            selectOutput: Copy.terminalBlockSelectOutput(bundle: bundle, locale: locale), runAgain: Copy.terminalBlockRunAgain(bundle: bundle, locale: locale),
            more: Copy.terminalBlockMore(bundle: bundle, locale: locale), foldPinnedCommand: Copy.terminalBlockFold(bundle: bundle, locale: locale),
            stop: Copy.terminalStop(bundle: bundle, locale: locale), stopHelp: Copy.terminalStopHelp(bundle: bundle, locale: locale)
        )
    }

    /// Stop's text size: 12 points scaled by the person's text size, as the app's other small text is (`scaledFont(12)`).
    static func stopFontSize(scale: TypeScale) -> CGFloat { scale.size(12) }

    /// The corner the pane's own controls (split, zoom, close) take, from their measured size (nil until they are measured), the inset under the toolbar
    /// and the margin they keep from the pane's edge: the controls sit `margin` from the top (plus the inset) and the right, so a block's bar keeps clear
    /// of them and of both margins.
    static func reservedCorner(controlsSize: CGSize, topInset: CGFloat, margin: CGFloat) -> BlockReservedCorner? {
        guard controlsSize.width > 0 else { return nil }
        let top = margin + topInset
        return BlockReservedCorner(width: controlsSize.width + 2 * margin, yRange: top...(top + controlsSize.height))
    }
}

/// The copy of a block goes through the app's clipboard.
extension SystemClipboard: BlockPasteboard {}
