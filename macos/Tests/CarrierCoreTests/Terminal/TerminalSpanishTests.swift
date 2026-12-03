import Foundation
import Testing

@testable import CarrierCore

// The Terminal area in Spanish (design/copy/es.json): each pure function that builds a sentence says its Spanish words, and every plural and select it uses has a
// Spanish case asserted, `one` included. The English words are asserted in the other files of this folder and in CarrierTerminalStoreTests, with `english`.
// Numbers are said in Argentina's locale, whose decimals take a comma.

private let b = spanish.bundle
private let l = spanish.locale

private func process(_ title: String, _ commands: [String]) -> TerminalActiveProcess {
    TerminalActiveProcess(paneId: UUID(), paneTitle: title, commands: commands)
}

private func ask(
    _ target: TerminalCloseTarget, _ running: [TerminalActiveProcess], title: String? = nil, kind: SessionRemovalKind? = nil, error: String? = nil
) -> Question {
    terminalConfirmationQuestion(for: target, running: running, targetTitle: title, removalKind: kind, inspectionError: error, bundle: b, locale: l)
}

// MARK: the tabs, the panes and the lists

@Test func aTabWithNoPaneToNameItIsCalledTerminalInSpanish() {
    let empty = TerminalTab(owner: .terminal(UUID()), root: .leaf(UUID()), panes: [:], activePaneId: UUID())
    #expect(empty.title(bundle: b, locale: l) == "Terminal")
    let named = TerminalTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/tmp/api", title: "zsh"))
    #expect(named.title(bundle: b, locale: l) == "zsh")
    let untitled = TerminalTab(owner: .terminal(UUID()), spec: TerminalLaunchSpec(workingDirectory: "/tmp/api"))
    #expect(untitled.title(bundle: b, locale: l) == "api")
    #expect(untitled.activePane?.displayTitle(bundle: b, locale: l) == "api")
}

@Test func theSubtitleOfTheTerminalsIsSaidInSpanishWithItsPlural() {
    #expect(terminalsSubtitle(count: 0, bundle: b, locale: l) == "Sin terminales")
    #expect(terminalsSubtitle(count: 1, bundle: b, locale: l) == "1 terminal")
    #expect(terminalsSubtitle(count: 3, bundle: b, locale: l) == "3 terminales")
    #expect(Copy.terminalCount(count: 1, bundle: b, locale: l) == "1 terminal")
    #expect(Copy.terminalCount(count: 4, bundle: b, locale: l) == "4 terminales")
}

@Test func aTerminalSaysItsTabsAndPanesInSpanishWithTheirPlurals() {
    var registry = TerminalRegistry()
    let first = UUID()
    let second = UUID()
    _ = registry.openTab(owner: .terminal(first), spec: TerminalLaunchSpec(workingDirectory: "/existing/api", customTitle: "API"))
    let logs = registry.openTab(owner: .terminal(first), spec: TerminalLaunchSpec(workingDirectory: "/existing/api/logs", title: "Logs"))
    _ = registry.splitPane(logs.activePaneId, edge: .trailing)
    let web = registry.openTab(owner: .terminal(second), spec: TerminalLaunchSpec(workingDirectory: "/existing/web", title: "Web"))
    _ = registry.splitPane(web.activePaneId, edge: .trailing)
    let third = UUID()
    _ = registry.openTab(owner: .terminal(third), spec: TerminalLaunchSpec(workingDirectory: "/existing/solo"))
    _ = registry.openTab(owner: .terminal(third), spec: TerminalLaunchSpec(workingDirectory: "/existing/solo"))

    let summaries = registry.standaloneTerminals()
    #expect(summaries[0].countsSummary(bundle: b, locale: l) == "2 pestañas · 3 paneles")
    #expect(summaries[0].subtitle(home: "/existing", bundle: b, locale: l) == "~/api/logs · 2 pestañas · 3 paneles")
    #expect(summaries[1].countsSummary(bundle: b, locale: l) == "2 paneles")
    #expect(summaries[2].countsSummary(bundle: b, locale: l) == "2 pestañas")
    #expect(Copy.terminalTabsCount(count: 1, bundle: b, locale: l) == "1 pestaña")
    #expect(Copy.terminalPanesCount(count: 1, bundle: b, locale: l) == "1 panel")
    #expect(filteredStandaloneTerminals(summaries, query: "web", bundle: b, locale: l).map(\.id) == [second])
}

// MARK: the Terminal page of Settings

@Test func theTitlesTheSettingsGiveAreSaidInSpanish() {
    #expect(TerminalStyleChoice.allCases.map { $0.title(bundle: b, locale: l) } == ["Carrier", "Clásico"])
    #expect(Copy.terminalSettingsStyle(bundle: b, locale: l) == "Estilo" && Copy.terminalSettingsStyleRow(bundle: b, locale: l) == "Estilo del terminal")
    #expect(Copy.terminalSettingsShellProgram(bundle: b, locale: l) == "Shell" && Copy.terminalSettingsShellDefault(bundle: b, locale: l) == "Predeterminado")
    #expect(Copy.terminalSettingsShellProgramDetail(bundle: b, locale: l).hasSuffix("Se aplica solo a los paneles nuevos"))
    #expect(Copy.terminalSettingsStyleDetail(bundle: b, locale: l).hasSuffix("Se aplica a los paneles abiertos al instante"))
    #expect(TerminalCursorStyleChoice.allCases.map { $0.title(bundle: b, locale: l) } == ["Bloque", "Barra", "Subrayado"])
    #expect(TerminalOptionAsAlt.allCases.map { $0.title(bundle: b, locale: l) } == ["Desactivado", "Option izquierda", "Option derecha", "Ambas"])
    #expect(TerminalListSize.allCases.map { $0.title(bundle: b, locale: l) } == ["Grande", "Pequeño"])
    #expect(Copy.terminalSettingsListSize(bundle: b, locale: l) == "Tamaño de la lista")
    #expect(TerminalGroupStyle.allCases.map { $0.title(bundle: b, locale: l) } == ["Solo el título", "Todo el grupo"] && Copy.terminalSettingsGroupStyle(bundle: b, locale: l) == "Color de los grupos")
    #expect(Copy.terminalShowPanes(bundle: b, locale: l) == "Mostrar paneles" && Copy.terminalHidePanes(bundle: b, locale: l) == "Ocultar paneles")
    #expect(TerminalScrollbackLimit.allCases.map { $0.title(bundle: b, locale: l) } == ["1 MB", "10 MB", "50 MB", "100 MB"])
    #expect(TerminalSettings.minimumContrastLabel(1.0, bundle: b, locale: l) == "Desactivado · 1,0 : 1")
    #expect(TerminalSettings.minimumContrastLabel(4.5, bundle: b, locale: l) == "4,5 : 1")
}

