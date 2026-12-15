import Foundation
import Testing

@testable import CarrierCore

private let now = Date(timeIntervalSince1970: 1_000_000)
private let plugged = PowerFacts(onBattery: false, percent: 80)

private func decide(
    manual: AwakeManual? = nil, follows: Bool = false, grace: Int = 5, battery: BatteryRule = .below20, working: Bool = false,
    last: Date? = nil, power: PowerFacts = plugged
) -> AwakeDecision {
    var settings = AwakeSettings()
    settings.followsAgents = follows
    settings.graceMinutes = grace
    settings.battery = battery
    return awakeDecision(now: now, manual: manual, settings: settings, agentsWorking: working, lastWorked: last, power: power)
}

@Test func theBatteryRuleBlocksOnlyOnBattery() {
    let low = PowerFacts(onBattery: true, percent: 15)
    #expect(decide(manual: .indefinite, power: low).blocked == .batteryLow(15))
    #expect(decide(manual: .indefinite, power: low).holds == false)
    #expect(decide(manual: .indefinite, power: PowerFacts(onBattery: true, percent: 20)).holds)
    #expect(decide(manual: .indefinite, battery: .below10, power: low).holds)
    #expect(decide(manual: .indefinite, battery: .never, power: low).holds)
    #expect(decide(manual: .indefinite, battery: .pluggedIn, power: PowerFacts(onBattery: true, percent: 90)).blocked == .unplugged)
    #expect(decide(manual: .indefinite, battery: .pluggedIn, power: plugged).holds)
    // a Mac with no battery reports no level and is never on battery
    #expect(decide(manual: .indefinite, power: PowerFacts(onBattery: false, percent: nil)).holds)
    // on battery and the level unknown: nothing to compare, it holds
    #expect(decide(manual: .indefinite, power: PowerFacts(onBattery: true, percent: nil)).holds)
}

@Test func theToggleSaysWhatAClickDoes() {
    #expect(awakeToggleTitle(manualActive: true, defaultMinutes: 60, bundle: english.bundle, locale: english.locale) == "Stop keeping awake")
    #expect(awakeToggleTitle(manualActive: false, defaultMinutes: 60, bundle: english.bundle, locale: english.locale) == "Keep awake for 1 hour")
    #expect(awakeToggleTitle(manualActive: false, defaultMinutes: 30, bundle: english.bundle, locale: english.locale) == "Keep awake for 30 min")
    #expect(awakeToggleTitle(manualActive: false, defaultMinutes: 300, bundle: english.bundle, locale: english.locale) == "Keep awake for 5 hours")
    #expect(awakeToggleTitle(manualActive: false, defaultMinutes: 0, bundle: english.bundle, locale: english.locale) == "Keep awake")
    // a saved length that is not a choice reads as the default
    #expect(awakeToggleTitle(manualActive: false, defaultMinutes: 7, bundle: english.bundle, locale: english.locale) == "Keep awake for 1 hour")
}

@Test func theMenuShowsTheShortcutsCharacterWhenItHasOne() throws {
    func shortcut(_ code: Int, _ characters: String) throws -> DictationShortcut {
        guard case .accepted(let accepted) = recordShortcut(keyCode: code, characters: characters, modifiers: [.control, .option, .command]) else {
            throw RecordingRefused()
        }
        return accepted
    }
    #expect(awakeMenuKey(nil) == nil)
    #expect(awakeMenuKey(try shortcut(0, "a")) == "a")
    #expect(awakeMenuKey(try shortcut(49, " ")) == " ")
    // a key with a name and no character shows none
    #expect(awakeMenuKey(try shortcut(126, "")) == nil)
    #expect(awakeMenuKey(try shortcut(122, "")) == nil)
}

private struct RecordingRefused: Error {}

@Test func theLengthsAndTheBatteryRulesHaveTheirTitlesInBothLanguages() {
    #expect(AwakeLength.choices.map { AwakeLength.title($0, bundle: english.bundle, locale: english.locale) } == ["30 min", "1 hour", "2 hours", "5 hours", "Until I turn it off"])
    #expect(AwakeLength.choices.map { AwakeLength.title($0, bundle: spanish.bundle, locale: spanish.locale) } == ["30 min", "1 hora", "2 horas", "5 horas", "Hasta que lo apague"])
    #expect(BatteryRule.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) } == ["Keep awake on battery too", "Stop below 30 %", "Stop below 20 %", "Stop below 10 %", "Only while plugged in"])
    #expect(BatteryRule.allCases.map { $0.title(bundle: spanish.bundle, locale: spanish.locale) } == ["Mantener despierto también con batería", "Parar por debajo del 30 %", "Parar por debajo del 20 %", "Parar por debajo del 10 %", "Solo con el cargador conectado"])
}

