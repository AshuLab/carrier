import Testing
@testable import CarrierCore

@Test func anAnswerIsSaidSentenceBySentenceAsItIsWritten() {
    var spoken = SpokenText()
    #expect(spoken.take("Listo. El PR 21", done: false) == ["Listo."])
    #expect(spoken.take("Listo. El PR 2194 está en la versión 0.41 ya", done: false) == [])
    #expect(spoken.take("Listo. El PR 2194 está en la versión 0.41 ya", done: true) == ["El PR 2194 está en la versión 0.41 ya"])
    #expect(spoken.take("Listo. El PR 2194 está en la versión 0.41 ya", done: true) == [])
}

@Test func codeAndMarkdownAreNotReadAloud() {
    var spoken = SpokenText()
    #expect(spoken.take("Corré esto:\n```sh\nls. foo\n", done: false) == ["Corré esto:"])
    #expect(spoken.take("Corré esto:\n```sh\nls. foo\n```\n- Mirá **el** [PR](https://x.y/z).\n", done: true) == ["Mirá el PR."])
}

@Test func onlyABareOrderStopsTheAgent() {
    #expect(isStopOrder("¡Pará!", in: "es") && isStopOrder("Stop.", in: "es"))
    #expect(isStopOrder("Para la sesión de docs, decile que siga", in: "es") == false && isStopOrder("", in: "es") == false)
}