@Test func theValuesOfTheSettingsRowsAreSaidInSpanish() {
    #expect(Copy.terminalOn(bundle: b, locale: l) == "Activado" && Copy.terminalOff(bundle: b, locale: l) == "Desactivado")
    #expect(Copy.terminalPoints(size: 13, bundle: b, locale: l) == "13 pt")
    #expect(Copy.terminalSameAsApp(theme: "Ocean", bundle: b, locale: l) == "Igual que la app (Ocean)")
    #expect(Copy.terminalSameAsAppearance(value: "Menlo", bundle: b, locale: l) == "Igual que Apariencia (Menlo)")
    #expect(Copy.terminalSettingsContrastDetail(contrast: "3,0 : 1", bundle: b, locale: l) == "Realza el texto ANSI de poco contraste · 3,0 : 1")
    #expect(Copy.terminalSettingsPaddingXDetail(size: 10, bundle: b, locale: l) == "Margen izquierdo y derecho dentro de cada panel · 10 pt")
    #expect(Copy.terminalSettingsPaddingYDetail(size: 8, bundle: b, locale: l) == "Margen superior e inferior dentro de cada panel · 8 pt")
    #expect(Copy.terminalPointsValue(count: 1, bundle: b, locale: l) == "1 punto")
    #expect(Copy.terminalPointsValue(count: 10, bundle: b, locale: l) == "10 puntos")
    #expect(Copy.terminalPercentValue(percent: 50, bundle: b, locale: l) == "50 por ciento")
}

@Test func theRowsOfBlocksAreSaidInSpanish() {
    #expect(Copy.terminalSettingsBlocksSpacingDetail(size: 8, bundle: b, locale: l) == "Espacio sobre el encabezado de cada bloque y bajo su salida · 8 pt")
    #expect(Copy.terminalSettingsBlocksDividerOpacityDetail(percent: 12, bundle: b, locale: l) == "Qué tan marcada es la línea entre bloques · 12 %")
    #expect(Copy.terminalSettingsBlocksBarWidthDetail(size: 3, bundle: b, locale: l) == "Grosor de la barra · 3 pt")
    #expect(Copy.terminalSettingsBlocksHoverMarginDetail(size: 0, bundle: b, locale: l).hasSuffix("0 va de borde a borde · 0 pt"))
    #expect(Copy.terminalSettingsBlocksHoverRadiusDetail(size: 6, bundle: b, locale: l) == "Esquinas del resaltado cuando tiene margen · 6 pt")
    #expect(Copy.terminalSettingsBlocksFollowTheme(bundle: b, locale: l) == "Seguir el tema" && Copy.terminalSettingsBlocksPickColor(bundle: b, locale: l) == "Elegir un color")
    #expect(Copy.terminalSettingsBlocksColorSucceededDetail(bundle: b, locale: l).hasPrefix("El color de la barra de un comando que terminó bien"))
    #expect(Copy.terminalSettingsBlocksPinCommand(bundle: b, locale: l) == "Comando fijado")
}

@Test func theRowsOfTheCommandLineAreSaidInSpanish() {
    #expect(TerminalContextChip.gitBranch.title(bundle: b, locale: l) == "Rama de git" && TerminalContextChip.time.title(bundle: b, locale: l) == "Hora")
    #expect(TerminalContextChip.directory.detail(bundle: b, locale: l) == "La carpeta actual del shell")
    #expect(Copy.terminalSettingsChipMoveUp(chip: "Hora", bundle: b, locale: l) == "Subir Hora")
    #expect(Copy.terminalSettingsHistoryUnit(count: 1, bundle: b, locale: l) == "comando" && Copy.terminalSettingsHistoryUnit(count: 0, bundle: b, locale: l) == "comandos")
    #expect(Copy.terminalSettingsHistoryProblem(low: 0, high: 100_000, bundle: b, locale: l).hasPrefix("Debe ser un número entero entre 0 y 100.000"))
    #expect(Copy.terminalSettingsCompletions(bundle: b, locale: l) == "Completado con Tab")
}

@Test func theBellSafetyFallbackFontAndBlinkRowsOfSettingsAreSaidInSpanish() {
    #expect(TerminalBell.allCases.map { $0.title(bundle: b, locale: l) } == ["Sonido", "Visual", "Ambos", "Ninguno"])
    #expect(TerminalClipboardWrite.allCases.map { $0.title(bundle: b, locale: l) } == ["Permitir", "Preguntar", "Denegar"])
    #expect(TerminalSecureKeyboardEntry.allCases.map { $0.title(bundle: b, locale: l) } == ["Desactivada", "Contraseñas", "Siempre"])
    #expect(Copy.terminalSettingsSecureKeyboard(bundle: b, locale: l) == "Entrada de teclado segura")
    #expect(Copy.terminalSettingsFallbackFonts(bundle: b, locale: l) == "Fuentes de respaldo")
    #expect(Copy.terminalSettingsFallbackMoveDown(font: "Menlo", bundle: b, locale: l) == "Bajar Menlo")
    #expect(Copy.terminalSettingsFallbackRemove(font: "Menlo", bundle: b, locale: l) == "Quitar Menlo")
    #expect(Copy.terminalSettingsFallbackFontsNone(bundle: b, locale: l).hasPrefix("Ninguna"))
    #expect(Copy.terminalSettingsBlinkIntervalDetail(seconds: "0,6", bundle: b, locale: l).hasSuffix("· 0,6 s"))
    #expect(Copy.terminalSecondsValue(seconds: "0,6", bundle: b, locale: l) == "0,6 segundos")
}

