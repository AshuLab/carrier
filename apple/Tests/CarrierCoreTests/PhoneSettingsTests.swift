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
}