@Test func theStatusLineSaysSpanishWhatIsHappeningAndWhatEndsIt() {
    var settings = AwakeSettings()
    func line(_ decision: AwakeDecision) -> String { awakeStatus(decision, settings: settings, now: now, bundle: spanish.bundle, locale: spanish.locale) }
    #expect(line(AwakeDecision()) == "Apagado")
    settings.followsAgents = true
    #expect(line(AwakeDecision()) == "Apagado · se activa cuando trabajan los agentes")
    #expect(line(AwakeDecision(reason: .manual(until: now.addingTimeInterval(4320)))) == "Despierto · quedan 1 h 12 min")
    #expect(line(AwakeDecision(reason: .manual(until: now.addingTimeInterval(1200)))) == "Despierto · quedan 20 min")
    #expect(line(AwakeDecision(reason: .manual(until: now.addingTimeInterval(7200)))) == "Despierto · quedan 2 h")
    #expect(line(AwakeDecision(reason: .manual(until: now.addingTimeInterval(10)))) == "Despierto · quedan 1 min")
    #expect(line(AwakeDecision(reason: .manual(until: nil))) == "Despierto hasta que lo apagues")
    #expect(line(AwakeDecision(reason: .agents)) == "Despierto mientras trabajan los agentes")
    #expect(line(AwakeDecision(reason: .grace(until: now.addingTimeInterval(240)))) == "Despierto · 4 min después de que terminen los agentes")
    #expect(line(AwakeDecision(reason: .agents, blocked: .batteryLow(18))) == "En pausa: batería al 18 %")
    #expect(line(AwakeDecision(reason: .agents, blocked: .unplugged)) == "En pausa: con batería")
    #expect(awakeRemaining(0, bundle: spanish.bundle, locale: spanish.locale) == "menos de 1 min")
}

@Test func theToggleAndTheNoticesSaySpanishWhatAClickDoesAndWhyItStopped() {
    #expect(awakeToggleTitle(manualActive: true, defaultMinutes: 60, bundle: spanish.bundle, locale: spanish.locale) == "Dejar de mantener despierto")
    #expect(awakeToggleTitle(manualActive: false, defaultMinutes: 60, bundle: spanish.bundle, locale: spanish.locale) == "Mantener despierto durante 1 hora")
    #expect(awakeToggleTitle(manualActive: false, defaultMinutes: 300, bundle: spanish.bundle, locale: spanish.locale) == "Mantener despierto durante 5 horas")
    #expect(awakeToggleTitle(manualActive: false, defaultMinutes: 0, bundle: spanish.bundle, locale: spanish.locale) == "Mantener despierto")
    #expect(awakeEndedNotice(nil, bundle: spanish.bundle, locale: spanish.locale) == ("Mantener despierto terminó", "Tu Mac puede volver a dormirse."))
    #expect(awakeEndedNotice(.batteryLow(9), bundle: spanish.bundle, locale: spanish.locale) == ("Mantener despierto en pausa", "La batería está al 9 %. Tu Mac ya puede dormirse; conéctalo y sigue."))
    #expect(awakeEndedNotice(.unplugged, bundle: spanish.bundle, locale: spanish.locale).body == "Tu Mac funciona con batería. Ya puede dormirse; conéctalo y sigue.")
    #expect(awakeWaitingNotice(.batteryLow(10), bundle: spanish.bundle, locale: spanish.locale) == ("Mantener despierto está esperando", "La batería está al 10 %. Se activa solo cuando conectes el Mac."))
    #expect(awakeWaitingNotice(.unplugged, bundle: spanish.bundle, locale: spanish.locale).body.hasPrefix("Tu Mac funciona con batería y elegiste mantenerlo despierto"))
    #expect(awakeIconWords(awake: true, bundle: spanish.bundle, locale: spanish.locale) == ("Carrier, manteniendo el Mac despierto", "Manteniendo el Mac despierto"))
    #expect(awakeIconWords(awake: false, bundle: spanish.bundle, locale: spanish.locale) == ("Carrier", nil))
}
