#if os(macOS) // macOS only: it draws an `NSImage`
import AppKit
import CarrierCore
import SwiftUI

/// A picture the host sent, at its own size or smaller to fit the width it is given, on a quiet tile, with its measures under it. VoiceOver reads the file's name
/// and the measures.
public struct ImagePreview: View {
    let image: FileImage
    let name: String
    @State private var picture: NSImage?

    public init(image: FileImage, name: String) { (self.image, self.name) = (image, name) }

    private static let margin = Tokens.Space.s20
    private static let tile = Tokens.Space.s10

    public var body: some View {
        let measures = Copy.explorerImageCaption(width: image.width, height: image.height, size: Int64(image.bytes).formatted(.byteCount(style: .file)))
        GeometryReader { area in
            ScrollView {
                VStack(spacing: Tokens.Space.s12) {
                    tile(room: max(area.size.width - (Self.margin + Self.tile) * 2, 1))
                        .accessibilityElement()
                        .accessibilityLabel(name)
                        .accessibilityValue(measures)
                        .accessibilityAddTraits(.isImage)
                    Text(measures).scaledFont(12).monospacedDigit().foregroundStyle(.secondary).textSelection(.enabled)
                }
                .padding(Self.margin)
                .frame(maxWidth: .infinity)
            }
        }
        // the picture is decoded when it arrives, not each time the view is drawn
        .task(id: image.data.count &* 31 &+ image.width &* 7 &+ image.height) { picture = NSImage(data: image.data) }
    }

    private func tile(room: CGFloat) -> some View {
        Group {
            if let picture {
                // never bigger than it is, and no wider than the room it has
                Image(nsImage: picture).resizable().interpolation(.high).scaledToFit().frame(maxWidth: min(CGFloat(image.width), room))
            } else {
                Color.clear.frame(width: 1, height: 1)
            }
        }
        .padding(Self.tile)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile).fill(Color.primary.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.tile).strokeBorder(Color.primary.opacity(0.1), lineWidth: 1))
    }
}
#endif
