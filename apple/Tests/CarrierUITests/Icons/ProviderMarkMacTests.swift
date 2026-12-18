#if os(macOS)
import Testing

@testable import CarrierUI

/// The Mac's own centre of Codex's mark, which is off the middle (the file says `width="1em"`, which CoreSVG reads as a 1 point image); `ProviderMark` offsets it back. The iPhone draws the file itself and finds the middle (`IconImagesTests`).
@MainActor @Suite struct ProviderMarkMacTests {
    /// The numbers are what `ProviderMark.inkCenter("codex")` returned on macOS 26 on 2026-12-18.
    @Test func codex_mark_is_found_off_centre() {
        let centre = ProviderMark.inkCenter("codex")
        #expect(abs(centre.x - 0.4739583) < 0.001 && abs(centre.y - 0.40625) < 0.001)
    }
}
#endif
