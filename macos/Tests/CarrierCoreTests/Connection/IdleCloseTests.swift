import Foundation
import Testing
@testable import CarrierCore

@Test func theChoicesAreTheThreeTheHostAcceptsInOrderWithTheirWords() {
    #expect(IdleClose.allCases.map(\.rawValue) == [10, 30, 60])
    #expect(IdleClose.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) } == ["10 minutes", "30 minutes", "1 hour"])
    #expect(IdleClose.allCases.map { $0.title(bundle: spanish.bundle, locale: spanish.locale) } == ["10 minutos", "30 minutos", "1 hora"])
}

