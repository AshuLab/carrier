import Foundation

/// New terminal ⌘⌥T: with no terminal groups the row opens a standalone terminal at once; with groups it is a first step, and Return lists Standalone and each group
/// (the last one used first, tagged) as the second.
let newTerminalSource = PaletteSource(order: 40) { input in
    let (bundle, locale) = (input.bundle, input.locale)
    let title = Copy.paletteActionNewTerminal(bundle: bundle, locale: locale)
    let groups = input.terminals.compactMap(\.group)
    guard groups.isEmpty == false else {
        return [PaletteRow(id: "create.newTerminal", icon: .plus, title: title, key: "⌥⌘T", run: { $0.newTerminal(nil) })]
    }
    let last = groups.first { $0.id == input.lastTerminalGroup }
    let choices =
        [PaletteRow(id: "create.newTerminal.standalone", icon: .terminal, title: Copy.paletteNewTerminalStandalone(bundle: bundle, locale: locale), run: { $0.newTerminal(nil) })]
        + ((last.map { [$0] } ?? []) + groups.filter { $0.id != last?.id }).map { group in
            PaletteRow(
                id: "create.newTerminal.\(group.id.uuidString)", icon: .stack, title: group.name,
                kind: group.id == last?.id ? Copy.paletteLastUsed(bundle: bundle, locale: locale) : nil, run: { $0.newTerminal(group.id) })
        }
    return [
        PaletteRow(
            id: "create.newTerminal", icon: .plus, title: title, key: "⌥⌘T",
            step: PaletteStep(
                field: Copy.paletteNewTerminalWhere(bundle: bundle, locale: locale), hint: Copy.paletteBackHint(bundle: bundle, locale: locale), content: .list(choices)))
    ]
}
