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
        let size = size ?? fontSize
        let named = fontName.flatMap { name in
            NSFontManager.shared.font(withFamily: name, traits: [], weight: 5, size: size) ?? NSFont(name: name, size: size)
        }
        let regular = named.flatMap { Self.cellAdvance($0) > 0 ? $0 : nil } ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        var base = regular as CTFont
        if traits.isEmpty == false {
            base = CTFontCreateCopyWithSymbolicTraits(base, size, nil, traits, traits)
                ?? (traits.contains(.traitBold) ? CTFontCreateCopyWithSymbolicTraits(base, size, nil, .traitBold, .traitBold) : nil)
                ?? base
        }
        var attributes: [CFString: Any] = [:]
        let cascade = fallbackFonts.compactMap { name -> CTFontDescriptor? in
            guard NSFont(name: name, size: size) != nil || NSFontManager.shared.availableMembers(ofFontFamily: name) != nil else { return nil }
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
