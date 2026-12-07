import AppKit
@testable import CarrierCore
import CarrierUI
import SwiftUI
import Testing
@testable import Carrier

// The card a host that could not be read gets in the sheet that chooses where to work. Its words are `HostReadProblem`'s (HostReadProblemTests asserts them in both languages); what is
// drawn here is the tile with its orange symbol, the size of the card at any width and in both schemes. (SwiftUI builds no accessibility tree in a test process, so the labels are not read back.)

@MainActor private func render(_ problem: HostReadProblem, host: String = "Mac Studio", width: CGFloat, scheme: ColorScheme) throws -> NSBitmapImageRep {
    let card = HostProblemCard(problem: problem, host: host, act: {}).frame(width: width).environment(\.colorScheme, scheme)
    let renderer = ImageRenderer(content: card)
    renderer.scale = 2
    return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
}

/// Whether any pixel of the tile (the first 56 points, which hold the 40 pt tile and the card's padding) is orange: red high, blue low.
private func tileIsOrange(_ bitmap: NSBitmapImageRep) -> Bool {
    for x in stride(from: 0, to: 112, by: 2) {
        for y in stride(from: 0, to: bitmap.pixelsHigh, by: 2) {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.alphaComponent > 0.5 else { continue }
            if color.redComponent > 0.75 && color.greenComponent > 0.35 && color.greenComponent < 0.75 && color.blueComponent < 0.35 { return true }
        }
    }
    return false
}

@MainActor @Test func eachKindDrawsItsOrangeSymbolInLightAndDarkAtAnyWidth() throws {
    let kinds = [HostReadProblem(kind: .needsNewerHost, text: "long"), HostReadProblem(kind: .notAnswering, text: "long"), HostReadProblem(kind: .refused, text: "The projects file is locked")]
    for problem in kinds {
        for scheme in [ColorScheme.light, .dark] {
            for width in [CGFloat(320), 520, 780] {
                let bitmap = try render(problem, width: width, scheme: scheme)
                #expect(bitmap.pixelsWide == Int(width) * 2, "\(problem.kind) \(scheme) \(width)")
                #expect(tileIsOrange(bitmap), "\(problem.kind) \(scheme) \(width)")
            }
        }
    }
}

@MainActor @Test func theCardWrapsItsSentenceAndGrowsWhenItIsNarrowAndNeverCutsIt() throws {
    let problem = HostReadProblem(kind: .needsNewerHost, text: "long")
    let wide = try render(problem, width: 780, scheme: .dark).pixelsHigh
    let narrow = try render(problem, host: "a host with a rather long name that goes on and on", width: 320, scheme: .dark).pixelsHigh
    #expect(wide >= 2 * (12 + 40 + 12) && narrow > wide)
}