@Test func theColorsOfSettingsAreSaidInSpanishAndEveryRowHasItsWords() {
    // the five subsections and the grid's row
    #expect(TerminalScreen.colors.subsections.map { Copy.word($0.titleKey, bundle: b) } == ["Texto y fondo", "Cursor", "Selección", "Búsqueda", "Paleta ANSI (16)"])
    #expect(TerminalScreen.colors.subsections.map { Copy.word($0.titleKey, bundle: english.bundle) } == ["Text and background", "Cursor", "Selection", "Search", "ANSI palette (16)"])
    #expect(Copy.terminalSettingsColorsPalette(bundle: b, locale: l) == "Colores ANSI" && Copy.terminalSettingsColorsPalette(bundle: english.bundle, locale: english.locale) == "ANSI colors")
    #expect(Copy.terminalSettingsColorsPaletteDetail(bundle: b, locale: l).hasSuffix("Toca uno para cambiarlo."))
    #expect(Copy.terminalSettingsColorsPaletteDetail(bundle: english.bundle, locale: english.locale).hasSuffix("Press one to change it."))
    let rows = TerminalColorsSettings.rows + TerminalColorsSettings.paletteRows
    #expect(rows.count == 25)
    for row in rows {
        #expect(Copy.word(row.title, bundle: b)?.isEmpty == false, "\(row.title) has no Spanish words")
        // the ↺ says a colour is its own, so no row says it follows the theme
        #expect(Copy.word(row.detail, bundle: b)?.isEmpty == false && Copy.word(row.detail, bundle: b)?.lowercased().contains("sigue") == false, "\(row.detail)")
        #expect(Copy.word(row.detail, bundle: english.bundle)?.lowercased().contains("follows") == false, "\(row.detail)")
    }
    #expect(TerminalColorsSettings.paletteRows.prefix(2).map { Copy.word($0.title, bundle: b) } == ["Negro", "Rojo"])
    #expect(Copy.word(TerminalColorsSettings.paletteRows[15].title, bundle: b) == "Blanco brillante")
}

// MARK: Continue in Terminal

@Test func theCommandOfContinueInTerminalPrintsItsTwoSentencesInSpanish() {
    let resume = ValidResume(harness: "claude", sessionId: "abc", cwd: "/tmp", configDir: nil)
    let spanishLaunch = embeddedResumeLaunch(resume, bundle: b, locale: l)
    #expect(spanishLaunch.command.contains(#"\nContinuar en Terminal terminó con el estado %s."#))
    #expect(spanishLaunch.command.contains(" Pulsa Retorno para cerrar..."))
    #expect(spanishLaunch.command.contains("Continue in Terminal exited") == false)
    let englishLaunch = embeddedResumeLaunch(resume, bundle: english.bundle, locale: english.locale)
    #expect(englishLaunch.command.contains(#"\nContinue in Terminal exited with status %s."#) && englishLaunch.command.contains(" Press Return to close..."))
    #expect(Copy.terminalContinueExited(status: "1", bundle: b, locale: l) == "Continuar en Terminal terminó con el estado 1.")
}

// MARK: the confirmations

@Test func aPaneAsksBeforeClosingInSpanish() {
    let one = ask(.pane(UUID()), [process("Dev server", ["vite"])])
    #expect(one == Question(title: "¿Cerrar «Dev server»?", message: "Aún se está ejecutando un comando: vite. Cerrar esta terminal finalizará el comando.", confirm: "Cerrar"))
    let two = ask(.pane(UUID()), [process("Dev server", ["vitest", "vite"])])
    #expect(two.message == "Comandos aún en ejecución: vite, vitest. Cerrar esta terminal finalizará los comandos.")
    let unverified = ask(.pane(UUID()), [], error: "ps failed")
    #expect(unverified == Question(title: "¿Cerrar la terminal?", message: "No se pudieron verificar los comandos en ejecución. Cerrar esta terminal puede finalizar un comando activo.", confirm: "Cerrar"))
    let still = ask(.pane(UUID()), [])
    #expect(still.message == "Aún se está ejecutando un comando en esta terminal. Cerrar esta terminal lo finalizará.")
}

@Test func aTabAsksBeforeClosingInSpanishWithItsPlural() {
    let one = ask(.tab(UUID()), [process("Dev server", ["vite"])], title: "Dev")
    #expect(one == Question(title: "¿Cerrar la pestaña «Dev»?", message: "Aún se está ejecutando un comando: vite. Cerrar esta pestaña finalizará el comando.", confirm: "Cerrar"))
    let many = ask(.tab(UUID()), [process("a", ["x"]), process("b", ["y"])], title: "Dev")
    #expect(many.title == "¿Cerrar la pestaña «Dev» con 2 terminales en ejecución?")
    #expect(ask(.tab(UUID()), [process("a", ["x"]), process("b", ["y"])]).title == "¿Cerrar la pestaña con 2 terminales en ejecución?")
    let unverified = ask(.tab(UUID()), [], error: "ps failed")
    #expect(unverified == Question(title: "¿Cerrar la pestaña?", message: "No se pudieron verificar los comandos en ejecución. Cerrar esta pestaña puede finalizar comandos activos.", confirm: "Cerrar"))
    // the one of the plural, which a tab never reaches with a count of 1 but the catalog holds
    #expect(Copy.terminalConfirmTabTitleMany(count: 1, bundle: b, locale: l) == "¿Cerrar la pestaña con 1 terminal en ejecución?")
    #expect(Copy.terminalConfirmTabTitleNamedMany(count: 1, name: "Dev", bundle: b, locale: l) == "¿Cerrar la pestaña «Dev» con 1 terminal en ejecución?")
}

