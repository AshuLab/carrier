import Testing

@testable import CarrierCore

@Suite struct AvatarGroupLayoutTests {
    @Test func a_group_that_fits_shows_every_avatar() {
        #expect(AvatarGroupLayout(count: 0, max: 3) == AvatarGroupLayout(count: 0, max: 3))
        #expect(AvatarGroupLayout(count: 0, max: 3).shown == 0)
        #expect(AvatarGroupLayout(count: 2, max: 3).hidden == 0)
        #expect(AvatarGroupLayout(count: 3, max: 3).shown == 3)
    }

    /// One more than fits is drawn as the avatar it is: "+1" would take the same room and say less.
    @Test func one_more_than_fits_is_drawn_and_not_counted() {
        let layout = AvatarGroupLayout(count: 4, max: 3)
        #expect(layout.shown == 4)
        #expect(layout.hidden == 0)
    }

    @Test func two_or_more_over_are_counted() {
        let layout = AvatarGroupLayout(count: 7, max: 3)
        #expect(layout.shown == 3)
        #expect(layout.hidden == 4)
    }

    @Test func a_group_always_has_room_for_one() {
        #expect(AvatarGroupLayout(count: 5, max: 0).shown == 1)
        #expect(AvatarGroupLayout(count: 5, max: -2).hidden == 4)
        #expect(AvatarGroupLayout(count: -1, max: 3).shown == 0)
    }
}
