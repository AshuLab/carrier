import Testing

@testable import CarrierCore

private func claude(model: String = "default", effort: String? = "medium", mode: String = "default") -> [ChatOption] {
    [
        ChatOption(id: "permissionMode", label: "Permission mode", values: ["default", "acceptEdits", "plan", "auto", "dontAsk"].map { .init(id: $0, label: $0) }, current: mode),
        ChatOption(id: "model", label: "Model", values: [.init(id: "default", label: "Default (recommended)"), .init(id: "opus", label: "Opus")], current: model),
    ] + (effort.map { [ChatOption(id: "effort", label: "Reasoning effort", values: ["low", "medium", "high", "xhigh"].map { .init(id: $0, label: $0) }, current: $0)] } ?? [])
}

@Test func theMenuHasTheModelsAReasoningScaleAndAnAccessScaleFromTheCarefulToTheFree() {
    let menu = composerMenu(claude(), bundle: english.bundle, locale: english.locale)
    #expect(menu.models.map(\.id) == ["default", "opus"] && menu.pillModel == "Default")
    #expect(menu.reasoning?.steps.map(\.label) == ["Low", "Medium", "High", "Extra high"] && menu.pillReasoning == "Medium")
    #expect(menu.access.count == 1 && menu.access[0].title == "Access")
    #expect(menu.access[0].steps.map(\.id) == ["plan", "default", "acceptEdits", "auto", "dontAsk"] && menu.access[0].index == 1)
}

@Test func codexListsTwoScalesAndAnUnknownValueGoesLast() {
    let menu = composerMenu([
        ChatOption(id: "approvalPolicy", label: "Approval policy", values: ["never", "untrusted", "surprise"].map { .init(id: $0, label: $0) }, current: "untrusted"),
        ChatOption(id: "sandbox", label: "Sandbox", values: ["workspace-write", "read-only"].map { .init(id: $0, label: $0) }, current: "workspace-write"),
    ], bundle: english.bundle, locale: english.locale)
    #expect(menu.access.map(\.title) == ["Approval policy", "Sandbox"])
    #expect(menu.access[0].steps.map(\.id) == ["untrusted", "never", "surprise"] && menu.access[1].steps.map(\.id) == ["read-only", "workspace-write"])
    #expect(menu.accessFlag == nil && menu.models.isEmpty)
}

@Test func aSegmentSaysAKnownValueShortAndKeepsTheLabelOfAnUnknownOne() {
    let short = { (option: String, value: String, label: String) in shortChoiceLabel(option: option, value: value, label: label, bundle: english.bundle, locale: english.locale) }
    #expect(short("effort", "xhigh", "Extra high") == "XHigh" && short("effort", "high", "High") == "High")
    #expect(short("permissionMode", "default", "Ask before each change") == "Ask" && short("approvalPolicy", "on-request", "The agent decides when to ask") == "Agent decides")
    #expect(short("permissionMode", "surprise", "Surprise") == "Surprise")
}

@Test func anOptionOfOnAndOffIsASwitchAndTheRestAreListedAfterTheScalesInTheProvidersOrder() {
    let onOff = { (id: String, current: String) in ChatOption(id: id, label: id, values: [.init(id: "off", label: "Off"), .init(id: "on", label: "On")], current: current) }
    let menu = composerMenu(claude() + [onOff("ultracode", "off"), onOff("fast", "on"), ChatOption(id: "runtime", label: "Runtime", values: ["a", "b", "c"].map { .init(id: $0, label: $0) }, current: "a")], bundle: english.bundle, locale: english.locale)
    #expect(menu.others.map(\.id) == ["ultracode", "fast", "runtime"])
    #expect(menu.others.map(\.isSwitch) == [true, true, false])
    #expect(menu.others[0].isOn == false && menu.others[0].flipped?.id == "on" && menu.others[1].isOn && menu.others[1].flipped?.id == "off")
    #expect(menu.models.count == 2 && menu.access.count == 1 && menu.reasoning != nil)
    #expect(composerMenu(claude(), bundle: english.bundle, locale: english.locale).others.isEmpty)
}

@Test func twoValuesThatAreNotOnAndOffAreAMenuAndOnlyTheFreestAccessIsFlagged() {
    let row = optionRows([ChatOption(id: "mode", label: "Mode", values: [.init(id: "fast", label: "Fast"), .init(id: "slow", label: "Slow")], current: "fast")])[0]
    #expect(row.isSwitch == false)
    #expect(isFreest(option: "permissionMode", value: "dontAsk") && isFreest(option: "approvalPolicy", value: "never") && isFreest(option: "sandbox", value: "danger-full-access"))
    #expect(isFreest(option: "permissionMode", value: "auto") == false && isFreest(option: "effort", value: "max") == false)
}