@Test func aSessionRemovalAsksBeforeClosingItsTerminalsInSpanish() {
    let archive = ask(.owners([.session("s")]), [process("Dev server", ["a", "b", "c", "d", "e"])], kind: .archive)
    #expect(archive == Question(
        title: "¿Archivar la sesión con la terminal en ejecución «Dev server»?",
        message: "Comandos aún en ejecución: a, b, c y 2 más. Archivar esta sesión cerrará su terminal y finalizará los comandos.",
        confirm: "Archivar"
    ))
    let delete = ask(.owners([.session("s"), .session("t")]), [process("a", ["x"]), process("b", ["y"])], kind: .delete)
    #expect(delete == Question(
        title: "¿Eliminar la sesión con 2 terminales en ejecución?",
        message: "Comandos aún en ejecución: x, y. Eliminar estas sesiones cerrará sus terminales y finalizará los comandos.",
        confirm: "Eliminar"
    ))
    let clear = ask(.owners([.session("s")]), [process("a", ["vite"])], kind: .clear)
    #expect(clear == Question(
        title: "¿Eliminar las sesiones archivadas con una terminal en ejecución?",
        message: "Aún se está ejecutando un comando: vite. Eliminar estas sesiones cerrará sus terminales y finalizará el comando.",
        confirm: "Eliminar todas"
    ))
    let clearNone = ask(.owners([.session("s")]), [], kind: .clear, error: "x")
    #expect(clearNone.title == "¿Eliminar las sesiones archivadas?")
    #expect(clearNone.message == "No se pudieron verificar los comandos en ejecución. Eliminar estas sesiones cerrará sus terminales y puede finalizar comandos activos.")
    let close = ask(.owner(.session("s")), [process("a", ["vite"])])
    #expect(close == Question(
        title: "¿Cerrar la terminal de la sesión con la terminal en ejecución «a»?",
        message: "Aún se está ejecutando un comando: vite. Cerrar su terminal finalizará el comando.",
        confirm: "Cerrar"
    ))
    let closeMany = ask(.owner(.session("s")), [process("a", ["x"]), process("b", ["y"])])
    #expect(closeMany.title == "¿Cerrar las terminales de la sesión con 2 terminales en ejecución?")
    #expect(closeMany.message == "Comandos aún en ejecución: x, y. Cerrar sus terminales finalizará los comandos.")
    let unverified = ask(.owner(.session("s")), [], error: "x")
    #expect(unverified.title == "¿Cerrar la terminal de la sesión?")
    #expect(unverified.message == "No se pudieron verificar los comandos en ejecución. Cerrar sus terminales puede finalizar comandos activos.")
    let archiveUnverified = ask(.owners([.session("s")]), [], kind: .archive, error: "x")
    #expect(archiveUnverified.title == "¿Archivar la sesión?")
    #expect(archiveUnverified.message == "No se pudieron verificar los comandos en ejecución. Archivar esta sesión cerrará sus terminales y puede finalizar comandos activos.")
    let deleteUnverified = ask(.owners([.session("s")]), [], kind: .delete, error: "x")
    #expect(deleteUnverified.message == "No se pudieron verificar los comandos en ejecución. Eliminar esta sesión cerrará sus terminales y puede finalizar comandos activos.")
    // the one of the plurals the owners' sentences use
    #expect(Copy.terminalConfirmTerminals(count: 1, bundle: b, locale: l) == "su terminal")
    #expect(Copy.terminalConfirmTerminals(count: 2, bundle: b, locale: l) == "sus terminales")
    #expect(Copy.terminalConfirmOwnerTitleMany(count: 1, prefix: "Archivar la sesión", bundle: b, locale: l) == "¿Archivar la sesión con 1 terminal en ejecución?")
    #expect(Copy.terminalConfirmOwnerTitleOne(prefix: "Archivar la sesión", bundle: b, locale: l) == "¿Archivar la sesión con una terminal en ejecución?")
}

@Test func quittingAsksBeforeClosingTheTerminalsInSpanishWithItsPlural() {
    let unverified = ask(.all, [], error: "ps failed")
    #expect(unverified == Question(title: "¿Salir de Carrier?", message: "No se pudieron verificar los comandos en ejecución. Salir de Carrier puede finalizar comandos activos.", confirm: "Salir"))
    let one = ask(.all, [process("Dev server", ["vite"])])
    #expect(one == Question(title: "¿Salir de Carrier con la terminal en ejecución «Dev server»?", message: "Aún se está ejecutando un comando: vite. Salir de Carrier finalizará el comando.", confirm: "Salir"))
    let many = ask(.all, [process("a", ["x"]), process("b", ["y"]), process("c", ["z"])])
    #expect(many.title == "¿Salir de Carrier con 3 terminales en ejecución?")
    #expect(many.message == "Comandos aún en ejecución: x, y, z. Salir de Carrier finalizará los comandos.")
    #expect(Copy.terminalConfirmQuitTitleMany(count: 1, bundle: b, locale: l) == "¿Salir de Carrier con 1 terminal en ejecución?")
    #expect(Copy.terminalConfirmQuitTitleOne(bundle: b, locale: l) == "¿Salir de Carrier con una terminal en ejecución?")
}

@Test func theCommandsStillRunningAreSaidInSpanishWithTheirPluralAndSelect() {
    #expect(Copy.terminalConfirmSummaryMore(commands: "a, b, c", count: 1, bundle: b, locale: l) == "Comandos aún en ejecución: a, b, c y 1 más.")
    #expect(Copy.terminalConfirmSummaryMore(commands: "a, b, c", count: 4, bundle: b, locale: l) == "Comandos aún en ejecución: a, b, c y 4 más.")
    #expect(Copy.terminalConfirmWhat(which: .it, bundle: b, locale: l) == "el comando")
    #expect(Copy.terminalConfirmWhat(which: .them, bundle: b, locale: l) == "los comandos")
    #expect(Copy.terminalConfirmWhat(which: .other, bundle: b, locale: l) == "los comandos activos")
    #expect(Copy.terminalConfirmSessions(which: .many, bundle: b, locale: l) == "estas sesiones")
    #expect(Copy.terminalConfirmSessions(which: .other, bundle: b, locale: l) == "esta sesión")
}

// MARK: the words the views call straight from Copy

@Test func everyTerminalKeyWithNoArgumentIsInTheSpanishCatalogWithItsSpanishWords() throws {
    let file = testPaths().root.appendingPathComponent("design/copy/es.json")
    let words = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: String])
    let plain = words.filter { key, value in key.hasPrefix("terminal") && value.contains("{") == false }
    #expect(plain.count > 70)
    for (key, value) in plain {
        #expect(b.localizedString(forKey: key, value: "missing", table: nil) == value, Comment(rawValue: key))
    }
}

