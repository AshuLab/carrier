import Testing
@testable import CarrierCore

@Test func nothingMissingIsNoNotice() {
    #expect(sessionsHostNotice(missing: [], bundle: english.bundle, locale: english.locale) == nil)
}

@Test func theNoticeNamesWhatIsMissingAndWhereToFixIt() throws {
    let one = try #require(sessionsHostNotice(missing: ["carrier"], bundle: english.bundle, locale: english.locale))
    #expect(one.title == "The sessions service cannot start")
    #expect(one.line == "The app did not find carrier. This app has no engine inside and Homebrew has none either: run brew install ashulab/tap/carrier in Terminal.")
    let both = try #require(sessionsHostNotice(missing: ["node", "carrier"], bundle: english.bundle, locale: english.locale))
    #expect(both.line.contains("node and carrier") && both.line.contains("brew install ashulab/tap/carrier"))
    let node = try #require(sessionsHostNotice(missing: ["node"], bundle: english.bundle, locale: english.locale)).line
    #expect(node == "The app did not find node. Install Node.js 22 or newer from nodejs.org, then press Detect on the Server page in Settings.")
}

@Test func theNoticeIsSaidInSpanish() throws {
    let one = try #require(sessionsHostNotice(missing: ["carrier"], bundle: spanish.bundle, locale: spanish.locale))
    #expect(one.title == "El servicio de sesiones no puede iniciarse")
    #expect(one.line == "La app no encontró carrier. Esta app no trae el motor y Homebrew tampoco lo tiene: ejecuta brew install ashulab/tap/carrier en Terminal.")
    #expect(try #require(sessionsHostNotice(missing: ["node", "carrier"], bundle: spanish.bundle, locale: spanish.locale)).line.hasPrefix("La app no encontró node y carrier."))
    #expect(try #require(sessionsHostNotice(missing: ["node"], bundle: spanish.bundle, locale: spanish.locale)).line == "La app no encontró node. Instala Node.js 22 o posterior desde nodejs.org y pulsa Detectar en la página Servidor de Ajustes.")
}

@Test func theOlderHostNoticeIsSaidInBothLanguages() {
    #expect(sessionsHostRestartNotice(bundle: english.bundle, locale: english.locale).title == "The sessions service is older than Carrier")
    #expect(sessionsHostRestartNotice(bundle: english.bundle, locale: english.locale).line.hasPrefix("A session is working, so the app left it running."))
    #expect(sessionsHostRestartNotice(bundle: spanish.bundle, locale: spanish.locale).title == "El servicio de sesiones es más antiguo que Carrier")
    #expect(sessionsHostRestartNotice(bundle: spanish.bundle, locale: spanish.locale).line.hasPrefix("Hay una sesión trabajando, así que la app lo dejó en marcha."))
}

@Test func settingsShowsTheOlderHostNoticeWhileARestartIsAdvisedAndNotOtherwise() {
    #expect(settingsRestartNotice(restartAdvised: true, bundle: english.bundle, locale: english.locale) == sessionsHostRestartNotice(bundle: english.bundle, locale: english.locale))
    #expect(settingsRestartNotice(restartAdvised: false, bundle: english.bundle, locale: english.locale) == nil)
}
