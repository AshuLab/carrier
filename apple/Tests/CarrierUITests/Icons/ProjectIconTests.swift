import CarrierCore
import SwiftUI
import Testing

@testable import CarrierUI

@Suite struct ProjectIconTests {
    private func glassTint(_ fill: AvatarFill) -> Color?? {
        if case .glass(let tint) = fill { return .some(tint) }
        return nil
    }

    // the glass of a scratch tile (what the body hands the avatar) is the neutral grey when its row is active and untinted at rest, whatever colour the caller gives
    @Test func a_scratch_tiles_glass_is_the_grey_when_active_and_never_a_project_colour() {
        for project in ProjectIcon.palette {
            #expect(project != ProjectIcon.scratchColor)
            #expect(glassTint(ProjectIcon.fill(project, scratch: true, hasImage: false, active: true)) == .some(ProjectIcon.scratchColor))
            #expect(glassTint(ProjectIcon.fill(project, scratch: true, hasImage: false, active: false)) == .some(nil))
        }
    }

    @Test func a_project_tile_keeps_its_colour_when_active_unless_it_has_a_picture() {
        let color = ProjectIcon.palette[3]
        #expect(glassTint(ProjectIcon.fill(color, scratch: false, hasImage: false, active: true)) == .some(color))
        #expect(glassTint(ProjectIcon.fill(color, scratch: false, hasImage: false, active: false)) == .some(nil))
        #expect(glassTint(ProjectIcon.fill(color, scratch: false, hasImage: true, active: true)) == .some(nil))
    }

    // a scratch session has no project to take a picture, a mark or letters from: the tile keeps the pencil and drops the rest
    @Test func a_scratch_tile_keeps_the_scratch_mark_and_drops_the_letters_and_picture() {
        let icon = ProjectIcon(initials: "CA", color: ProjectIcon.palette[0], mark: .star, scratch: true)
        #expect(icon.mark == ProjectIcon.scratchMark)
        #expect(icon.initials.isEmpty)
        #expect(icon.image == nil)
        #expect(icon.scratch)
        #expect(ProjectIcon(initials: "CA", color: ProjectIcon.palette[0], mark: .star).mark == .star)
    }
}