@Test func theWordsWithArgumentsTheTerminalViewsCallAreSpanishWithTheirPluralsAndSelects() {
    #expect(Copy.terminalCloseNamed(title: "api", bundle: b, locale: l) == "Cerrar api")
    #expect(Copy.terminalAddTabIn(folder: "~/api", bundle: b, locale: l) == "Añadir pestaña en ~/api")
    #expect(Copy.terminalRowHelp(title: "api", folder: "/p/api", bundle: b, locale: l) == "api\n/p/api")
    #expect(Copy.terminalRowLabel(title: "api", subtitle: "~/api", bundle: b, locale: l) == "api, ~/api")
    #expect(Copy.terminalTabWithPanes(title: "api", count: 1, bundle: b, locale: l) == "api, 1 panel")
    #expect(Copy.terminalTabWithPanes(title: "api", count: 3, bundle: b, locale: l) == "api, 3 paneles")
    #expect(Copy.terminalTabHelpWithPanes(title: "api", count: 1, folder: "~/api", bundle: b, locale: l) == "api · 1 panel\n~/api")
    #expect(Copy.terminalTabHelpWithPanes(title: "api", count: 2, folder: "~/api", bundle: b, locale: l) == "api · 2 paneles\n~/api")
    #expect(Copy.terminalPaneDragHelp(title: "api", folder: "~/api", bundle: b, locale: l) == "api (~/api) — Arrastra para mover o intercambiar el panel")
    #expect(Copy.terminalPaneDragLabel(title: "api", bundle: b, locale: l) == "Mover el panel api")
    #expect(Copy.terminalPaneValue(which: .active, bundle: b, locale: l) == "Panel activo")
    #expect(Copy.terminalPaneValue(which: .other, bundle: b, locale: l) == "Panel")
    #expect(Copy.terminalContinueHelp(agent: "Claude", command: "cd x", bundle: b, locale: l).hasPrefix("Abre el panel de la terminal de abajo en la carpeta donde empezó y reanuda Claude"))
    #expect(Copy.terminalCursorStyle(style: .other, bundle: b, locale: l) == "Subrayado")
    #expect(Copy.terminalPaneExited(status: "3", bundle: b, locale: l) == "El comando terminó con el estado 3. Pulsa Retorno para cerrar.")
}

@Test func theGroupMenusAndTheCloseGroupQuestionAreSaidInSpanishWithTheirPlurals() {
    var layout = TerminalSidebarLayout()
    layout.createGroup(named: "Servidores")
    let group = layout.groups[0]
    let titles = { (count: Int) in terminalGroupMenu(group: group, count: count, bundle: b, locale: l).map { $0.map(\.title) } }
    #expect(titles(0) == [["Renombrar grupo", "Cambiar icono…", "Fijar", "Contraer"], ["Guardar como plantilla…", "Desagrupar"], ["Eliminar grupo"]])
    #expect(titles(1)[2] == ["Cerrar grupo y 1 terminal"])
    #expect(titles(3)[2] == ["Cerrar grupo y 3 terminales"])
    #expect(terminalGroupMenu(group: group, count: 0, bundle: b, locale: l)[1][1].disabledReason == "El grupo no tiene terminales que conservar")
    var collapsed = group
    collapsed.collapsed = true
    #expect(terminalGroupMenu(group: collapsed, count: 2, bundle: b, locale: l)[0].map(\.title) == ["Renombrar grupo", "Cambiar icono…", "Fijar", "Expandir"])

    var withGroup = layout
    let terminal = UUID()
    withGroup.move(terminal, toGroup: group.id)
    let menu = terminalMenu(terminal: terminal, layout: withGroup, bundle: b, locale: l)
    #expect(menu.map { $0.map(\.title) } == [["Abrir", "Nueva pestaña", "Duplicar"], ["Renombrar", "Fijar"], ["Cambiar icono…", "Mover al grupo", "Quitar del grupo"], ["Cerrar"]])
    #expect(menu[2][1].children.map(\.title) == ["Nuevo grupo…"])

    #expect(terminalTabMenu(bundle: b, locale: l).map { $0.map(\.title) } == [["Renombrar pestaña"], ["Cerrar pestaña"]])
    #expect(terminalPaneMenu(bundle: b, locale: l).map { $0.map(\.title) } == [["Renombrar panel", "Duplicar panel"], ["Cerrar el panel"]])
    #expect(Copy.terminalPaneNameField(bundle: b, locale: l) == "Nombre del panel")
    #expect(Copy.terminalShowTabs(bundle: b, locale: l) == "Mostrar pestañas")
    #expect(Copy.terminalHideTabs(bundle: b, locale: l) == "Ocultar pestañas")

    let one = terminalGroupCloseQuestion(name: "Servidores", count: 1, bundle: b, locale: l)
    let many = terminalGroupCloseQuestion(name: "Servidores", count: 5, bundle: b, locale: l)
    #expect(one.title == "¿Cerrar «Servidores» y su 1 terminal?")
    #expect(many.title == "¿Cerrar «Servidores» y sus 5 terminales?")
    #expect(many.confirm == "Cerrar grupo")
    #expect(Copy.terminalGroupLabel(name: "Servidores", count: 1, bundle: b, locale: l) == "Servidores, 1 terminal")
    #expect(Copy.terminalGroupLabel(name: "Servidores", count: 4, bundle: b, locale: l) == "Servidores, 4 terminales")
    #expect(Copy.terminalGroupNewName(bundle: b, locale: l) == "Grupo nuevo")
    #expect(Copy.terminalGroupNew(bundle: b, locale: l) == "Nuevo grupo")
    #expect(Copy.terminalGroupNameField(bundle: b, locale: l) == "Nombre del grupo")
    #expect(Copy.terminalAddHelp(bundle: b, locale: l) == "Nueva terminal o grupo")
}

@Test func theIconPickerAndItsRefusalsAreSaidInSpanish() {
    #expect(Copy.terminalChangeIcon(bundle: b, locale: l) == "Cambiar icono…")
    #expect(Copy.terminalIconAuto(bundle: b, locale: l) == "Automático")
    #expect(Copy.terminalIconImage(bundle: b, locale: l) == "Tu imagen")
    #expect(Copy.terminalIconUpload(bundle: b, locale: l) == "Subir imagen…")
    #expect(Copy.terminalIconUploadNote(bundle: b, locale: l) == "PNG, SVG, JPEG o WebP · hasta 1 MB · a 64 px")
    #expect(ProjectIconStoreError.unsupportedType.words(bundle: b, locale: l) == "Usa una imagen PNG, SVG, JPEG o WebP.")
    #expect(ProjectIconStoreError.tooLarge.words(bundle: b, locale: l) == "La imagen pesa más de 1 MB.")
}

