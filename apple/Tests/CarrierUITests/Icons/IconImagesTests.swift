#if os(iOS)
import CarrierCore
import SwiftUI
import Testing
import UIKit

@testable import CarrierUI

/// The icons draw on the iPhone: `UIImage` does not read SVG, so these look at the pixels `SVGImage` makes of the bundled files.
@MainActor @Suite struct IconImagesTests {
    /// The alpha of every pixel of `image`, row by row, and its width.
    private func alphas(_ image: UIImage) throws -> (values: [UInt8], width: Int) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let picture = try #require(UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }.cgImage)
        let context = try #require(CGContext(
            data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: picture.width, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue))
        context.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        let data = try #require(context.data)
        return (Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: picture.width * picture.height)), picture.width)
    }

    private func ink(_ image: UIImage) throws -> Int { try alphas(image).values.filter { $0 > 25 }.count }

    @Test func every_bundled_icon_draws_at_every_weight() throws {
        for set in [IconSet.tabler, .lucide] {
            for icon in AppIcon.allCases {
                for weight in [IconWeight.range.lowerBound, IconWeight.defaultWeight, IconWeight.range.upperBound] {
                    let image = try #require(IconImages.image(icon, set: set, weight: weight), Comment(rawValue: "\(set) \(icon)"))
                    #expect(try ink(image) > 0, Comment(rawValue: "\(set) \(icon) at \(weight)"))
                    #expect(image.renderingMode == .alwaysTemplate)
                }
            }
        }
    }

    @Test func the_carrier_mark_draws_as_a_template() throws {
        let image = try #require(BrandMark.image)
        #expect(image.renderingMode == .alwaysTemplate)
        #expect(try ink(image) > 0)
    }

    @Test func a_symbol_is_left_to_the_system() {
        #expect(IconImages.image(.check, set: .sfSymbols, weight: 1.5) == nil)
    }

    @Test func a_stroke_is_where_the_path_goes_and_thicker_at_a_higher_weight() throws {
        // Lucide's check: `M20 6 9 17l-5-5`, so (9, 17) is on it and the corner (1, 1) is not; the box is 24 points at 8 pixels each
        let thin = try alphas(try #require(IconImages.image(.check, set: .lucide, weight: 1)))
        let thick = try alphas(try #require(IconImages.image(.check, set: .lucide, weight: 2.5)))
        #expect(thin.values[(17 * 8) * thin.width + 9 * 8] > 200)
        #expect(thin.values[8 * thin.width + 8] == 0)
        #expect(thick.values.filter { $0 > 25 }.count > thin.values.filter { $0 > 25 }.count)
    }

    @Test func an_arc_makes_the_same_circle_as_a_circle_does() throws {
        let box = #"<svg viewBox="0 0 24 24" fill="none" stroke="black" stroke-width="2">"#
        let arcs = try #require(SVGImage.image(box + #"<path d="M12 2a10 10 0 1 0 0 20a10 10 0 1 0 0-20z"/></svg>"#))
        let circle = try #require(SVGImage.image(box + #"<circle cx="12" cy="12" r="10"/></svg>"#))
        let (a, b) = (try ink(arcs), try ink(circle))
        #expect(a > 0 && abs(a - b) * 100 < b)
        // flags that touch the number after them, as the provider marks write them
        let packed = try #require(SVGImage.image(box + #"<path d="M12 2a10 10 0 110 20a10 10 0 010-20z"/></svg>"#))
        #expect(abs(try ink(packed) - b) * 100 < b)
    }

    /// A number that does not fit a double, a NaN or half a path draw what they can and never crash (`1e999` is infinity, and an arc built on it is NaN).
    /// A byte after a `z` that no command starts with (`+`, `#`, an exponent letter, a non-ASCII one) used to loop for ever, so the paths run on a thread the test gives up on after ten seconds.
    @Test func malformed_paths_render_without_crashing_or_hanging() {
        let box = #"<svg viewBox="0 0 24 24" fill="none" stroke="black" stroke-width="2">"#
        let paths = [
            "M0 0a1e999 1e999 0 0 1 5 5", "M0 0a1e200 1e200 0 0 1 5 5", "M0 0L1e999 1e999", "M0 0L NaN 5", "M0 0a5 5 0 0 1 NaN 5", "", "M", "a", "z", "M0 0 a",
            "M0 0z+1", "M0 0Ze", "M0 0zE5", "M0 0z#", "M0 0z\u{E9}", "M0 0z\u{65E5}\u{672C}", "M0 0z\u{1F600}", "M0 0L5 5z 7", "M0 0L5 5z-", "M0 0L5 5z.",
        ]
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            for d in paths { _ = SVGImage.image(box + #"<path d=""# + d + #""/></svg>"#) }
            done.signal()
        }
        #expect(done.wait(timeout: .now() + 10) == .success, "a path did not finish")
    }

    @Test func the_provider_marks_draw_and_every_one_has_an_ink_centre() throws {
        for name in ["claude", "codex", "antigravity", "lmstudio", "ollama"] {
            let image = try #require(ProviderMark.image(name), Comment(rawValue: name))
            #expect(try ink(image) > 0, Comment(rawValue: name))
            // the centre is found (nil would fall back to the middle of the box, and every mark would look as centred as it is not)
            let centre = try #require(ProviderMark.inkCenter(of: image), Comment(rawValue: name))
            #expect((0.3...0.7).contains(centre.x) && (0.3...0.7).contains(centre.y), Comment(rawValue: name))
        }
        #expect(ProviderMark.image("nothing-of-the-kind") == nil)
    }

    @Test func a_drawing_in_the_top_left_quarter_is_found_there() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 2, y: 2, width: 16, height: 16))
        }
        let centre = try #require(ProviderMark.inkCenter(of: image))
        #expect(centre.x < 0.5 && centre.y < 0.5)
        #expect(abs(centre.x - 0.25) < 0.03 && abs(centre.y - 0.25) < 0.03)
        // and nothing drawn has no centre
        #expect(ProviderMark.inkCenter(of: UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { _ in }) == nil)
    }

    /// The Mac finds Codex's mark high and to the left, (0.474, 0.406), because CoreSVG reads its `width="1em"` as a 1 point image and draws it off its box (`ProviderMarkMacTests`): the offset of `ProviderMark` is the Mac's remedy.
    /// `SVGImage` draws the file in its own 24 point box, centred, so the iPhone finds the middle and the mark is not moved a second time.
    @Test func the_codex_mark_is_drawn_centred_and_the_mac_s_offset_does_not_apply() {
        let centre = ProviderMark.inkCenter("codex")
        #expect(abs(centre.x - 0.5) < 0.03 && abs(centre.y - 0.5) < 0.03, Comment(rawValue: "\(centre)"))
    }

    // a project's icon is the avatar on glass, which `ImageRenderer` leaves blank: its mark is the `Glyph` and its tile the `Avatar` drawn here
    @Test func the_pieces_that_hold_an_icon_render() throws {
        let views: [(String, AnyView)] = [
            ("Glyph", AnyView(Glyph(.check, size: 24))),
            ("ProviderMark", AnyView(ProviderMark(name: "claude", size: 24))),
            ("Avatar", AnyView(Avatar(initials: "AB", color: .blue, mark: .check, size: .lg))),
        ]
        for (name, view) in views {
            let renderer = ImageRenderer(content: view.foregroundStyle(.black).frame(width: 40, height: 40))
            renderer.scale = 2
            let image = try #require(renderer.uiImage, Comment(rawValue: name))
            #expect(try ink(image) > 0, Comment(rawValue: name))
        }
    }
}
#endif
