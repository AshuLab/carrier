import Foundation
import Testing
@testable import CarrierCore

private let home = ServerRecord(id: UUID(), name: "Mac de casa", url: URL(string: "ws://100.101.102.103:47770")!)
private let office = ServerRecord(id: UUID(), name: "Office", url: URL(string: "wss://carrier.example.com")!)
private let choices: [ServerChoice] = [.thisMac, .remote(home), .remote(office)]

@Test func thePageListsThisMacFirstThenEachServerWithItsStateAddressAndVersionAndMarksTheOneInUse() {
    let rows = serverRows(
        choices: choices, active: .remote(home), thisMac: (.running, "0.26.0"),
        reach: [home.id: .connected(version: "0.25.3"), office.id: .unreachable], bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.title) == ["This Mac", "Mac de casa", "Office"])
    #expect(rows.map(\.detail) == [
        "Running · Local server · 0.26.0", "Connected · ws://100.101.102.103:47770 · 0.25.3", "Cannot reach it · wss://carrier.example.com",
    ])
    #expect(rows.map(\.tone) == [.good, .good, .bad])
    #expect(rows.map(\.isChosen) == [false, true, false])
    #expect(rows.map(\.id) == choices.map(\.id))
}

@Test func aServerNotLookedAtYetIsBeingReadAndThisMacShowsNoVersionWhileItIsStopped() {
    let rows = serverRows(choices: choices, active: .thisMac, thisMac: (.stopped, "0.26.0"), bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.detail) == ["Stopped · Local server", "Checking… · ws://100.101.102.103:47770", "Checking… · wss://carrier.example.com"])
    #expect(rows.map(\.tone) == [.bad, .pending, .pending])
    // a connected server whose hello had no version says none
    let noVersion = serverRows(choices: choices, active: .thisMac, reach: [home.id: .connected(version: nil)], bundle: english.bundle, locale: english.locale)
    #expect(noVersion[1].detail == "Connected · ws://100.101.102.103:47770")
}

@Test func thisMacIsInUseUntilAServerIsChosenAndIsTheOneRowThatCannotBeRemoved() {
    let rows = serverRows(choices: choices, active: .thisMac, bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.isChosen) == [true, false, false])
    #expect(rows.map { $0.record?.id } == [nil, home.id, office.id])
    #expect(serverRows(choices: [.thisMac], active: .thisMac).count == 1)
}

@Test func theRowsSayTheirWordsInSpanishAndKeepTheNameAndAddressAsTheyWereTyped() {
    let rows = serverRows(
        choices: choices, active: .thisMac, thisMac: (.running, "0.26.0"), reach: [home.id: .connected(version: "0.26.0"), office.id: .unreachable],
        bundle: spanish.bundle, locale: spanish.locale)
    #expect(rows[0].title == "Esta Mac" && rows[0].detail == "En marcha · Servidor local · 0.26.0")
    #expect(rows[1].title == "Mac de casa" && rows[1].detail == "Conectado · ws://100.101.102.103:47770 · 0.26.0")
    #expect(rows[2].detail == "No se puede llegar a él · wss://carrier.example.com")
}

@Test func theRowsFollowTheRegistryWhenAServerIsAddedChosenAndRemoved() throws {
    let registry = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: MemoryTokenStore(), places: { CarrierPlaces(folder: "/tmp/cc-home") })
    func rows() -> [ServerRow] { serverRows(choices: registry.choices, active: registry.active, bundle: english.bundle, locale: english.locale) }
    let record = try registry.add(name: "Mac at home", address: "mac-casa.tail1234.ts.net", token: "secret")
    // added, and not made the one in use
    #expect(rows().map(\.title) == ["This Mac", "Mac at home"] && rows().map(\.isChosen) == [true, false])
    #expect(rows()[1].detail == "Checking… · ws://mac-casa.tail1234.ts.net:47770")
    registry.select(.remote(record))
    #expect(rows().map(\.isChosen) == [false, true])
    // removing the one in use goes back to this Mac
    registry.remove(record)
    #expect(rows().map(\.title) == ["This Mac"] && rows().map(\.isChosen) == [true])
}