@Test func theBlockControlsAndStopAreSaidInSpanish() {
    #expect(Copy.terminalBlockCopyCommand(bundle: b, locale: l) == "Copiar comando")
    #expect(Copy.terminalBlockCopyOutput(bundle: b, locale: l) == "Copiar salida")
    #expect(Copy.terminalBlockSelectOutput(bundle: b, locale: l) == "Seleccionar salida")
    #expect(Copy.terminalBlockRunAgain(bundle: b, locale: l) == "Ejecutar de nuevo")
    #expect(Copy.terminalBlockMore(bundle: b, locale: l) == "Más")
    #expect(Copy.terminalBlockFold(bundle: b, locale: l) == "Plegar el comando fijado")
    #expect(Copy.terminalStop(bundle: b, locale: l) == "Detener")
    #expect(Copy.terminalStopHelp(bundle: b, locale: l) == "Envía Ctrl+C para detener el comando")
}

@Test func theRowsOfTheBlockBarTheActionsAndStopAreSaidInSpanish() {
    #expect(Copy.terminalSettingsBlocksControls(bundle: b, locale: l) == "Barra en los bloques")
    #expect(Copy.terminalSettingsBlocksControlsDetail(bundle: b, locale: l).hasPrefix("Copiar salida, Ejecutar de nuevo y Más"))
    #expect(Copy.terminalSettingsBlocksActionCopyCommand(bundle: b, locale: l) == "Copiar comando")
    #expect(Copy.terminalSettingsBlocksActionCopyOutput(bundle: b, locale: l) == "Copiar salida")
    #expect(Copy.terminalSettingsBlocksActionSelectOutput(bundle: b, locale: l) == "Seleccionar salida")
    #expect(Copy.terminalSettingsBlocksActionRunAgain(bundle: b, locale: l) == "Ejecutar de nuevo")
    #expect(Copy.terminalSettingsBlocksActionRunAgainDetail(bundle: b, locale: l).hasPrefix("En el menú de un bloque y en su barra"))
    #expect(Copy.terminalSettingsStop(bundle: b, locale: l) == "Botón Detener")
    #expect(Copy.terminalSettingsStopDetail(bundle: b, locale: l).hasSuffix("envía Ctrl+C"))
}

@Test func theOpacityAndTheRowsOfShellAndNewTerminalsAreSaidInSpanish() {
    #expect(Copy.terminalSettingsOpacity(bundle: b, locale: l) == "Opacidad")
    #expect(Copy.terminalSettingsOpacityDetail(percent: 40, bundle: b, locale: l).hasPrefix("40 %. Se ve como cristal"))
    #expect(Copy.terminalSettingsStartFolder(bundle: b, locale: l) == "Carpeta de inicio")
    #expect(Copy.terminalSettingsStartFolderPlaceholder(bundle: b, locale: l) == "Carpeta personal")
    #expect(Copy.terminalSettingsEnvironment(bundle: b, locale: l) == "Entorno")
    #expect(Copy.terminalSettingsEnvironmentDetail(bundle: b, locale: l).contains("no es un lugar para secretos"))
    #expect(Copy.terminalSettingsEnvironmentLabel(bundle: b, locale: l) == "Variables de entorno, una NOMBRE=valor por línea")
    #expect(Copy.terminalSettingsUnsetEnvironment(bundle: b, locale: l) == "Variables eliminadas")
    #expect(Copy.terminalSettingsUnsetEnvironmentDetail(bundle: b, locale: l).contains("CLAUDECODE y CLAUDE_*"))
    #expect(Copy.terminalSettingsUnsetEnvironmentLabel(bundle: b, locale: l) == "Variables eliminadas, un nombre o PREFIJO* por línea")
    #expect(Copy.terminalSettingsIntegration(bundle: b, locale: l) == "Integración con el shell")
    #expect(Copy.terminalSettingsIntegrationDetail(bundle: b, locale: l).contains("clásicas"))
    #expect(Copy.terminalShellNotAFolder(bundle: b, locale: l) == "No hay ninguna carpeta en esa ruta")
    #expect(Copy.terminalShellNotAssignment(line: 2, bundle: b, locale: l).hasPrefix("La línea 2 no es NOMBRE=valor"))
    #expect(Copy.terminalShellNotAName(line: 2, bundle: b, locale: l).hasPrefix("La línea 2 no es un nombre de variable"))
}

@Test func theTextSizeItemsOfTheTerminalMenuAreSaidInSpanish() {
    #expect(Copy.terminalBiggerText(bundle: b, locale: l) == "Texto más grande")
    #expect(Copy.terminalSmallerText(bundle: b, locale: l) == "Texto más pequeño")
    #expect(Copy.terminalActualSize(bundle: b, locale: l) == "Tamaño real")
}

// MARK: the rows that tune the look

@Test func theLookRowsOfSettingsAreSaidInSpanishWithTheirUnits() throws {
    for row in TerminalLookSettings.rows {
        for key in [row.title, row.detail] {
            let es = try #require(Copy.word(key, bundle: b), "\(key) has Spanish words")
            #expect(es.isEmpty == false && es != Copy.word(key, bundle: english.bundle), "\(key) is not left in English")
        }
    }
    let row = { (id: String) in TerminalLookSettings.rows.first { $0.id == id }! }
    #expect(Copy.word(row("divider-thickness").title, bundle: b) == "Grosor del divisor")
    #expect(row("divider-thickness").shown(2, bundle: b, locale: l) == "2 pt" && row("divider-thickness").spoken(2, bundle: b, locale: l) == "2 puntos")
    #expect(row("folded-tab-arrow").shown(1.5, bundle: b, locale: l) == "1,5 pt")
    #expect(row("failure-tint-opacity").shown(0.08, bundle: b, locale: l) == "8 %" && row("failure-tint-opacity").spoken(0.08, bundle: b, locale: l) == "8 por ciento")
    #expect(row("running-reveal-delay").shown(0.25, bundle: b, locale: l) == "0,25 s" && row("bell-flash-duration").spoken(0.15, bundle: b, locale: l) == "0,15 segundos")
    #expect(row("search-text-contrast").shown(4.5, bundle: b, locale: l) == "4,5 : 1")
    #expect(row("line-height").shown(1.25, bundle: b, locale: l) == "1,25 ×" && row("scroll-speed").spoken(2, bundle: b, locale: l) == "2 veces")
    #expect(row("history-file-size").shown(1_500_000, bundle: b, locale: l) == "1,5 MB" && row("history-file-size").spoken(4_000_000, bundle: b, locale: l) == "4 megabytes")
    #expect(row("menu-rows").shown(8, bundle: b, locale: l) == "8")
}

