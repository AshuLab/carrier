import CarrierCore
import SwiftUI
import Testing

@testable import CarrierUI

@Suite struct ProjectIconTests {
    // the tile of a scratch session is neutral grey when its row is active and clear at rest, whatever colour the caller hands it
    @Test func a_scratch_tile_is_grey_when_active_and_never_a_project_colour() {
        for project in ProjectIcon.palette {
            #expect(project != ProjectIcon.scratchColor)
            #expect(ProjectIcon.tint(project, scratch: true, hasImage: false, active: true) == ProjectIcon.scratchColor)
            #expect(ProjectIcon.tint(project, scratch: true, hasImage: false, active: false) == nil)
        }
    }

    @Test func a_project_tile_keeps_its_colour_when_active_unless_it_has_a_picture() {
        let color = ProjectIcon.palette[3]
        #expect(ProjectIcon.tint(color, scratch: false, hasImage: false, active: true) == color)
        #expect(ProjectIcon.tint(color, scratch: false, hasImage: false, active: false) == nil)
        #expect(ProjectIcon.tint(color, scratch: false, hasImage: true, active: true) == nil)
    }

    // a scratch session has no project to take a picture, a mark or letters from: the pencil is all it shows
    @Test func a_scratch_tile_shows_the_scratch_mark_and_no_picture() {
        let icon = ProjectIcon(initials: "CA", color: ProjectIcon.palette[0], mark: .star, scratch: true)
        #expect(icon.mark == ProjectIcon.scratchMark)
        #expect(icon.image == nil)
        #expect(icon.scratch)
        #expect(ProjectIcon(initials: "CA", color: ProjectIcon.palette[0], mark: .star).mark == .star)
    }
}
