import CarrierCore
import SwiftUI

/// A short word that floats over the content for a moment to say that what the person asked for is done (Lines attached to the message), where nothing else on screen shows it.
/// The owner puts it up and takes it down, and tells VoiceOver, which does not read what appears.
public struct Toast: View {
    let text: String

    public init(_ text: String) { self.text = text }

    public var body: some View {
        Text(text).scaledFont(12, weight: .medium).lineLimit(2)
            .padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s6)
            .glassSurface(in: Capsule())
            .allowsHitTesting(false)
    }
}