@Test func theChipWeightTheFindMaterialAndTheFindGroupAreSaidInSpanish() throws {
    #expect(TerminalChipWeight.allCases.map { $0.title(bundle: b, locale: l) } == ["Normal", "Media", "Seminegrita", "Negrita"])
    #expect(TerminalFindMaterial.allCases.map { $0.title(bundle: b, locale: l) } == ["Ultrafino", "Fino", "Normal", "Grueso", "Ultragrueso", "Barra"])
    #expect(TerminalChipWeight.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) } == ["Regular", "Medium", "Semibold", "Bold"])
    #expect(TerminalFindMaterial.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) } == ["Ultra thin", "Thin", "Regular", "Thick", "Ultra thick", "Bar"])
    for key in ["terminalLookChipWeight", "terminalLookChipWeightDetail", "terminalLookFindMaterial", "terminalLookFindMaterialDetail", "terminalSettingsFind", "terminalSettingsFindFooter"] {
        let es = try #require(Copy.word(key, bundle: b), "\(key) has Spanish words")
        #expect(es.isEmpty == false && es != Copy.word(key, bundle: english.bundle), "\(key) is not left in English")
    }
    let row = { (id: String) in TerminalLookSettings.rows.first { $0.id == id }! }
    #expect(row("editor-max-lines").shown(8, bundle: b, locale: l) == "8" && row("chip-border-opacity").shown(0.12, bundle: b, locale: l) == "12 %")
    #expect(row("find-margin").spoken(8, bundle: b, locale: l) == "8 puntos")
}

@Test func theMouseTheWordsTheBoldAndTheSelectedTextAreSaidInSpanish() throws {
    for key in ["terminalSettingsProgramsUseMouse", "terminalSettingsWordSeparators", "terminalSettingsBoldAsBright", "terminalSettingsColorsSelectionText"] {
        for suffix in ["", "Detail"] {
            let es = try #require(Copy.word(key + suffix, bundle: b), "\(key + suffix) has Spanish words")
            #expect(es.isEmpty == false && es != Copy.word(key + suffix, bundle: english.bundle), "\(key + suffix) is not left in English")
        }
    }
}

@Test func theHomeAndTheScreensOfSettingsAreSaidInSpanish() {
    #expect(TerminalFamily.allCases.map { $0.title(bundle: b, locale: l) } == ["Apariencia", "Bloques y línea de comandos", "Comportamiento"])
    #expect(TerminalScreen.allCases.map { $0.title(bundle: b, locale: l) } == [
        "Estilo y tema", "Colores", "Texto", "Cursor", "Bloques", "Línea de comandos", "Entrada y paneles", "Alertas y seguridad", "Shell y terminales nuevas",
    ])
    #expect(TerminalScreen.allCases.map { $0.detail(bundle: b, locale: l) } == [
        "Carrier o Clásico, el tema, la ventana y los márgenes", "Texto, fondo, cursor, selección, búsqueda y la paleta ANSI", "Fuente, tamaño, interlineado y fuentes de respaldo",
        "Forma, grosor y parpadeo del cursor", "Separación, barras de estado, puntero y comando fijado", "Chips, sugerencias, listas y la búsqueda ⌘F",
        "Teclado, ratón, memoria y paneles", "La campana, el pegado y el portapapeles", "Qué shell se abre, con qué entorno y al cerrar",
    ])
    #expect(TerminalHiddenCause.classic.notice(bundle: b, locale: l) == "Solo en el estilo Carrier")
    #expect(TerminalHiddenCause.noIntegration.notice(bundle: b, locale: l) == "Necesita la integración con el shell")
    #expect(TerminalHiddenCause.classic.button(bundle: b, locale: l) == "Cambiar al estilo Carrier")
    #expect(TerminalHiddenCause.noIntegration.button(bundle: b, locale: l) == "Activar la integración con el shell")
    #expect(Copy.terminalFindStaysAvailable(bundle: b, locale: l) == "⌘F sigue disponible" && Copy.terminalResultsHidden(bundle: b, locale: l) == "Hay resultados ocultos")
    // the subsections of Style and theme, and the one simulation of its preview
    #expect(TerminalScreen.styleAndTheme.subsections.compactMap { Copy.word($0.titleKey, bundle: b) } == ["Estilo", "Tema", "Ventana y márgenes", "Legibilidad"])
    #expect(Copy.terminalSimTranslucentWindow(bundle: b, locale: l) == "Ventana translúcida")
    // Text and Cursor: their subsections and the cursor preview's simulation
    #expect(TerminalScreen.text.subsections.compactMap { Copy.word($0.titleKey, bundle: b) } == ["Fuente", "Interlineado y estilos", "Fuentes de respaldo"])
    #expect(TerminalScreen.cursor.subsections.compactMap { Copy.word($0.titleKey, bundle: b) } == ["Forma", "Parpadeo"])
    #expect(Copy.terminalSimWindowWithoutFocus(bundle: b, locale: l) == "Ventana sin foco")
    // Blocks: its seven subsections and the preview's simulation
    #expect(TerminalScreen.blocks.subsections.compactMap { Copy.word($0.titleKey, bundle: b) } == [
        "Separación y divisores", "Encabezado del bloque", "Barras de estado", "Bloque con error", "Al pasar el puntero", "Comando fijado y plegado", "Barra y acciones",
    ])
    #expect(Copy.terminalSimPointerOverBlock(bundle: b, locale: l) == "Simular: puntero sobre un bloque")
    // Command line: its five subsections (the find bar's is below), the preview's Line and Lists modes, the lists and its two simulations
    #expect(TerminalScreen.commandLine.subsections.dropLast().compactMap { Copy.word($0.titleKey, bundle: b) } == [
        "Contenido", "Tamaño", "Chips", "Sugerencias y línea ocupada", "Listas de historial y completado",
    ])
    #expect(Copy.terminalPreviewLine(bundle: b, locale: l) == "Línea" && Copy.terminalPreviewLists(bundle: b, locale: l) == "Listas")
    #expect(Copy.terminalListHistory(bundle: b, locale: l) == "Historial · Ctrl+R" && Copy.terminalListCompletion(bundle: b, locale: l) == "Completado · Tab")
    #expect(Copy.terminalSimRunningCommand(bundle: b, locale: l) == "Simular: ejecutando un comando" && Copy.terminalSimEmptyList(bundle: b, locale: l) == "Simular: lista vacía")
    #expect(Copy.terminalPreviewMode(bundle: b, locale: l) == "Qué muestra la vista previa")
    // the find bar's subsection, the preview's Search mode and its pane width
    #expect(Copy.word(TerminalSubsection.find.titleKey, bundle: b) == "Barra de búsqueda (⌘F)" && Copy.terminalPreviewSearch(bundle: b, locale: l) == "Búsqueda")
    #expect(Copy.terminalSimPaneWidth(bundle: b, locale: l) == "Ancho del panel")
    #expect(Copy.terminalSettingsFindColors(bundle: b, locale: l) == "Colores de coincidencias" && Copy.terminalSettingsFindColorsOpen(bundle: b, locale: l) == "Abrir Colores")
    #expect(Copy.terminalSettingsFindColorsDetail(bundle: b, locale: l) == "Las coincidencias de la búsqueda se colorean en Colores › Búsqueda")
    // Input and panes, Alerts and safety, and Shell and new terminals: their subsections, one screen after the other
    #expect(TerminalFamily.behavior.screens.flatMap(\.subsections).compactMap { Copy.word($0.titleKey, bundle: b) } == [
        "Teclado y ratón", "Memoria", "Paneles", "Campana", "Seguridad", "Shell", "Al abrir una terminal", "Al cerrar",
    ])
    #expect(Copy.pieceFineTuning(bundle: b, locale: l) == "Ajuste fino" && Copy.pieceExpanded(bundle: b, locale: l) == "Expandido" && Copy.pieceCollapsed(bundle: b, locale: l) == "Contraído")
}

