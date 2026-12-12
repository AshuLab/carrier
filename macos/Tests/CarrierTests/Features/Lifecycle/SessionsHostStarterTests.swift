import CarrierCore
import Foundation
import Testing

@testable import Carrier

private let failure = LaunchFailure(reason: "node crashed", tail: "SyntaxError")

@MainActor @Test func aFailedStartIsLoggedAndShowsTheAlertOnlyForTheCallersThatAskForIt() {
    var logged: [String] = []
    var alerts: [LaunchFailure] = []
    SessionsHostStarter.report(failure, alerting: true, log: { logged.append($0) }, alert: { alerts.append($0) })
    #expect(logged.count == 1 && logged[0].contains("node crashed") && alerts == [failure])
    SessionsHostStarter.report(failure, alerting: false, log: { logged.append($0) }, alert: { alerts.append($0) })
    #expect(logged.count == 2 && alerts == [failure])
}

@Test func theFirstRunFlowStartsTheServerWithoutAlerts() throws {
    let probe = try String(contentsOf: testPaths().sources.appendingPathComponent("Carrier/Platform/ProgramProbe.swift"), encoding: .utf8)
    #expect(probe.contains("SessionsHostStarter.shared.checkWithoutAlerts") && probe.contains("checkAtOpen") == false)
}
