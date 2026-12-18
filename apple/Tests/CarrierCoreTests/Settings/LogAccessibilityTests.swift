import Testing
@testable import CarrierCore

private func call(_ arg: String = "solve:ship", status: CallStatus = .ok, ms: Int? = 80) -> ToolCall {
    var call = ToolCall(start: ChatEvent(id: 1, at: 1000, kind: "tool_start", callId: "c", tool: "Skill", arg: arg))
    call.status = status
    call.endedAt = ms.map { 1000 + $0 }
    return call
}

@Test func aSkillRowSaysItsNameItsOutcomeAndItsDuration() {
    #expect(callAccessibilityLabel(call(status: .failed, ms: 725), bundle: english.bundle, locale: english.locale) == "solve:ship, failed, 725 milliseconds")
    #expect(callAccessibilityLabel(call(ms: 2000), bundle: english.bundle, locale: english.locale) == "solve:ship, succeeded, 2 seconds")
    #expect(callAccessibilityLabel(call(status: .running, ms: nil), bundle: english.bundle, locale: english.locale) == "solve:ship, running")
    #expect(callAccessibilityLabel(call(status: .stopped, ms: nil), bundle: english.bundle, locale: english.locale) == "solve:ship, stopped")
    #expect(callAccessibilityLabel(call(ms: nil), bundle: english.bundle, locale: english.locale) == "solve:ship, succeeded")
}
