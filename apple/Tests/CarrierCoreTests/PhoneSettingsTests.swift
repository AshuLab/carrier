import Testing

@testable import CarrierCore

@Suite struct PhoneSettingsTests {
    /// A row renamed on the Mac would silently drop out of the phone's search.
    @Test func everyRowThePhoneNamesIsInTheIndex() {
        let found = phoneSettingsIndex()
        for (page, rows) in phoneSettingsRows {
            #expect(Set(found.filter { $0.page == page && $0.isPage == false }.map(\.rowID)) == rows)
        }
    }

    @Test func theSearchLeavesOutWhatOnlyTheMacHas() {
        let results = settingsResults("size", in: phoneSettingsIndex())
        #expect(results.contains { $0.rowID == "size" })
        #expect(results.allSatisfy { $0.rowID != "text-size" && $0.rowID != "message-text-size" })
    }

    @Test func reasoningIsLeftOutOfARunWhenNotWanted() {
        let group = ToolGroup(calls: [], thoughts: [Thought(id: "t", text: "why", at: 1, before: 0)])
        #expect(group.showing(reasoning: false).stepCount == 0)
        #expect(group.showing(reasoning: true).stepCount == 1)
    }

    @Test func aThemePaintsThePageAndTheRowsOnIt() throws {
        #expect(phoneThemeSurfaces(.carrier, scheme: .dark).card == nil, "Carrier keeps the system's colors")
        #expect(phoneThemeSurfaces(.carrier, scheme: .dark).window.alpha == 0)
        for theme in Theme.allCases where theme != .carrier {
            for scheme in ThemeScheme.allCases {
                let surfaces = phoneThemeSurfaces(theme, scheme: scheme)
                let card = try #require(surfaces.card, "\(theme)")
                #expect(surfaces.window != card, "a row stands out from its page: \(theme) \(scheme)")
                #expect(surfaces.window.alpha == 1)
            }
        }
        // a white window would hide its rows: the page is the sidebar's color
        #expect(phoneThemeSurfaces(.obsidian, scheme: .light).window == themeSurfaces(.obsidian, scheme: .light, translucent: false).sidebar)
    }

    @Test func aboutHasTheLinksOfTheMacAndWhereToReportAProblem() {
        let links = phoneAboutLinks().flatMap { $0 }
        #expect(links.count == 5)
        #expect(links.allSatisfy { $0.url.scheme == "https" })
        #expect(links.contains { $0.url.path.hasSuffix("/issues/new") })
    }
}
