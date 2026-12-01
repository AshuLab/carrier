import Foundation
import Testing

@testable import CarrierCore

// Terminal templates as pure values: a template from a group, a group from a template, the menus and the sidebar file that keeps them.

private let anywhere: (String) -> Bool = { _ in true }

private func tempFile() -> (url: URL, cleanup: () -> Void) {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-terminal-templates-\(UUID().uuidString)", isDirectory: true)
    return (folder.appendingPathComponent("app/state/\(TerminalSidebarLayout.fileName)"), { try? FileManager.default.removeItem(at: folder) })
}

/// A group `Dev` of two terminals: `api` with a split (a shell and a pane named logs that runs a command) and one that keeps the default name.
private func devGroup() -> (layout: TerminalSidebarLayout, registry: TerminalRegistry, group: UUID, terminals: [UUID]) {
    var registry = TerminalRegistry()
    var layout = TerminalSidebarLayout()
    let group = layout.createGroup(named: "Dev", color: .green)
    layout.setIcon(TerminalIconChoice(mark: .bolt), ofGroup: group)
    let (api, web) = (UUID(), UUID())
    let tab = registry.openTab(owner: .terminal(api), spec: TerminalLaunchSpec(workingDirectory: "/work/api"))
    registry.splitPane(
        tab.activePaneId, edge: .trailing, spec: TerminalLaunchSpec(workingDirectory: "/work/api/logs", command: "tail -f api.log", customTitle: "logs"))
    registry.openTab(owner: .terminal(web), spec: TerminalLaunchSpec(workingDirectory: "/work/web", command: "pnpm dev"))
    layout.move(api, toGroup: group)
    layout.move(web, toGroup: group)
    layout.renameTerminal(api, to: "api")
    return (layout, registry, group, [api, web])
}

struct TerminalTemplateTests {
    // MARK: a template from a group

    @Test func aGroupMakesATemplateWithItsNameColourIconTerminalsSplitsFoldersAndCommands() throws {
        let dev = devGroup()
        let template = try #require(dev.layout.template(ofGroup: dev.group, terminals: dev.registry.standaloneTerminals()))
        #expect(template.name == "Dev" && template.color == "green" && template.icon == TerminalIconChoice(mark: .bolt))
        #expect(template.terminals.map(\.name) == ["api", nil])
        let api = template.terminals[0]
        #expect(api.panes.map(\.workingDirectory) == ["/work/api", "/work/api/logs"])
        #expect(api.panes.map(\.command) == [nil, "tail -f api.log"])
        #expect(api.panes.map(\.name) == [nil, "logs"])
        #expect(api.root.leafPaneIds == api.panes.map(\.id))
        #expect(template.terminals[1].panes.map(\.command) == ["pnpm dev"])
    }

    @Test func aGroupWithNoTerminalsOrThatIsGoneMakesNoTemplate() {
        var layout = TerminalSidebarLayout()
        let empty = layout.createGroup(named: "Empty")
        let dev = devGroup()
        #expect(layout.template(ofGroup: empty, terminals: dev.registry.standaloneTerminals()) == nil)
        #expect(layout.template(ofGroup: UUID(), terminals: dev.registry.standaloneTerminals()) == nil)
        // the terminals of the group that are not alive leave nothing to save
        #expect(dev.layout.template(ofGroup: dev.group, terminals: []) == nil)
    }

