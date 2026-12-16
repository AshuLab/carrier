import Foundation
import Testing

@testable import CarrierCore

// The Behavior page in Spanish (design/copy/es.json): its three groups with the title, description and unit of each row, and what the engine would refuse in
// each value. The English words are asserted in BehaviorPageTests and EngineConfigTests, with `english`.

private let b = spanish.bundle
private let l = spanish.locale

@Test func whatTheEngineWouldRefuseInEachValueIsSaidInSpanish() {
    var config = EngineConfig()
    config.pollIntervalMinutes = 0
    config.logLevel = "loud"
    config.maxConcurrentEpics = 0
    config.maxLeadRounds = 0
    config.maxExecutionRetries = -1
    config.maxExecutionHours = 0
    config.githubCallTimeoutSeconds = 0
    config.finishedWindowDays = 31
    let problems = config.problems(bundle: b, locale: l)
    #expect(problems["pollIntervalMinutes"] == "Debe ser mayor que 0")
    #expect(problems["logLevel"] == "Debe ser uno de debug, info, warn, error")
    #expect(problems["maxConcurrentEpics"] == "Debe ser 1 o más")
    #expect(problems["maxLeadRounds"] == "Debe ser 1 o más")
    #expect(problems["maxExecutionRetries"] == "Debe ser 0 o más")
    #expect(problems["maxExecutionHours"] == "Debe ser 1 o más, o sin límite")
    #expect(problems["githubCallTimeoutSeconds"] == "Debe ser 1 o más")
    #expect(problems["finishedWindowDays"] == "Debe ser un número entero de 1 a 30")
}

@Test func theLimitWordsOfTheRunTimeAreSpanish() {
    #expect(Copy.behaviorLimit(bundle: b, locale: l) == "Con límite" && Copy.behaviorUnlimited(bundle: b, locale: l) == "Sin límite")
    #expect(Copy.behaviorMustBeNumber(bundle: b, locale: l) == "Debe ser un número")
}

@Test func theFilesRowsAndTheirButtonsAreSaidInSpanish() {
    let rows = behaviorGroups(folder: "/h/.carrier", home: "/h", exists: { $0 == "/h/.carrier" }, bundle: b, locale: l).last?.rows ?? []
    #expect(rows.map(\.title) == ["Carpeta de Carrier", "Registros", "Registro de inicio"])
    let buttons = rows.compactMap { row -> String? in if case .file(let file) = row.control { file.buttonTitle(bundle: b, locale: l) } else { nil } }
    #expect(buttons == ["Mostrar", "Aún no creado", "Aún no creado"])
}