@Test(arguments: [
    (ServerProblem.nameTooLong, "That name is too long. Use 100 characters or fewer.", "Ese nombre es demasiado largo. Usa 100 caracteres o menos."),
    (ServerProblem.urlInvalid, "That address does not look right. Use a host name or an IP address, such as mac-casa.tail1234.ts.net, with :port or wss:// if needed.",
     "Esa dirección no parece correcta. Usa un nombre de equipo o una dirección IP, como mac-casa.tail1234.ts.net, con :puerto o wss:// si hace falta."),
    (ServerProblem.urlInsecure, "A plain ws address must be on Tailscale, on this Mac or a .ts.net name. Anything else needs wss://.",
     "Una dirección ws sin cifrar debe estar en Tailscale, en esta Mac o ser un nombre .ts.net. Cualquier otra necesita wss://."),
])
func eachProblemWithWhatWasTypedIsSaidInWordsInBothLanguages(problem: ServerProblem, inEnglish: String, inSpanish: String) {
    #expect(serverAddProblem(problem, bundle: english.bundle, locale: english.locale) == inEnglish)
    #expect(serverAddProblem(problem, bundle: spanish.bundle, locale: spanish.locale) == inSpanish)
}

@Test func aServerThatRefusesOrDoesNotAnswerIsSaidInTheWordsOfWhatHappened() {
    let refusal = Refusal.words("bad token")
    #expect(serverCheckProblem(ControlError.remote(refusal), host: "casa", bundle: english.bundle, locale: english.locale) == refusal.shown(bundle: english.bundle, locale: english.locale))
    #expect(serverCheckProblem(ControlError.timeout, host: "casa", bundle: english.bundle, locale: english.locale)
        == "Can't reach casa. Check that the other Mac is awake and running carrier server, and that the address is right.")
    #expect(serverCheckProblem(ControlError.closed, host: "casa", bundle: spanish.bundle, locale: spanish.locale)
        == "No se puede llegar a casa. Revisa que la otra Mac esté despierta y ejecutando carrier server, y que la dirección sea correcta.")
}

@Test func everyIconOfAServerHasATitleInBothLanguagesAndOnlyTheCarrierMarkHasNoAppIcon() {
    for icon in HostIcon.allCases {
        #expect(icon.title(bundle: english.bundle, locale: english.locale).isEmpty == false)
        #expect(icon.title(bundle: spanish.bundle, locale: spanish.locale).isEmpty == false)
        // the stored name is the case's own and reads back as it
        #expect(HostIcon(rawValue: icon.rawValue) == icon)
        let coded = try? JSONEncoder().encode([icon])
        #expect(coded.flatMap { try? JSONDecoder().decode([HostIcon].self, from: $0) } == [icon])
    }
    #expect(HostIcon.allCases.filter { $0.appIcon == nil } == [.carrier])
    #expect(HostIcon.chip.title(bundle: spanish.bundle, locale: spanish.locale) == "Chip" && HostIcon.cloud.title(bundle: spanish.bundle, locale: spanish.locale) == "Nube")
    #expect(HostIcon.keyboard.title(bundle: spanish.bundle, locale: spanish.locale) == "Teclado" && HostIcon.world.title(bundle: english.bundle, locale: english.locale) == "World")
}

