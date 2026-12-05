import Foundation
import Testing
@testable import CarrierCore

private let home = ServerRecord(id: UUID(), name: "Mac de casa", url: URL(string: "ws://100.101.102.103:47770")!)
private let office = ServerRecord(id: UUID(), name: "Office", url: URL(string: "wss://carrier.example.com")!)
private let choices: [ServerChoice] = [.thisMac, .remote(home), .remote(office)]

@Test func thePageListsThisMacFirstThenEachServerWithItsAddressAndMarksTheOneInUse() {
    let rows = serverRows(choices: choices, active: .remote(home), bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.title) == ["This Mac", "Mac de casa", "Office"])
    #expect(rows.map(\.detail) == ["The sessions service of this Mac", "ws://100.101.102.103:47770", "wss://carrier.example.com"])
    #expect(rows.map(\.isChosen) == [false, true, false])
    #expect(rows.map(\.id) == choices.map(\.id))
}

@Test func thisMacIsInUseUntilAServerIsChosenAndIsTheOneRowThatCannotBeRemoved() {
    let rows = serverRows(choices: choices, active: .thisMac, bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.isChosen) == [true, false, false])
    #expect(rows.map { $0.record?.id } == [nil, home.id, office.id])
    #expect(serverRows(choices: [.thisMac], active: .thisMac).count == 1)
}

@Test func theRowsSayTheirWordsInSpanishAndKeepTheNameAndAddressAsTheyWereTyped() {
    let rows = serverRows(choices: choices, active: .thisMac, bundle: spanish.bundle, locale: spanish.locale)
    #expect(rows[0].title == "Esta Mac" && rows[0].detail == "El servicio de sesiones de esta Mac")
    #expect(rows[1].title == "Mac de casa" && rows[1].detail == "ws://100.101.102.103:47770")
}

@Test func theRowsFollowTheRegistryWhenAServerIsAddedChosenAndRemoved() throws {
    let registry = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore(), places: { CarrierPlaces(folder: "/tmp/cc-home") })
    func rows() -> [ServerRow] { serverRows(choices: registry.choices, active: registry.active, bundle: english.bundle, locale: english.locale) }
    let record = try registry.add(name: "Mac at home", address: "mac-casa.tail1234.ts.net", token: "secret")
    // added, and not made the one in use
    #expect(rows().map(\.title) == ["This Mac", "Mac at home"] && rows().map(\.isChosen) == [true, false])
    #expect(rows()[1].detail == "ws://mac-casa.tail1234.ts.net:47770")
    registry.select(.remote(record))
    #expect(rows().map(\.isChosen) == [false, true])
    // removing the one in use goes back to this Mac
    registry.remove(record)
    #expect(rows().map(\.title) == ["This Mac"] && rows().map(\.isChosen) == [true])
}

@Test(arguments: [
    (ServerProblem.nameEmpty, "Give the server a name.", "Ponle un nombre al servidor."),
    (ServerProblem.urlInvalid, "That address does not look right. Use a host name or an IP address, such as mac-casa.tail1234.ts.net, with :port or wss:// if needed.",
     "Esa dirección no parece correcta. Usa un nombre de equipo o una dirección IP, como mac-casa.tail1234.ts.net, con :puerto o wss:// si hace falta."),
    (ServerProblem.urlInsecure, "A plain ws address must be on Tailscale, on this Mac or a .ts.net name. Anything else needs wss://.",
     "Una dirección ws sin cifrar debe estar en Tailscale, en esta Mac o ser un nombre .ts.net. Cualquier otra necesita wss://."),
    (ServerProblem.tokenEmpty, "Paste the server's token.", "Pega el token del servidor."),
])
func eachProblemWithWhatWasTypedIsSaidInWordsInBothLanguages(problem: ServerProblem, inEnglish: String, inSpanish: String) {
    #expect(serverAddProblem(problem, bundle: english.bundle, locale: english.locale) == inEnglish)
    #expect(serverAddProblem(problem, bundle: spanish.bundle, locale: spanish.locale) == inSpanish)
}

@Test func aFailureThatIsNotWhatWasTypedIsTheKeychainsAndSaysTheServerWasNotAdded() {
    struct Refused: Error {}
    #expect(serverAddProblem(Refused(), bundle: english.bundle, locale: english.locale) == "The token could not be saved in the Keychain, so the server was not added.")
    #expect(serverAddProblem(Refused(), bundle: spanish.bundle, locale: spanish.locale) == "No se pudo guardar el token en el Llavero, así que el servidor no se añadió.")
}

private struct RefusingTokens: TokenStore {
    struct Refused: Error {}
    func token(for id: UUID) -> String? { nil }
    func set(_ token: String, for id: UUID) throws { throw Refused() }
    func remove(_ id: UUID) {}
}

@Test func whatTheRegistryRefusesToAddReachesThePageAsWordsAndLeavesNoServer() {
    let registry = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore())
    let attempts: [(String, String, String, String)] = [
        ("", "mac-casa.tail1234.ts.net", "t", "Give the server a name."),
        ("Home", "not a url", "t", "That address does not look right. Use a host name or an IP address, such as mac-casa.tail1234.ts.net, with :port or wss:// if needed."),
        ("Home", "ws://example.com", "t", "A plain ws address must be on Tailscale, on this Mac or a .ts.net name. Anything else needs wss://."),
        ("Home", "mac-casa.tail1234.ts.net", "  ", "Paste the server's token."),
    ]
    for (name, address, token, words) in attempts {
        do { try registry.add(name: name, address: address, token: token); Issue.record("added") } catch {
            #expect(serverAddProblem(error, bundle: english.bundle, locale: english.locale) == words)
        }
    }
    #expect(registry.choices == [.thisMac])
    let refusing = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: RefusingTokens())
    do { try refusing.add(name: "Home", address: "mac-casa.tail1234.ts.net", token: "t"); Issue.record("added") } catch {
        #expect(serverAddProblem(error, bundle: english.bundle, locale: english.locale).contains("Keychain"))
    }
    #expect(refusing.choices == [.thisMac])
}

@Test func theServersPageIsSearchableByItsGroupsAndFieldsInBothLanguages() {
    let entries = buildSettingsIndex(bundle: english.bundle, locale: english.locale).filter { $0.page == .servers }
    #expect(entries.map(\.anchor) == ["servers", "servers.in-use", "servers.add.name", "servers.add.address", "servers.add.token"])
    let spanishEntries = buildSettingsIndex(bundle: spanish.bundle, locale: spanish.locale).filter { $0.page == .servers }
    #expect(spanishEntries.map(\.title) == ["Servidores", "Servidor en uso", "Nombre", "Dirección", "Token"])
    #expect(settingsResults("servidor en uso", in: spanishEntries, bundle: spanish.bundle, locale: spanish.locale).first?.rowID == "in-use")
}
