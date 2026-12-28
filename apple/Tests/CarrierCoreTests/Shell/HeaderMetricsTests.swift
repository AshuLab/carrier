import CoreGraphics
import Testing
@testable import CarrierCore

// With the sidebar shown the header starts after it and its first item is an `edge` in; hidden, the header starts at the window's edge (the card's margin, none with no cards) and the first item is
// the same distance from the window's left as what follows the button in the sidebar's top row, so it clears both the window's buttons and the sidebar's.
@Test(arguments: [false, true], [false, true])
func theHeadersFirstItemClearsTheButtonsOnlyWithTheSidebarHidden(fullScreen: Bool, cards: Bool) {
    #expect(HeaderMetrics.leadingInset(sidebarShown: true, fullScreen: fullScreen, cards: cards) == HeaderMetrics.edge)
    #expect(HeaderMetrics.top(cards: cards) + HeaderMetrics.leadingInset(sidebarShown: false, fullScreen: fullScreen, cards: cards) == HeaderMetrics.afterSidebarToggle(fullScreen: fullScreen))
    #expect(HeaderMetrics.leadingInset(sidebarShown: false, fullScreen: fullScreen, cards: cards) > HeaderMetrics.leadingInset(sidebarShown: true, fullScreen: fullScreen, cards: cards))
}

// With no cards there is no margin over them, so the header and the window's buttons go up to the window's top.
@Test func theHeaderIsAtTheWindowsTopWithNoCards() {
    #expect(HeaderMetrics.top(cards: false) == 0 && HeaderMetrics.trafficLightsCenterY(cards: false) == HeaderMetrics.height / 2)
    #expect(HeaderMetrics.trafficLightsCenterY(cards: true) - HeaderMetrics.trafficLightsCenterY(cards: false) == CGFloat(LayoutMetrics.gap))
}

@Test(arguments: [("Maximize" as String?, TitlebarAction.zoom), ("Minimize", .minimize), ("None", .nothing), ("Fill", .zoom), (nil, .zoom)])
func aDoubleClickOnTheHeaderDoesWhatTheMacsSettingSays(setting: String?, action: TitlebarAction) {
    #expect(TitlebarAction(setting: setting) == action)
}
