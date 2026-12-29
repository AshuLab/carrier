import Foundation
import Testing

@testable import CarrierCore

@Suite struct OnboardingToolWordsTests {
    private func detail(_ id: OnboardingToolID, _ status: OnboardingToolStatus, in language: (bundle: Bundle, locale: Locale) = english) -> String {
        onboardingToolDetail(OnboardingToolRow(id: id, status: status), bundle: language.bundle, locale: language.locale)
    }

    @Test func aProgramSaysWhereItIsAndWhich() {
        #expect(detail(.git, .ready(OnboardingToolDetail(path: "/usr/bin/git", version: "2.50"))) == "/usr/bin/git · 2.50")
        #expect(detail(.gh, .ready(OnboardingToolDetail(path: "/opt/homebrew/bin/gh", signedIn: true))) == "/opt/homebrew/bin/gh · signed in")
        #expect(detail(.gh, .ready(OnboardingToolDetail(path: "/opt/homebrew/bin/gh", version: "2.60", signedIn: true))) == "/opt/homebrew/bin/gh · 2.60 · signed in")
    }

    @Test func aToolThatIsNotReadySaysWhy() {
        #expect(detail(.gh, .notSignedIn) == "Not signed in.")
        #expect(detail(.git, .missing) == "Needed for worktrees.")
        #expect(detail(.gh, .missing) == "Optional. For pull requests.")
        #expect(detail(.git, .checking) == "")
    }

    @Test func theStateIsAWordInBothLanguages() {
        func word(_ status: OnboardingToolStatus, _ language: (bundle: Bundle, locale: Locale)) -> String? {
            onboardingToolStateWord(status, bundle: language.bundle, locale: language.locale)
        }
        #expect(word(.ready(OnboardingToolDetail()), english) == "Ready")
        #expect(word(.notSignedIn, english) == "Not signed in")
        #expect(word(.missing, english) == "Not installed")
        #expect(word(.checking, english) == nil)
        #expect(word(.ready(OnboardingToolDetail()), spanish) == "Listo")
        #expect(word(.notSignedIn, spanish) == "Sin sesión iniciada")
        #expect(word(.missing, spanish) == "No instalado")
    }

    @Test func everyToolHasAName() {
        let names = OnboardingToolID.allCases.map { onboardingToolTitle($0, bundle: english.bundle, locale: english.locale) }
        #expect(names == ["git", "GitHub CLI"])
    }

    @Test func spanishDetailsAreTranslated() {
        #expect(detail(.gh, .notSignedIn, in: spanish) == "Sin sesión iniciada.")
    }
}