@Test func theHomeAndTheScreensOfSettingsAreSaidInEnglish() {
    #expect(TerminalFamily.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) } == ["Appearance", "Blocks and command line", "Behavior"])
    #expect(TerminalScreen.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) } == [
        "Style and theme", "Colors", "Text", "Cursor", "Blocks", "Command line", "Input and panes", "Alerts and safety", "Shell and new terminals",
    ])
    #expect(TerminalScreen.allCases.allSatisfy { $0.detail(bundle: english.bundle, locale: english.locale).isEmpty == false })
    #expect(Copy.terminalFindStaysAvailable(bundle: english.bundle, locale: english.locale) == "⌘F stays available")
    #expect(TerminalScreen.styleAndTheme.subsections.compactMap { Copy.word($0.titleKey, bundle: english.bundle) } == ["Style", "Theme", "Window and margins", "Legibility"])
    #expect(Copy.terminalSimTranslucentWindow(bundle: english.bundle, locale: english.locale) == "Translucent window")
    #expect(TerminalScreen.text.subsections.compactMap { Copy.word($0.titleKey, bundle: english.bundle) } == ["Font", "Line height and styles", "Fallback fonts"])
    #expect(TerminalScreen.cursor.subsections.compactMap { Copy.word($0.titleKey, bundle: english.bundle) } == ["Shape", "Blinking"])
    #expect(Copy.terminalSimWindowWithoutFocus(bundle: english.bundle, locale: english.locale) == "Window without focus")
    #expect(TerminalScreen.blocks.subsections.compactMap { Copy.word($0.titleKey, bundle: english.bundle) } == [
        "Spacing and dividers", "Block header", "Status bars", "Failed block", "Pointer over a block", "Pinned and folded command", "Bar and actions",
    ])
    #expect(Copy.terminalSimPointerOverBlock(bundle: english.bundle, locale: english.locale) == "Simulate: pointer over a block")
    #expect(TerminalScreen.commandLine.subsections.dropLast().compactMap { Copy.word($0.titleKey, bundle: english.bundle) } == [
        "Content", "Size", "Chips", "Suggestions and busy line", "History and completion lists",
    ])
    #expect(Copy.terminalPreviewLine(bundle: english.bundle, locale: english.locale) == "Line" && Copy.terminalPreviewLists(bundle: english.bundle, locale: english.locale) == "Lists")
    #expect(Copy.terminalListHistory(bundle: english.bundle, locale: english.locale) == "History · Ctrl+R" && Copy.terminalListCompletion(bundle: english.bundle, locale: english.locale) == "Completion · Tab")
    #expect(Copy.terminalSimRunningCommand(bundle: english.bundle, locale: english.locale) == "Simulate: running command")
    #expect(Copy.terminalSimEmptyList(bundle: english.bundle, locale: english.locale) == "Simulate: empty list")
    #expect(Copy.word(TerminalSubsection.find.titleKey, bundle: english.bundle) == "Find bar (⌘F)" && Copy.terminalPreviewSearch(bundle: english.bundle, locale: english.locale) == "Search")
    #expect(Copy.terminalSimPaneWidth(bundle: english.bundle, locale: english.locale) == "Pane width")
    #expect(Copy.terminalSettingsFindColors(bundle: english.bundle, locale: english.locale) == "Colors of matches" && Copy.terminalSettingsFindColorsOpen(bundle: english.bundle, locale: english.locale) == "Open Colors")
    #expect(Copy.terminalSettingsFindColorsDetail(bundle: english.bundle, locale: english.locale) == "The matches of a search are colored in Colors › Search")
    #expect(TerminalFamily.behavior.screens.flatMap(\.subsections).compactMap { Copy.word($0.titleKey, bundle: english.bundle) } == [
        "Keyboard and mouse", "Memory", "Panes", "Bell", "Safety", "Shell", "When a terminal opens", "On closing",
    ])
}