    @Test func savingWithTheNameOfATemplateReplacesItWhereItWasAndAnotherNameGoesLast() throws {
        let dev = devGroup()
        let summaries = dev.registry.standaloneTerminals()
        var layout = dev.layout
        layout.saveTemplate(try #require(layout.template(ofGroup: dev.group, terminals: summaries)))
        layout.saveTemplate(TerminalGroupTemplate(
            name: "Other", color: "red", terminals: [TemplateTerminal(root: .leaf(UUID()), panes: [])]))
        let pane = TemplatePane(workingDirectory: "/x")
        layout.saveTemplate(TerminalGroupTemplate(name: "Other", color: "red", terminals: [TemplateTerminal(root: .leaf(pane.id), panes: [pane])]))
        #expect(layout.templates.map(\.name) == ["Dev", "Other"])
        // the same name again, in other capitals, replaces the first
        layout.renameGroup(dev.group, to: "dev")
        layout.removeGroup(dev.group)
        let again = TerminalGroupTemplate(name: "DEV", color: "blue", terminals: [TemplateTerminal(root: .leaf(pane.id), panes: [pane])])
        layout.saveTemplate(again)
        #expect(layout.templates.map(\.name) == ["DEV", "Other"])
        #expect(layout.templates[0].terminals.count == 1 && layout.templates[0].color == "blue")
    }

    @Test func deletingATemplateLeavesTheGroupStartedFromItAlone() throws {
        var layout = TerminalSidebarLayout()
        layout.templates = [try template(named: "Dev", panes: 1)]
        let startedResult = layout.start(layout.templates[0].id, directoryExists: anywhere)
        let started = try #require(startedResult)
        layout.deleteTemplate(layout.templates[0].id)
        #expect(layout.templates.isEmpty)
        #expect(layout.groups.map(\.id) == [started.group])
        #expect(layout.members(of: started.group, in: started.tabs.compactMap { if case .terminal(let id) = $0.owner { id } else { nil } }).count == 1)
    }

    // MARK: a group from a template

    @Test func startingATemplateMakesItsGroupWithNewIdsKeepingSplitsFoldersCommandsAndNames() throws {
        let dev = devGroup()
        var layout = dev.layout
        layout.saveTemplate(try #require(layout.template(ofGroup: dev.group, terminals: dev.registry.standaloneTerminals())))
        let saved = layout.templates[0]
        let startedResult = layout.start(saved.id, directoryExists: anywhere)
        let started = try #require(startedResult)

        let group = try #require(layout.groups.first { $0.id == started.group })
        #expect(group.id != dev.group && group.name == "Dev" && group.color == "green" && group.icon == TerminalIconChoice(mark: .bolt))
        #expect(started.tabs.count == 2)
        let terminals = started.tabs.compactMap { tab -> UUID? in if case .terminal(let id) = tab.owner { id } else { nil } }
        #expect(terminals.count == 2 && Set(terminals).isDisjoint(with: dev.terminals))
        #expect(layout.members(of: group.id, in: terminals) == terminals)
        #expect(layout.name(of: terminals[0]) == "api" && layout.name(of: terminals[1]) == nil)

        let api = started.tabs[0]
        #expect(api.orderedPanes.map(\.workingDirectory) == ["/work/api", "/work/api/logs"])
        #expect(api.orderedPanes.map(\.command) == [nil, "tail -f api.log"])
        #expect(api.orderedPanes.map(\.customTitle) == [nil, "logs"])
        #expect(api.orderedPanes.map(\.waitAfterCommand) == [false, true])
        // a split is a split: the arrangement is the template's with the panes' new ids
        #expect(api.root == saved.terminals[0].root.remapped(Dictionary(uniqueKeysWithValues: zip(saved.terminals[0].panes.map(\.id), api.orderedPaneIds))))
        // no id of the template or of the group it came from is reused
        let ids = Set(started.tabs.map(\.id)).union(started.tabs.flatMap(\.orderedPaneIds))
        #expect(ids.count == 5 && ids.isDisjoint(with: dev.registry.allPaneIds) && ids.isDisjoint(with: saved.terminals.flatMap { $0.panes.map(\.id) }))
        // starting it again shares nothing with the first
        let secondResult = layout.start(saved.id, directoryExists: anywhere)
        let second = try #require(secondResult)
        #expect(second.group != started.group)
        #expect(Set(second.tabs.flatMap(\.orderedPaneIds)).isDisjoint(with: started.tabs.flatMap(\.orderedPaneIds)))
        #expect(layout.groups.count == 3)
    }

    @Test func aFolderThatIsGoneOpensInTheFallbackAndATemplateThatIsGoneStartsNothing() throws {
        var layout = TerminalSidebarLayout()
        layout.templates = [try template(named: "Dev", panes: 1)]
        let startedResult = layout.start(layout.templates[0].id, fallbackDirectory: "/home/me", directoryExists: { $0 == "/home/me" })
        let started = try #require(startedResult)
        #expect(started.tabs[0].workingDirectory == "/home/me")
        #expect(layout.start(UUID()) == nil)
        #expect(layout.groups.count == 1)
    }

    @Test func startedTerminalsGoIntoTheRegistryAsTerminalsOfTheList() throws {
        var layout = TerminalSidebarLayout()
        layout.templates = [try template(named: "Dev", panes: 2)]
        let startedResult = layout.start(layout.templates[0].id, directoryExists: anywhere)
        let started = try #require(startedResult)
        var registry = TerminalRegistry()
        for tab in started.tabs { registry.insertTab(tab) }
        #expect(registry.standaloneTerminals().count == 1)
        #expect(registry.standaloneTerminals()[0].totalPaneCount == 2)
        #expect(registry.terminalOrder.count == 1 && registry.activeTab(for: started.tabs[0].owner)?.id == started.tabs[0].id)
    }

    // MARK: the file

    @Test func templatesSurviveARoundTripAndAFileWrittenWithoutThemStillReads() throws {
        let (url, cleanup) = tempFile()
        defer { cleanup() }
        let file = StateFile<TerminalSidebarLayout>(fileURL: url, label: "terminal sidebar", log: { _ in })
        var layout = TerminalSidebarLayout()
        layout.templates = [try template(named: "Dev", panes: 2), try template(named: "Docs", panes: 1)]
        #expect(file.save(layout))
        #expect(file.loadResult() == .loaded(layout))

        let old = Data(#"{"schemaVersion":1,"groups":[],"terminals":[]}"#.utf8)
        try old.write(to: url)
        #expect(file.loadResult() == .loaded(TerminalSidebarLayout()))
    }

    @Test func aNewerFileKeepsItsTemplatesAndEveryTerminalStaysVisible() throws {
        let (url, cleanup) = tempFile()
        defer { cleanup() }
        let file = StateFile<TerminalSidebarLayout>(fileURL: url, label: "terminal sidebar", log: { _ in })
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let newer = Data(#"{"schemaVersion":2,"templates":[{"futureField":true}]}"#.utf8)
        try newer.write(to: url)
        #expect(file.loadResult() == .rejected(.unsupportedSchema(2)))
        #expect(try Data(contentsOf: url) == newer)
        // the app then shows its terminals ungrouped: the layout it falls back to is empty
        let terminals = devGroup().registry.standaloneTerminals()
        let sections = terminalSidebarSections(terminals: terminals, layout: TerminalSidebarLayout())
        #expect(sections.displayedTerminals.count == 2)
    }

    @Test func aHandEditedTemplateIsCleanedAndOneWithNothingToStartIsDropped() throws {
        let good = try template(named: "  Dev \n", panes: 2)
        var bad = TerminalGroupTemplate(name: good.name, color: good.color, terminals: good.terminals)
        bad.color = "chartreuse"
        bad.icon = TerminalIconChoice(image: "../../etc/passwd")
        let stray = UUID()
        bad.terminals[0].panes.append(TemplatePane(id: stray, workingDirectory: "/stray"))
        bad.terminals[0].panes.append(TemplatePane(id: bad.terminals[0].panes[0].id, workingDirectory: "/duplicate"))
        bad.terminals[0].panes[0].command = "   "
        let nothing = TerminalGroupTemplate(name: "Nothing", color: "blue", terminals: [TemplateTerminal(root: .leaf(UUID()), panes: [])])
        var layout = TerminalSidebarLayout()
        layout.templates = [bad, good, nothing, TerminalGroupTemplate(name: "", color: "blue", terminals: [])]
        // a second template with the same id is read once
        layout.templates.append(good)
        let clean = layout.reconciled(known: [])
        #expect(clean.templates.map(\.id) == [bad.id, good.id])
        #expect(clean.templates[0].name == "Dev" && clean.templates[0].color == "blue" && clean.templates[0].icon == nil)
        #expect(clean.templates[0].terminals[0].panes.count == 2)
        #expect(clean.templates[0].terminals[0].panes[0].command == nil)
        #expect(clean.imageNames.isEmpty)
    }

    @Test func aTemplateKeepsItsUploadedIconFileNamed() throws {
        var layout = TerminalSidebarLayout()
        var made = try template(named: "Dev", panes: 1)
        made.icon = TerminalIconChoice(image: "abc.png")
        layout.templates = [made]
        #expect(layout.imageNames == ["abc.png"])
        #expect(layout.reconciled(known: []).imageNames == ["abc.png"])
    }

    // MARK: the menus

    @Test func thePlusMenuListsTheTemplatesWithTheirColourAndTerminalsAndSaysWhenThereAreNone() throws {
        let none = terminalAddMenu(templates: [], bundle: english.bundle, locale: english.locale)
        #expect(none.map { $0.map(\.title) } == [["New Terminal", "New Group"], ["New Group from Template", "Delete Template"]])
        #expect(none[0].map(\.action) == [.newTerminal, .newGroup])
        let empty = none[1][0].children
        #expect(empty.map(\.title) == ["No templates yet"] && empty[0].disabledReason == "No templates yet" && empty[0].action == nil)
        #expect(none[1][1].children.map(\.title) == ["No templates yet"])

        var dev = try template(named: "Dev", panes: 1)
        dev.color = "green"
        dev.terminals.append(dev.terminals[0])
        dev.terminals.append(dev.terminals[0])
        let docs = try template(named: "Docs", panes: 1)
        let menu = terminalAddMenu(templates: [dev, docs], bundle: english.bundle, locale: english.locale)
        #expect(menu[1][0].children.map(\.title) == ["Dev · 3 terminals", "Docs · 1 terminal"])
        #expect(menu[1][0].children.map(\.action) == [.startTemplate(dev.id), .startTemplate(docs.id)])
        #expect(menu[1][0].children.map(\.color) == [.green, .blue])
        #expect(menu[1][0].children.allSatisfy { $0.disabledReason == nil })
        #expect(menu[1][1].children.map(\.action) == [.deleteTemplate(dev.id), .deleteTemplate(docs.id)])
    }

    @Test func aGroupMenuOffersSaveAsTemplateExceptWhileTheGroupIsEmpty() {
        var layout = TerminalSidebarLayout()
        layout.createGroup(named: "G")
        let empty = terminalGroupMenu(group: layout.groups[0], count: 0, bundle: english.bundle, locale: english.locale)
        #expect(empty[1].map(\.title) == ["Save as Template…", "Ungroup"])
        #expect(empty[1][0].action == .saveAsTemplate && empty[1][0].disabledReason == "The group has no terminals to save")
        let two = terminalGroupMenu(group: layout.groups[0], count: 2, bundle: english.bundle, locale: english.locale)
        #expect(two[1][0].disabledReason == nil)
    }

    @Test func startingATemplateAsksOnceSayingHowManyTerminalsOpenAndThatTheirCommandsRun() throws {
        var three = try template(named: "Dev", panes: 1)
        three.terminals += [three.terminals[0], three.terminals[0]]
        let question = terminalTemplateStartQuestion(three, bundle: english.bundle, locale: english.locale)
        #expect(question.title == "Start 3 terminals and run their commands?")
        #expect(question.confirm == "Start")
        #expect(question.message.contains("“Dev”"))
        let one = terminalTemplateStartQuestion(try template(named: "Dev", panes: 1), bundle: english.bundle, locale: english.locale)
        #expect(one.title == "Start 1 terminal and run its commands?")
    }

    // MARK: Spanish

    @Test func theTemplatesAreSaidInSpanishWithTheirPlurals() throws {
        var dev = try template(named: "Dev", panes: 1)
        let b = spanish.bundle, l = spanish.locale
        let menu = terminalAddMenu(templates: [dev], bundle: b, locale: l)
        #expect(menu.map { $0.map(\.title) } == [["Nueva terminal", "Nuevo grupo"], ["Nuevo grupo desde plantilla", "Eliminar plantilla"]])
        #expect(menu[1][0].children.map(\.title) == ["Dev · 1 terminal"])
        dev.terminals += [dev.terminals[0], dev.terminals[0]]
        #expect(terminalAddMenu(templates: [dev], bundle: b, locale: l)[1][0].children.map(\.title) == ["Dev · 3 terminales"])
        #expect(terminalAddMenu(templates: [], bundle: b, locale: l)[1][0].children.map(\.title) == ["Aún no hay plantillas"])
        let question = terminalTemplateStartQuestion(dev, bundle: b, locale: l)
        #expect(question.title == "¿Iniciar 3 terminales y ejecutar sus comandos?")
        #expect(terminalTemplateStartQuestion(try template(named: "Dev", panes: 1), bundle: b, locale: l).title == "¿Iniciar 1 terminal y ejecutar sus comandos?")
        #expect(question.confirm == "Iniciar" && question.message.contains("«Dev»"))
        #expect(Copy.terminalTemplateSaved(name: "Dev", bundle: b, locale: l) == "Plantilla «Dev» guardada.")
        var layout = TerminalSidebarLayout()
        layout.createGroup(named: "G")
        let group = terminalGroupMenu(group: layout.groups[0], count: 0, bundle: b, locale: l)
        #expect(group[1][0].title == "Guardar como plantilla…" && group[1][0].disabledReason == "El grupo no tiene terminales que guardar")
    }

    @Test func savedIsSaidInEnglish() {
        #expect(Copy.terminalTemplateSaved(name: "Dev", bundle: english.bundle, locale: english.locale) == "Saved the template “Dev”.")
    }
}

/// A template with one terminal of `panes` splits side by side, each in its own folder.
private func template(named name: String, panes count: Int) throws -> TerminalGroupTemplate {
    let panes = (0..<count).map { TemplatePane(workingDirectory: "/work/\($0)", command: $0 == 0 ? "pnpm dev" : nil) }
    var root = SplitNode.leaf(panes[0].id)
    for pane in panes.dropFirst() { root = .split(axis: .horizontal, ratio: 0.5, first: root, second: .leaf(pane.id)) }
    return TerminalGroupTemplate(name: name, color: "blue", terminals: [TemplateTerminal(root: root, panes: panes)])
}
