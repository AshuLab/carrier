import Testing
@testable import CarrierCore

@Test func noTwoEmptyStatesShareAnIconOrATitle() {
    #expect(Set(EmptyState.allCases.map(\.icon)).count == 15)
    #expect(Set(EmptyState.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) }).count == 15)
}

@Test func slicesUnavailableHasItsOwnIconTitleAndLine() {
    let cases: [SlicesUnavailable] = [.notShared, .notReadYet]
    #expect(Set(cases.map { $0.title(bundle: english.bundle, locale: english.locale) }).count == 2 && Set(cases.map(\.icon)).count == 2)
    #expect(cases.allSatisfy {
        let line = $0.line(bundle: english.bundle, locale: english.locale)
        return line.isEmpty == false && line.contains("\n") == false
    })
}

@Test func noEpicsHasItsOwnIconTitleAndALineThatNamesTheLabelThatStartsOne() {
    #expect(EmptyState.noEpics.title(bundle: english.bundle, locale: english.locale) == "No epics yet")
    #expect(EmptyState.noEpics.line(bundle: english.bundle, locale: english.locale).contains("solve:epic:ready"))
    #expect(EmptyState.allCases.filter { $0.icon == EmptyState.noEpics.icon }.count == 1)
}

@Test func noTerminalsHasItsOwnIconTitleAndLine() {
    #expect((EmptyState.noTerminals.icon, EmptyState.noTerminals.title(bundle: english.bundle, locale: english.locale), EmptyState.noTerminals.line(bundle: english.bundle, locale: english.locale)) == (
        .terminal,
        "No terminals yet",
        "Terminal sessions you start are listed here."
    ))
}
