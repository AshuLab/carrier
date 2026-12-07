@testable import CarrierCore
import CarrierUI
import SwiftUI
import Testing
@testable import Carrier

// A host's header in the sidebar (docs/adr/server/0078) is two points taller than its own hover actions, with or without the pointer and whatever it says, so hovering moves nothing under it.

@MainActor private func height(
    _ host: HostLabel, folded: Bool = false, attention: Bool = false, color: ProjectColor? = nil, box: HostBox? = nil, hovered: Bool = false, width: CGFloat = 340
) throws -> CGFloat {
    let line = HostHeaderLine(host: host, folded: folded, attention: attention, color: color, box: box, hovered: hovered, menu: [], toggle: {})
    let renderer = ImageRenderer(content: line.frame(width: width))
    renderer.scale = 2
    return try #require(renderer.cgImage).height.cgFloat / 2
}

private extension Int { var cgFloat: CGFloat { CGFloat(self) } }

private let answering = HostLabel(id: "studio", name: "Mac Studio", icon: .desktop, status: .connected)
private let quiet = HostLabel(id: "box", name: "build-box-with-a-very-long-name-indeed", icon: .server, status: .notAnswering, answeredAt: Date(timeIntervalSinceNow: -7200))

@MainActor @Test func theHeaderIsTheSameHeightHoveredOrNotAndTwoPointsOverItsActions() throws {
    for hovered in [false, true] {
        #expect(try height(answering, hovered: hovered) == HostHeaderLine.height, "hovered \(hovered)")
    }
}

@MainActor @Test func theHeaderKeepsThatHeightWhateverItSaysAndWhateverItsWidth() throws {
    for width in [CGFloat(280), 340, 800] {
        for host in [answering, quiet, HostLabel(id: "x", name: "New", status: .reading)] {
            for (folded, attention, color) in [(false, false, ProjectColor?.none), (true, true, .purple), (true, false, .teal)] {
                for hovered in [false, true] {
                    #expect(try height(host, folded: folded, attention: attention, color: color, hovered: hovered, width: width) == HostHeaderLine.height)
                    // in its box it is as tall: the box adds nothing to the line
                    let box = color.map { HostBox(color: $0, first: true, last: folded) }
                    #expect(try height(host, folded: folded, attention: attention, color: color, box: box, hovered: hovered, width: width) == HostHeaderLine.height)
                }
            }
        }
    }
}
