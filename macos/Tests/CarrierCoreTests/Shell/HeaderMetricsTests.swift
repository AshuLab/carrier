import CoreGraphics
import Testing
@testable import CarrierCore

// The sidebar's button never moves: it is right after the window's buttons (an item's spacing from the last one), or at their place in full screen, whichever the sidebar does.
@Test func theSidebarButtonSitsRightAfterTheWindowsButtonsAndAtTheirPlaceInFullScreen() {
    #expect(HeaderMetrics.sidebarToggleLeft(fullScreen: false) == HeaderMetrics.trafficLights.left + HeaderMetrics.trafficLightsWidth + HeaderMetrics.itemGap)
    #expect(HeaderMetrics.sidebarToggleLeft(fullScreen: true) == HeaderMetrics.trafficLights.left)
    #expect(HeaderMetrics.afterSidebarToggle(fullScreen: false) == HeaderMetrics.sidebarToggleLeft(fullScreen: false) + HeaderMetrics.sidebarToggleWidth + HeaderMetrics.itemGap)
}

// With the sidebar shown the header starts after it and its first item is an `edge` in; hidden, the header starts at the window's edge (`top`) and the first item is
// the same distance from the window's left as what follows the button in the sidebar's top row, so it clears both the window's buttons and the sidebar's.
@Test(arguments: [false, true])
func theHeadersFirstItemClearsTheButtonsOnlyWithTheSidebarHidden(fullScreen: Bool) {
    #expect(HeaderMetrics.leadingInset(sidebarShown: true, fullScreen: fullScreen) == HeaderMetrics.edge)
    #expect(HeaderMetrics.top + HeaderMetrics.leadingInset(sidebarShown: false, fullScreen: fullScreen) == HeaderMetrics.afterSidebarToggle(fullScreen: fullScreen))
    #expect(HeaderMetrics.leadingInset(sidebarShown: false, fullScreen: fullScreen) > HeaderMetrics.leadingInset(sidebarShown: true, fullScreen: fullScreen))
}

// The buttons are centred in the header row, which starts at the gap the column keeps from the window's top, and in line with the header's first item.
@Test func theWindowsButtonsAreCentredInTheHeaderRow() {
    let place = HeaderMetrics.trafficLights
    #expect(place.centerY == HeaderMetrics.top + HeaderMetrics.height / 2)
    #expect(place.left == HeaderMetrics.top + HeaderMetrics.edge)
    #expect(place.left == 16)
    #expect(HeaderMetrics.top == CGFloat(LayoutMetrics(cards: true, border: false).gap))
}

@Test(arguments: [("Maximize" as String?, TitlebarAction.zoom), ("Minimize", .minimize), ("None", .nothing), ("Fill", .zoom), (nil, .zoom)])
func aDoubleClickOnTheHeaderDoesWhatTheMacsSettingSays(setting: String?, action: TitlebarAction) {
    #expect(TitlebarAction(setting: setting) == action)
}
