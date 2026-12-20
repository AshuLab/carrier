import Foundation
import Testing

@testable import CarrierCore

// The Server page's engine groups in Spanish (design/copy/es.json): their rows, the programs' versions and problems, the readiness banner and what the page says when the engine did not apply a save. The English words are asserted in the other files of this folder,
// with `english`.

private let b = spanish.bundle
private let l = spanish.locale

private func programs(
    carrier: String? = "/opt/homebrew/bin/carrier", source: CarrierSource? = .homebrew, version: String? = "1.4.2", node: String = "/opt/homebrew/bin/node",
    path: String = "/opt/homebrew/bin:/usr/bin", nodeVersion: String? = "v22.1.0", runs: Bool = true, read: Bool = true
) -> EnginePrograms {
    EnginePrograms(
        carrier: carrier, carrierSource: source, carrierVersion: version, setup: SetupSettings(node: node, path: path), nodeVersion: nodeVersion, carrierRuns: runs, versionsRead: read)
}

private func rows(_ programs: EnginePrograms = programs()) -> [EngineRow] {
    [carrierProgramRow(programs, bundle: b, locale: l), nodeProgramRow(programs, bundle: b, locale: l), pathEnvironmentRow(programs.setup, bundle: b, locale: l)]
}

@Test func theEnginePageSaysItsGroupsAndTheStartingRowsInSpanish() {
    #expect(serverStartOnOpenRow(bundle: b, locale: l).title == "Iniciar el servidor al abrir la app")
    let starting = fleetStartingRows(configured: true, bundle: b, locale: l)
    #expect(starting.map(\.title) == ["Iniciar Fleet al abrir la app", "Preguntar antes de detener Fleet"])
    #expect(starting[0].detail == "Fleet empieza a trabajar en los epics marcados como listos en cuanto se abre la app")
    #expect(starting[1].detail == "Solo cuando detenerlo interrumpiría epics en marcha")
    #expect(fleetStartingRows(configured: false, bundle: b, locale: l)[0].detail == "No hace nada hasta que Fleet esté configurado")
}

@Test func theProgramsSayTheirVersionsAndWhatIsMissingInSpanish() {
    let items = rows()
    #expect(items[0].detail == "De Homebrew · Versión 1.4.2" && items[1].detail == "Versión 22.1.0")
    #expect(items[2].detail == "Con lo que se ejecutan Fleet y el servidor")
    let reading = rows(programs(version: nil, nodeVersion: nil, read: false))
    #expect(reading[0].detail == "De Homebrew · Leyendo la versión…" && reading[1].detail == "Leyendo la versión…")
    let silent = rows(programs(version: nil, nodeVersion: nil))
    #expect(silent[0].problem == "No respondió a “carrier --version”" && silent[1].problem == "No respondió a “node --version”")
    let none = rows(programs(carrier: nil, source: nil, node: "", path: ""))
    #expect(none[0].note == "No encontrado" && none[1].note == "No encontrado")
    #expect(none[2].detail == "Aún no se encontró, así que Fleet y el servidor usan el PATH del sistema")
    let own = rows(programs(source: .own, runs: false))[0]
    #expect(own.detail == "Tu propio carrier · Versión 1.4.2" && own.problem == "No se ejecuta nada en esta ruta" && own.offersDefault == .homebrew)
}

@Test func theReadinessBannerSaysWhatCarrierNeedsInSpanishWithTwoNamesJoinedByY() {
    #expect(readinessBanner(missing: [], detecting: false, bundle: b, locale: l).title == "Iniciar Fleet está listo")
    #expect(readinessBanner(missing: [], detecting: false, bundle: b, locale: l).detail == "Se encontró todo lo que necesita.")
    #expect(readinessBanner(missing: ["carrier"], detecting: false, bundle: b, locale: l).title == "A Fleet le falta carrier para iniciar")
    #expect(readinessBanner(missing: ["carrier"], detecting: false, bundle: b, locale: l).detail
        == "Esta app no trae el motor de Carrier. Instala carrier con Homebrew, o elige tu propia copia en Programas, y pulsa Comprobar de nuevo.")
    #expect(readinessBanner(missing: [], detecting: true, bundle: b, locale: l).title == "Buscando lo que Fleet necesita")
}

