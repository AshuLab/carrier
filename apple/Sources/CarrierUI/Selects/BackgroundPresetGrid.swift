#if os(macOS)
import CarrierCore
import CoreGraphics
import ImageIO
import SwiftUI
import os

/// The bundled backgrounds of the appearance in use (`tone`: the dark six or the light six), as thumbnails at the 16:10 of the pictures with their names under them, after a
/// "No background" box. The chosen one has the accent's ring, two points off its edge, and its name in medium weight; every thumbnail is a button, so the keyboard reaches it and
/// VoiceOver reads its name and which is selected. `chosen` is the id of the preset in use (nil for none, or for a picture of the person's own, or one of the other appearance),
/// and `none` says the window has no background. The thumbnails are decoded small, once, off the main thread, and are empty boxes until they are ready.
public struct BackgroundPresetGrid: View {
    let tone: BackgroundPreset.Tone
    let chosen: String?
    let none: Bool
    let action: (BackgroundPreset) -> Void
    let clear: () -> Void

    public init(tone: BackgroundPreset.Tone, chosen: String?, none: Bool, action: @escaping (BackgroundPreset) -> Void, clear: @escaping () -> Void) {
        self.tone = tone
        self.chosen = chosen
        self.none = none
        self.action = action
        self.clear = clear
    }

    @State private var thumbnails: [String: CGImage] = [:]
    @Environment(\.pieceTheme) private var theme

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: Tokens.Space.s10), count: 7)
    private static let aspect = 16.0 / 10.0
    private static let ringWidth = 2.0

    public var body: some View {
        LazyVGrid(columns: Self.columns, spacing: Tokens.Space.s12) {
            noneCell
            ForEach(BackgroundPreset.all.filter { $0.tone == tone }) { cell($0) }
        }
        .task { thumbnails = await PresetThumbnails.load() }
    }

    private var noneCell: some View {
        let name = Copy.appearanceBackgroundNone()
        return Button(action: clear) {
            VStack(spacing: Tokens.Space.s6) {
                RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(Color.secondary.opacity(0.15))
                    .aspectRatio(Self.aspect, contentMode: .fit)
                    .overlay { Glyph(.close, size: 14).foregroundStyle(.secondary) }
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.control).strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1))
                    .overlay { if none { ring } }
                Text(name).scaledFont(11, weight: none ? .medium : .regular).lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name).accessibilityAddTraits(none ? .isSelected : [])
    }

    /// Outside the thumbnail, a gap of two points between them, as the keyboard focus ring sits.
    private var ring: some View {
        RoundedRectangle(cornerRadius: Tokens.Radius.control).inset(by: -(Tokens.Space.s2 + Self.ringWidth))
            .strokeBorder(theme.accent, lineWidth: Self.ringWidth)
    }

    private func cell(_ preset: BackgroundPreset) -> some View {
        let selected = preset.id == chosen
        let name = preset.name()
        return Button { action(preset) } label: {
            VStack(spacing: Tokens.Space.s6) {
                RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(Color.secondary.opacity(0.15))
                    .aspectRatio(Self.aspect, contentMode: .fit)
                    .overlay {
                        if let image = thumbnails[preset.id] { Image(decorative: image, scale: 1).resizable().scaledToFill() }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.control))
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.control).strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1))
                    .overlay { if selected { ring } }
                Text(name).scaledFont(11, weight: selected ? .medium : .regular).lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The thumbnails of the twelve pictures, decoded together the first time one is asked for and kept: the pictures are 2560 by 1600, which a view body must not decode.
private enum PresetThumbnails {
    /// Twice the width a thumbnail has in a wide window, so it stays sharp on a Retina display.
    private static let longestSide = 480
    private static let kept = OSAllocatedUnfairLock<[String: CGImage]>(initialState: [:])

    static func load() async -> [String: CGImage] {
        let known = kept.withLock { $0 }
        if known.isEmpty == false { return known }
        let decoded = await Task.detached(priority: .userInitiated) {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: longestSide,
            ]
            var images: [String: CGImage] = [:]
            for preset in BackgroundPreset.all {
                guard let url = preset.url, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                    let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
                else {
                    NSLog("Carrier: the thumbnail of the background %@ could not be decoded", preset.id)
                    continue
                }
                images[preset.id] = image
            }
            return images
        }.value
        kept.withLock { $0 = decoded }
        return decoded
    }
}
#endif
