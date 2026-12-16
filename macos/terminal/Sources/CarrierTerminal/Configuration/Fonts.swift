import AppKit
import CoreText

extension TerminalConfiguration.Appearance {
    /// The font the grid, the native editor and any host control should all use: one lookup for every piece.
    /// `fontName` is tried as a family, then as a face; a font that cannot size a cell (no "M") falls back
    /// to the system monospaced font. With `ligatures` off, `calt`, `liga` and `dlig` are turned off; the installed
    /// `fallbackFonts` go first in its cascade list.
    /// `traits` picks the family's bold or italic face (bold italic falls back to bold, any other to regular); the
    /// ligature setting is applied to that face too, since making a face drops the features of the one it came from.
    public func resolvedFont(size: CGFloat? = nil, traits: CTFontSymbolicTraits = []) -> NSFont {
        resolvedFont(size: size, traits: traits, weight: .regular)
    }

    /// The same lookup in a weight (`ContextChipsView`'s text): the system monospaced font has a face for each, a named family gives its nearest.
    func resolvedFont(size: CGFloat? = nil, traits: CTFontSymbolicTraits = [], weight: ChipWeight) -> NSFont {
        let size = size ?? fontSize
        let named = fontName.flatMap { name in
            NSFontManager.shared.font(withFamily: name, traits: [], weight: weight.managerWeight, size: size)
                ?? (weight == .regular ? NSFont(name: name, size: size) : nil)
        }
        let regular = named.flatMap { Self.cellAdvance($0) > 0 ? $0 : nil } ?? NSFont.monospacedSystemFont(ofSize: size, weight: weight.fontWeight)
        var base = regular as CTFont
        if traits.isEmpty == false {
            base = CTFontCreateCopyWithSymbolicTraits(base, size, nil, traits, traits)
                ?? (traits.contains(.traitBold) ? CTFontCreateCopyWithSymbolicTraits(base, size, nil, .traitBold, .traitBold) : nil)
                ?? base
        }
        var attributes: [CFString: Any] = [:]
        let cascade = fallbackFonts.compactMap { name -> CTFontDescriptor? in
            guard Self.isInstalled(name) else { return nil }
            return CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: name] as CFDictionary)
        }
        if cascade.isEmpty == false { attributes[kCTFontCascadeListAttribute] = cascade }
        if ligatures == false {
            attributes[kCTFontFeatureSettingsAttribute] = ["calt", "liga", "dlig"].map {
                [kCTFontOpenTypeFeatureTag: $0 as CFString, kCTFontOpenTypeFeatureValue: 0] as [CFString: Any]
            }
        }
        guard attributes.isEmpty == false else { return base as NSFont }
        let descriptor = CTFontDescriptorCreateWithAttributes(attributes as CFDictionary)
        return CTFontCreateCopyWithAttributes(base, size, nil, descriptor) as NSFont
    }

    /// Whether a fallback font of this name is on this Mac; one that is not takes no part in the cascade.
    public static func isInstalled(_ name: String) -> Bool {
        NSFont(name: name, size: 12) != nil || NSFontManager.shared.availableMembers(ofFontFamily: name) != nil
    }

    /// Installed families with a fixed-pitch face, for a font picker.
    public static var monospacedFamilies: [String] {
        let names = NSFontManager.shared.availableFontNames(with: .fixedPitchFontMask) ?? []
        return Array(Set(names.compactMap { NSFont(name: $0, size: 12)?.familyName })).sorted()
    }

    /// The advance of "M": the width of one cell.
    static func cellAdvance(_ font: NSFont) -> CGFloat {
        var glyph = CGGlyph(0)
        var character = UniChar(("M" as Unicode.Scalar).value)
        guard CTFontGetGlyphsForCharacters(font as CTFont, &character, &glyph, 1) else { return 0 }
        var advance = CGSize.zero
        CTFontGetAdvancesForGlyphs(font as CTFont, .horizontal, &glyph, &advance, 1)
        return advance.width
    }
}

extension ChipWeight {
    var fontWeight: NSFont.Weight {
        switch self {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        }
    }

    /// The font manager's own 0 to 15 scale (5 is regular, 9 bold).
    var managerWeight: Int {
        switch self {
        case .regular: 5
        case .medium: 6
        case .semibold: 8
        case .bold: 9
        }
    }
}
