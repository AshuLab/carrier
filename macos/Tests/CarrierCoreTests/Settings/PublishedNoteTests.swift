import Testing
@testable import CarrierCore

@Test func anyOtherNoteIsNotAPublishedChange() {
    #expect(publishedNote("Output was cut: 4 KB of 90 KB shown.", bundle: english.bundle, locale: english.locale) == nil)
    #expect(publishedNote("created", bundle: english.bundle, locale: english.locale) == nil)
    #expect(publishedNote("deleted 5 (main)", bundle: english.bundle, locale: english.locale) == nil)
    #expect(publishedNote("created 5 main", bundle: english.bundle, locale: english.locale) == nil)
}