@Test func theIconsOfAServerAreThe24OfThreeFullRowsAndEachIsADifferentGlyphWithADifferentName() {
    #expect(HostIcon.allCases.count == 24 && HostIcon.allCases.count % 8 == 0)
    #expect(HostIcon.allCases.first == .carrier, "the Auto cell is the first")
    #expect(Set(HostIcon.allCases.compactMap(\.appIcon)).count == 23)
    #expect(Set(HostIcon.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) }).count == 24)
    #expect(Set(HostIcon.allCases.map { $0.title(bundle: spanish.bundle, locale: spanish.locale) }).count == 24)
    // the names an earlier version stored keep their glyph
    let earlier: [(String, AppIcon?)] = [
        ("carrier", nil), ("desktop", .desktop), ("server", .server), ("home", .home), ("cloud", .cloud), ("chip", .cpu), ("drive", .harddrive), ("terminal", .squareTerminal),
    ]
    for (raw, glyph) in earlier { #expect(HostIcon(rawValue: raw)?.appIcon == glyph, "\(raw)") }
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
        (String(repeating: "x", count: 101), "mac-casa.tail1234.ts.net", "t", "That name is too long. Use 100 characters or fewer."),
        ("Home", "not a url", "t", "That address does not look right. Use a host name or an IP address, such as mac-casa.tail1234.ts.net, with :port or wss:// if needed."),
        ("Home", "ws://example.com", "t", "A plain ws address must be on Tailscale, on this Mac or a .ts.net name. Anything else needs wss://."),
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

@Test func theRemoteHostsPageIsSearchableByItsGroupInBothLanguages() {
    let entries = buildSettingsIndex(bundle: english.bundle, locale: english.locale).filter { $0.page == .servers }
    #expect(entries.map(\.anchor) == ["servers", "servers.hosts"])
    #expect(entries.map(\.title) == ["Remote Hosts", "Hosts"])
    let spanishEntries = buildSettingsIndex(bundle: spanish.bundle, locale: spanish.locale).filter { $0.page == .servers }
    #expect(spanishEntries.map(\.title) == ["Servidores remotos", "Servidores"])
}

@Test func theServerPageIsSearchableByItsRowsInBothLanguages() {
    let entries = buildSettingsIndex(bundle: english.bundle, locale: english.locale).filter { $0.page == .server }
    #expect(entries.map(\.anchor) == ["server", "server.status.server", "server.status.sessions", "server.startup.startup-switch", "server.share.share-switch", "server.tailscale.tailscale-state", "server.ssh.ssh-remote-login", "server.ssh.ssh-line", "server.ssh.ssh-address", "server.ssh.ssh-test", "server.token.token-value", "server.version.installed", "server.version.compatibility"])
    let spanishEntries = buildSettingsIndex(bundle: spanish.bundle, locale: spanish.locale).filter { $0.page == .server }
    #expect(spanishEntries.map(\.title) == ["Servidor", "Servidor de Carrier", "Sesiones", "Mantener el servidor encendido", "Permitir que otros dispositivos se conecten", "Tailscale", "Sesión remota", "Túnel", "Dirección para agregar", "Comando de prueba", "Token", "Instalada", "Compatibilidad"])
}

private func hostRows(_ reach: [UUID: HostReach], appVersion: String = "0.27.0", _ locale: (bundle: Bundle, locale: Locale) = english) -> [RemoteHostRow] {
    remoteHostRows(records: [home, office], reach: reach, appVersion: appVersion, bundle: locale.bundle, locale: locale.locale)
}

@Test func theRemoteHostsPageListsOnlyTheServersAddedEachWithOneLineOfItsState() {
    let rows = hostRows([home.id: .connected(version: "0.27.0"), office.id: .unreachable])
    #expect(rows.map(\.title) == ["Mac de casa", "Office"])
    #expect(rows.map(\.detail) == ["Connected · ws://100.101.102.103:47770 · 0.27.0", "Cannot reach it · wss://carrier.example.com"])
    #expect(rows.map(\.state) == [.connected, .unreachable] && rows.map(\.tone) == [.good, .bad])
    #expect(rows.map(\.problem) == [nil, "Is the server running there, and is Tailscale up on both Macs? Try carrier server status on that Mac."])
    #expect(remoteHostRows(records: []).isEmpty)
}

@Test func eachStateOfAServerSaysItsWordsAndWhatToDoAboutIt() {
    func row(_ reach: HostReach, appVersion: String = "0.27.0") -> RemoteHostRow { hostRows([home.id: reach], appVersion: appVersion)[0] }
    let checking = row(.reading)
    #expect(checking.state == .checking && checking.status == "Checking…" && checking.tone == .pending && checking.problem == nil)
    let refused = row(.refused)
    #expect(refused.state == .refused && refused.status == "Did not accept this Mac" && refused.tone == .attention)
    #expect(refused.problem == "It is not an own device of that server (another Tailscale account, or tagged). Paste the token from its Server page.")
    let older = row(.connected(version: "0.26.0"))
    #expect(older.state == .older && older.status == "Connected, older than the app" && older.tone == .attention && older.version == "0.26.0")
    #expect(older.detail == "Connected, older than the app · ws://100.101.102.103:47770 · 0.26.0")
    #expect(older.problem == "Update Carrier on that Mac; an older server may lack some features.")
    let stopped = row(.sessionsDown)
    #expect(stopped.state == .sessionsDown && stopped.status == "Connected, sessions service not running" && stopped.tone == .attention)
    #expect(stopped.problem?.hasPrefix("The server is up but nothing started its sessions service.") == true)
    // a newer server, a version that cannot be read and an app whose version is not known are connected
    #expect(row(.connected(version: "0.28.0")).state == .connected && row(.connected(version: nil)).state == .connected && row(.connected(version: "0.1.0"), appVersion: "").state == .connected)
}

@Test func theStatesAreSaidInSpanish() {
    let rows = hostRows([home.id: .refused, office.id: .sessionsDown], appVersion: "0.27.0", spanish)
    #expect(rows[0].detail == "No aceptó esta Mac · ws://100.101.102.103:47770")
    #expect(rows[1].detail == "Conectado, el servicio de sesiones no está en marcha · wss://carrier.example.com")
    #expect(rows[0].problem == "No es un dispositivo propio de ese servidor (otra cuenta de Tailscale, o con etiqueta). Pega el token de su página Servidor.")
}

@Test func whatAServerSaidWhenItFailedToOpenIsTheState() {
    #expect(hostReach(failedWith: ControlError.remote(.serverUnauthorized)) == .refused)
    #expect(hostReach(failedWith: ControlError.remote(.serverServiceDown)) == .sessionsDown)
    #expect(hostReach(failedWith: ControlError.remote(.serverRefusedOrigin)) == .unreachable)
    #expect(hostReach(failedWith: ControlError.timeout) == .unreachable && hostReach(failedWith: ControlError.closed) == .unreachable)
}

@Test func aServerAddedIsEditedByNameAddressIconAndTokenAndStaysWhereItWas() throws {
    let tokens = MemoryTokenStore()
    let registry = ServerRegistry(file: StateFile(fileURL: nil, label: "servers"), tokens: tokens)
    let first = try registry.add(name: "Mac at home", address: "mac-casa.tail1234.ts.net", token: "secret")
    let other = try registry.add(name: "Office", address: "office.tail1234.ts.net", token: "")
    registry.select(.remote(first))
    // an empty token keeps the one kept, an empty name is the host of the address
    let edited = try #require(try registry.update(first, name: " ", address: "ws://100.101.102.103:47771", token: "", icon: .cloud))
    #expect(edited.id == first.id && edited.name == "100.101.102.103" && edited.url.absoluteString == "ws://100.101.102.103:47771" && edited.icon == .cloud)
    #expect(tokens.token(for: first.id) == "secret" && registry.hasToken(for: first) && registry.hasToken(for: other) == false)
    #expect(registry.active == .remote(edited))
    // a token typed replaces it; the order of the list stays
    _ = try registry.update(edited, name: "Home", address: "mac-casa.tail1234.ts.net", token: " fresh ", icon: .carrier)
    #expect(tokens.token(for: first.id) == "fresh" && registry.choices.map(\.id) == ["this-mac", first.id.uuidString, other.id.uuidString])
    // what is wrong changes nothing, and a server that is gone is ignored
    #expect(throws: ServerProblem.urlInvalid) { try registry.update(edited, name: "x", address: "not a url", token: "nope", icon: .chip) }
    #expect(throws: ServerProblem.nameTooLong) { try registry.update(edited, name: String(repeating: "x", count: 101), address: "mac-casa.tail1234.ts.net", token: "nope", icon: .chip) }
    #expect(tokens.token(for: first.id) == "fresh")
    if case .remote(let kept) = registry.choices[1] { #expect(kept.name == "Home" && kept.icon == .carrier) } else { Issue.record("gone") }
    registry.remove(other)
    #expect(try registry.update(other, name: "Back", address: "office.tail1234.ts.net", token: "", icon: .carrier) == nil)
    #expect(registry.choices.count == 2)
}
