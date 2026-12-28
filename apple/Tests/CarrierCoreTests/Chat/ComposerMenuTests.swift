import Testing

@testable import CarrierCore

private func claude(model: String = "default", effort: String? = "medium", mode: String = "default") -> [ChatOption] {
    [
        ChatOption(id: "permissionMode", label: "Permission mode", values: ["default", "acceptEdits", "plan", "auto", "free"].map { .init(id: $0, label: $0) }, current: mode),
        ChatOption(id: "model", label: "Model", values: [.init(id: "default", label: "Default (recommended)"), .init(id: "opus", label: "Opus")], current: model),
    ] + (effort.map { [ChatOption(id: "effort", label: "Reasoning effort", values: ["low", "medium", "high", "xhigh"].map { .init(id: $0, label: $0) }, current: $0)] } ?? [])
}

@Test func theMenuHasTheModelsAReasoningScaleAndAnAccessScaleFromTheCarefulToTheFree() {
    let menu = composerMenu(claude(), bundle: english.bundle, locale: english.locale)
    #expect(menu.models.map(\.id) == ["default", "opus"] && menu.pillModel == "Default")
    #expect(menu.reasoning?.steps.map(\.label) == ["Low", "Medium", "High", "Extra high"] && menu.pillReasoning == "Medium")
    #expect(menu.access.count == 1 && menu.access[0].title == "Access")
    #expect(menu.access[0].steps.map(\.id) == ["plan", "default", "acceptEdits", "auto", "free"] && menu.access[0].index == 1)
}

@Test func theAccessPointsOutWhatIsFreerThanAskingAndAnUnknownValueGoesLast() {
    let flag = { (mode: String) in composerMenu(claude(mode: mode), bundle: english.bundle, locale: english.locale).accessFlag }
    #expect(flag("free") == "free".capitalized && flag("acceptEdits") != nil && flag("default") == nil && flag("plan") == nil)
    let menu = composerMenu([ChatOption(id: "permissionMode", label: "Mode", values: ["surprise", "free", "dontAsk", "default"].map { .init(id: $0, label: $0) }, current: "dontAsk")], bundle: english.bundle, locale: english.locale)
    #expect(menu.access[0].steps.map(\.id) == ["dontAsk", "default", "free", "surprise"] && menu.accessFlag == nil)
}

@Test func aSegmentSaysAKnownValueShortAndKeepsTheLabelOfAnUnknownOne() {
    let short = { (option: String, value: String, label: String) in shortChoiceLabel(option: option, value: value, label: label, bundle: english.bundle, locale: english.locale) }
    #expect(short("effort", "xhigh", "Extra high") == "XHigh" && short("effort", "high", "High") == "High")
    #expect(short("permissionMode", "default", "Ask before each change") == "Ask" && short("permissionMode", "free", "Free") == "Free")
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
    #expect(isFreest(option: "permissionMode", value: "free"))
    #expect(isFreest(option: "permissionMode", value: "auto") == false && isFreest(option: "effort", value: "max") == false)
}
