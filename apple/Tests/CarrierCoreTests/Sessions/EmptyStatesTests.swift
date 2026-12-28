import Testing
@testable import CarrierCore

@Test func noTwoEmptyStatesShareAnIconOrATitle() {
    #expect(Set(EmptyState.allCases.map(\.icon)).count == 11)
    #expect(Set(EmptyState.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) }).count == 11)
}

@Test func noEpicsHasItsOwnIconTitleAndALineThatNamesTheLabelThatStartsOne() {
    #expect(EmptyState.noEpics.title(bundle: english.bundle, locale: english.locale) == "No epics yet")
    #expect(EmptyState.noEpics.line(bundle: english.bundle, locale: english.locale).contains("solve:ready"))
    #expect(EmptyState.allCases.filter { $0.icon == EmptyState.noEpics.icon }.count == 1)
}

@Test func noTerminalsHasItsOwnIconTitleAndLine() {
    #expect((EmptyState.noTerminals.icon, EmptyState.noTerminals.title(bundle: english.bundle, locale: english.locale), EmptyState.noTerminals.line(bundle: english.bundle, locale: english.locale)) == (
        .terminal,
        "No terminals yet",
        "Terminal sessions you start are listed here."
    ))
}
