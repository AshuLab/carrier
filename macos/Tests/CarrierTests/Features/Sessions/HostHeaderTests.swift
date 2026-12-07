@testable import CarrierCore
import CarrierUI
import SwiftUI
import Testing
@testable import Carrier

// A host's header in the sidebar (docs/adr/server/0078) is two points taller than its own hover actions, with or without the pointer and whatever it says, so hovering moves nothing under it.

@MainActor private func height(
    _ host: HostLabel, folded: Bool = false, attention: Bool = false, color: HostColor? = nil, box: HostBox? = nil, hovered: Bool = false, width: CGFloat = 340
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
            for (folded, attention, color) in [(false, false, HostColor?.none), (true, true, .purple), (true, false, .teal), (false, true, .indigo), (true, false, .gray), (false, false, .lime), (true, true, .fuchsia)] {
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

@MainActor @Test func theHostPickerOffersThe24IconsOfTheSetAndTheRemoteHostsListOffersTheSame() {
    // three full rows of eight: the Auto cell (the Carrier mark) and 23 marks, none twice
    #expect(HostIconPicker.marks.count == 23 && Set(HostIconPicker.marks).count == 23)
    #expect(1 + HostIconPicker.marks.count == 24 && 24 % 8 == 0)
    // Settings > Remote Hosts lists `HostIcon.allCases`; the popover is the Auto cell and the marks of the same list, in the same order
    #expect(HostIcon.allCases.compactMap(\.appIcon) == HostIconPicker.marks)
    #expect(HostIcon.allCases.first == .carrier && HostIcon.allCases.count == 24)
}

@MainActor @Test func theHostPickersColorGridIsTheNoColorCellAndFifteenColorsInTwoFullRowsOfEight() throws {
    func popover<Hue: IconPickerColor>(_ hue: Hue.Type, colorAuto: String?) -> ProjectIconPopover<Hue> {
        ProjectIconPopover<Hue>(
            selectedColor: nil, selectedMark: nil, hasImage: false, setColor: { _ in }, setMark: { _ in }, chooseImage: {}, reset: {},
            marks: [], allowsImage: false, colorAuto: colorAuto)
    }
    let host = popover(HostColor.self, colorAuto: "Auto (no color)")
    #expect(host.colorCells == 16 && host.colorCells % 8 == 0 && HostColor.allCases.count == 15)
    // drawn: as tall as another picker's two rows (9 cells), one row taller than its one row (8 cells), and not three
    func drawn<Hue: IconPickerColor>(_ view: ProjectIconPopover<Hue>) throws -> CGFloat {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        return CGFloat(try #require(renderer.cgImage).height)
    }
    let twoRows = try drawn(popover(ProjectColor.self, colorAuto: "none")), oneRow = try drawn(popover(ProjectColor.self, colorAuto: nil))
    #expect(popover(ProjectColor.self, colorAuto: "none").colorCells == 9 && popover(ProjectColor.self, colorAuto: nil).colorCells == 8)
    #expect(twoRows - oneRow == 38, "a row is a 30 pt cell and an 8 pt gap")
    #expect(try drawn(host) == twoRows, "16 cells are two rows")
}
