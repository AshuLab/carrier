import Foundation
import Testing

@testable import CarrierCore

@Suite struct OnboardingToolWordsTests {
    private func detail(_ id: OnboardingToolID, _ status: OnboardingToolStatus, in language: (bundle: Bundle, locale: Locale) = english) -> String {
        onboardingToolDetail(OnboardingToolRow(id: id, status: status), bundle: language.bundle, locale: language.locale)
    }

    @Test func anAgentSaysItsVersionAndThatItIsSignedIn() {
        #expect(detail(.claude, .ready(OnboardingToolDetail(path: "/Users/x/.npm/bin/claude", version: "2.1.337", signedIn: true))) == "2.1.337 · signed in")
        #expect(detail(.codex, .ready(OnboardingToolDetail(version: "0.12", signedIn: true))) == "0.12 · signed in")
        #expect(detail(.agy, .ready(OnboardingToolDetail(signedIn: true))) == "Signed in")
    }

    @Test func anAgentThatCouldNotBeReadSaysWhatItKnows() {
        #expect(detail(.claude, .ready(OnboardingToolDetail(path: "/bin/claude", version: "2.1.337"))) == "2.1.337")
        #expect(detail(.claude, .ready(OnboardingToolDetail(path: "/bin/claude"))) == "/bin/claude")
        #expect(detail(.claude, .ready(OnboardingToolDetail())) == "")
    }

    @Test func aProgramSaysWhereItIsAndWhich() {
        #expect(detail(.git, .ready(OnboardingToolDetail(path: "/usr/bin/git", version: "2.50"))) == "/usr/bin/git · 2.50")
        #expect(detail(.gh, .ready(OnboardingToolDetail(path: "/opt/homebrew/bin/gh", signedIn: true))) == "/opt/homebrew/bin/gh · signed in")
        #expect(detail(.gh, .ready(OnboardingToolDetail(path: "/opt/homebrew/bin/gh", version: "2.60", signedIn: true))) == "/opt/homebrew/bin/gh · 2.60 · signed in")
    }

    @Test func aToolThatIsNotReadySaysWhy() {
        #expect(detail(.codex, .notSignedIn) == "Not signed in.")
        #expect(detail(.claude, .missing) == "Not found.")
        #expect(detail(.git, .missing) == "Needed for worktrees.")
        #expect(detail(.gh, .missing) == "Optional. For pull requests.")
        #expect(detail(.claude, .checking) == "")
        #expect(detail(.claude, .serverUnavailable) == "")
    }

    @Test func nodeSaysWhatItNeedsAndWhichVersionIsTooOld() {
        #expect(detail(.node, .missing) == "Runs Carrier. Version 22 or newer. With nvm: nvm install 22.")
        #expect(detail(.node, .tooOld(version: "20.11.0")) == "Version 20.11.0 is too old: 22 or newer is needed. With nvm: nvm install 22.")
        #expect(detail(.node, .ready(OnboardingToolDetail(path: "/opt/homebrew/bin/node", version: "26.1.0"))) == "/opt/homebrew/bin/node · 26.1.0")
        #expect(detail(.node, .tooOld(version: "20.11.0"), in: spanish) == "La versión 20.11.0 es demasiado antigua: hace falta la 22 o posterior. Con nvm: nvm install 22.")
        #expect(detail(.node, .missing, in: spanish) == "Ejecuta Carrier. Versión 22 o posterior. Con nvm: nvm install 22.")
    }

    @Test func theStateIsAWordInBothLanguages() {
        func word(_ status: OnboardingToolStatus, _ language: (bundle: Bundle, locale: Locale)) -> String? {
            onboardingToolStateWord(status, bundle: language.bundle, locale: language.locale)
        }
        #expect(word(.ready(OnboardingToolDetail()), english) == "Ready")
        #expect(word(.notSignedIn, english) == "Not signed in")
        #expect(word(.missing, english) == "Not installed")
        #expect(word(.tooOld(version: "20.1.0"), english) == "Too old")
        #expect(word(.tooOld(version: "20.1.0"), spanish) == "Demasiado antiguo")
        #expect(word(.serverUnavailable, english) == "Server not answering")
        #expect(word(.checking, english) == nil)
        #expect(word(.ready(OnboardingToolDetail()), spanish) == "Listo")
        #expect(word(.notSignedIn, spanish) == "Sin sesión iniciada")
        #expect(word(.missing, spanish) == "No instalado")
        #expect(word(.serverUnavailable, spanish) == "El servidor no responde")
    }

    @Test func everyToolHasAName() {
        let names = OnboardingToolID.allCases.map { onboardingToolTitle($0, bundle: english.bundle, locale: english.locale) }
        #expect(names == ["Claude Code", "Codex", "Antigravity", "Node.js", "git", "GitHub CLI"])
    }

    @Test func spanishDetailsAreTranslated() {
        #expect(detail(.codex, .notSignedIn, in: spanish) == "Sin sesión iniciada.")
        #expect(detail(.claude, .ready(OnboardingToolDetail(version: "2.1", signedIn: true)), in: spanish) == "2.1 · sesión iniciada")
    }
}
