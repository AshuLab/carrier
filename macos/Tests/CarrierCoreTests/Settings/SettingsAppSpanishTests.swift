import Foundation
import Testing

@testable import CarrierCore

// The rest of Settings in Spanish (design/copy/es.json): the window and its sidebar, the General, Appearance, Notifications and Keybindings pages, the words the
// choices of the preferences give, the watched-repo notes and what VoiceOver reads for the log. English is asserted with `english` below and in the page tests.

private let b = spanish.bundle
private let l = spanish.locale

@Test func theSidebarNamesItsGroupsAndEveryPageInSpanish() {
    #expect(SettingsPage.Group.allCases.map { $0.heading(bundle: b, locale: l) } == [nil, nil, "Trabajo", "Fleet", nil, "Espacio de trabajo", "Sistema"])
    #expect(SettingsPage.allCases.map { $0.title(bundle: b, locale: l) } == [
        "Servidor", "Servidores remotos", "Proveedores", "Sesiones", "Proyectos", "Vigilancia", "Roles", "Identidades", "Comportamiento",
        "General", "Apariencia", "Notificaciones", "Atajos de teclado", "Dictado", "Mantener despierto", "Chat", "Barra lateral", "Terminal", "Permisos", "Acerca de",
    ])
    #expect(SettingsPage.general.detail(bundle: b, locale: l) == "Icono de la barra de menús y formato de hora")
    #expect(SettingsPage.keybindings.detail(bundle: b, locale: l) == "Atajos de teclado de las acciones de Carrier")
    #expect(SettingsPage.allCases.allSatisfy { $0.detail(bundle: b, locale: l).isEmpty == false })
}

@Test func thePagesAreFoundByTheirIdentifierWhateverTheLanguage() {
    for page in SettingsPage.allCases {
        #expect(SettingsPage(stored: page.rawValue) == page)
        // an earlier build stored the English title: that is still what opens the page, with the app in Spanish
        #expect(SettingsPage(stored: page.title(bundle: english.bundle, locale: english.locale)) == page)
    }
}

@Test func theGeneralPageIsInSpanish() {
    let page = generalPage(bundle: b, locale: l)
    #expect(page.menuBar == "Barra de menús" && page.display == "Horas")
    #expect(page.iconStyle == PageRowText(title: "Estilo del icono", detail: "Un contador de epics en marcha, una barra con su avance, o ambos"))
    #expect(page.animate.title == "Animar el icono" && page.listEpics.title == "Listar los epics en el menú")
    #expect(page.timeFormat.detail == "Cuánto hace («11m») o la hora en que ocurrió («14:32»)")
    #expect([page.relative, page.clockOption, page.system, page.hours12, page.hours24] == ["Relativo", "Hora exacta", "Sistema", "12 horas", "24 horas"])
}

@Test func theGeneralPageSaysTheSameEnglishAsBefore() {
    let page = generalPage(bundle: english.bundle, locale: english.locale)
    #expect(page.menuBar == "Menu bar" && page.display == "Times")
    #expect(page.iconStyle == PageRowText(title: "Icon style", detail: "A count of running epics, a bar of their progress, or both"))
    #expect(page.animate.detail == "A segment moves over the bar while epics run, except in Low Power Mode")
    #expect(page.timeFormat.detail == "How long ago (“11m”) or the time it happened (“14:32”)")
    #expect([page.relative, page.clockOption, page.system, page.hours12, page.hours24] == ["Relative", "Time of day", "System", "12-hour", "24-hour"])
}

@Test func theAppearancePageQuotesTheCurrentNumbersInSpanish() {
    let page = appearancePage(textSize: 110, iconWeight: 1.25, codeSize: 13, bundle: b, locale: l)
    #expect([page.theme, page.interface, page.icons, page.accessibility, page.code] == ["Tema", "Interfaz", "Iconos", "Accesibilidad", "Código y salida"])
    #expect(page.textSize.detail == "Para la interfaz; los mensajes y la terminal tienen su propio tamaño")
    #expect(page.textSizeValue == "110 por ciento")
    // the weight is written as the language writes numbers: a comma for Argentina
    #expect(page.iconWeight.detail == "Qué tan gruesas son las líneas de los iconos de la interfaz" && page.iconWeightValue == "1,25")
    #expect(page.codeSizeValue == "13 puntos" && appearancePage(textSize: 100, iconWeight: 1, codeSize: 1, bundle: b, locale: l).codeSizeValue == "1 punto")
    #expect([page.stateWorking, page.stateNeedsAttention, page.stateReady, page.stateProblem] == ["Trabajando", "Requiere atención", "Listo para probar", "Un problema"])
    #expect(page.colorScheme.title == "Esquema de color" && page.accent.title == "Color de énfasis" && page.translucent.title == "Ventanas translúcidas")
    #expect(page.wrap.title == "Ajustar las líneas largas" && page.lineNumbers.detail == "En los bloques de código y en la salida de comandos. Los archivos siempre los tienen")
    #expect(Copy.appearanceAccentName(theme: "Carrier", bundle: b, locale: l) == "Acento de Carrier")
    #expect([page.layout, page.cards.title, page.cardBorder.title, page.surfaces.title] == ["Disposición", "Tarjetas", "Borde", "Superficies"])
    #expect(page.surfaces.detail == "El vidrio desenfoca lo que queda detrás de botones, tarjetas y la caja de mensajes. Plano es sólido")
}

@Test func theAppearancePageSaysTheSameEnglishAsBefore() {
    let page = appearancePage(textSize: 110, iconWeight: 1.25, codeSize: 13, bundle: english.bundle, locale: english.locale)
    #expect(page.textSize.detail == "For the interface; messages and the terminal have their own size")
    #expect(page.textSizeValue == "110 percent" && page.codeSizeValue == "13 points" && page.codeSize == "Code size")
    #expect(page.iconWeight.detail == "How thick the lines of the interface icons are" && page.iconWeightValue == "1.25")
    #expect(appearancePage(textSize: 100, iconWeight: 1, codeSize: 1, bundle: english.bundle, locale: english.locale).codeSizeValue == "1 point")
    #expect(page.iconSet.detail == "The icons of the app. SF Symbols are the ones macOS uses")
    #expect([page.stateWorking, page.stateNeedsAttention, page.stateReady, page.stateProblem] == ["Working", "Needs attention", "Ready for test", "A problem"])
    #expect(Copy.appearanceAccentName(theme: "Carrier", bundle: english.bundle, locale: english.locale) == "Carrier accent")
    #expect([page.layout, page.cards.title, page.cardBorder.title, page.surfaces.title] == ["Layout", "Cards", "Border", "Surfaces"])
    #expect(page.surfaces.detail == "Glass blurs what is under buttons, cards and the message box. Flat is solid" && page.cardBorderOff == "Needs Cards: turn them on to draw a border")
}

@Test func theNotificationsPageIsInSpanish() {
    let page = notificationsPage(bundle: b, locale: l)
    #expect([page.groupCarrier, page.groupChat, page.groupDelivery] == ["Fleet", "Chat", "Todas las notificaciones"])
    #expect(page.needsAttention == PageRowText(title: "Requiere atención", detail: "Un epic se detuvo y te espera"))
    // the chat's switch has its own line and its own spoken label under the same title
    #expect(page.chatNeedsAttention == PageRowText(title: "Requiere atención", detail: "Una sesión, o una que inició, espera una aprobación o una respuesta") && page.chatNeedsAttentionLabel == "El chat requiere atención")
    #expect(page.chatDone.title == "Terminado" && page.chatDoneLabel == "Chat terminado")
    #expect(page.chatFailed == PageRowText(title: "Falló", detail: "Una sesión no pudo empezar, o su turno terminó con un error") && page.chatFailedLabel == "Chat falló")
    #expect(page.remind.detail == "Repite «Requiere atención» mientras siga sin atender")
    #expect(page.quiet.title == "Horas de silencio" && page.from.title == "Desde" && page.until.title == "Hasta")
    #expect([page.checking, page.openSystemSettings, page.allow, page.sendTest] == ["Comprobando…", "Abrir Ajustes del Sistema", "Permitir", "Enviar una prueba"])
}

@Test func theNotificationsPageSaysTheSameEnglishAsBefore() {
    let page = notificationsPage(bundle: english.bundle, locale: english.locale)
    #expect(page.needsAttention == PageRowText(title: "Needs attention", detail: "An epic stopped and waits for you"))
    #expect(page.chatNeedsAttention == PageRowText(title: "Needs attention", detail: "A session, or one it started, waits for an approval or an answer") && page.chatNeedsAttentionLabel == "Chat needs attention")
    #expect(page.chatFailed == PageRowText(title: "Failed", detail: "A session could not start, or its turn ended in an error") && page.chatFailedLabel == "Chat failed")
    #expect(page.dock.detail == "The number on the Dock icon: epics that need you or are ready for test, and sessions waiting for you")
    #expect(page.quiet.detail == "No banners or sounds. Notifications still reach Notification Center")
    #expect(page.checking == "Checking…" && page.openSystemSettings == "Open System Settings")
}

@Test func thePermissionAndTheReminderAreSaidInSpanish() {
    let banners = NotificationDelivery(style: .banners, soundOn: true)
    #expect(NotificationPermission.allowed(banners).deliveryText(bundle: b, locale: l) == "Banners · sonido activado")
    #expect(NotificationPermission.allowed(.init(style: .alerts, soundOn: false)).deliveryText(bundle: b, locale: l) == "Alertas · sonido desactivado")
    #expect(NotificationPermission.allowed(.init(style: .none, soundOn: true)).deliveryText(bundle: b, locale: l) == "Las notificaciones están en Ninguna en Ajustes del Sistema, así que no se muestra nada")
    #expect(NotificationPermission.notAsked.answer.text(bundle: b, locale: l) == "Aún no se pide")
    #expect(NotificationPermission.noBundle.answer.text(bundle: b, locale: l) == "Solo disponible desde Carrier.app")
    #expect(NotificationPermission.denied.testAdvice(bundle: b, locale: l) == "Las notificaciones de Carrier están desactivadas en Ajustes del Sistema.")
    #expect(NotificationPermission.allowed(.init(style: .none, soundOn: false)).testAdvice(bundle: b, locale: l) == "Las notificaciones de Carrier están en Ninguna en Ajustes del Sistema.")
    #expect(NotificationPermission.allowed(banners).testAdvice(bundle: b, locale: l) == nil)
    #expect(ReminderInterval.allCases.map { $0.title(bundle: b, locale: l) } == ["Nunca", "Después de 15 minutos", "Después de una hora"])
    #expect(ReminderInterval.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) } == ["Never", "After 15 minutes", "After an hour"])
}

@Test func aShortcutRowSaysItsKeysItsDefaultAndWhatFlagsItInSpanish() {
    let combo = KeyCombo(key: "k", modifiers: .command)
    let plain = shortcutRowText(command: .newSession, combo: combo, clash: nil, refused: nil, recording: false, bundle: b, locale: l)
    #expect(plain.keys == "⌘K" && plain.value == "⌘K" && plain.warning == nil)
    #expect(plain.detail == "Predeterminado: \(ShortcutCommand.newSession.defaultCombo!.text)" && plain.defaultButton == "Predeterminado")
    #expect(plain.label == "Atajo de Nueva sesión" && plain.backToDefault == "Volver al predeterminado de Nueva sesión")
    let waiting = shortcutRowText(command: .newSession, combo: nil, clash: nil, refused: nil, recording: true, bundle: b, locale: l)
    #expect(waiting.keys == "Presiona las teclas…" && waiting.value == "Ninguno")
    #expect(shortcutRowText(command: .newSession, combo: nil, clash: nil, refused: nil, recording: false, bundle: b, locale: l).keys == "Ninguno")
    #expect(shortcutRowText(command: .sessions, combo: combo, clash: .search, refused: nil, recording: false, bundle: b, locale: l).warning == "También lo usa Buscar en la barra lateral")
    #expect(shortcutRowText(command: .sessions, combo: combo, clash: .search, refused: combo, recording: false, bundle: b, locale: l).warning == "⌘K está reservado para editar o para macOS. Usa otras teclas")
}

@Test func aShortcutRowSaysTheSameEnglishAsBefore() {
    let combo = KeyCombo(key: "k", modifiers: .command)
    let row = shortcutRowText(command: .newSession, combo: combo, clash: .search, refused: nil, recording: false, bundle: english.bundle, locale: english.locale)
    #expect(row.keys == "⌘K" && row.warning == "Also used by Search the sidebar" && row.defaultButton == "Default")
    #expect(row.detail == "Default: \(ShortcutCommand.newSession.defaultCombo!.text)" && row.label == "Shortcut for New session" && row.backToDefault == "Back to the default for New session")
    #expect(shortcutRowText(command: .newSession, combo: nil, clash: nil, refused: nil, recording: true, bundle: english.bundle, locale: english.locale).keys == "Press the keys…")
    #expect(shortcutRowText(command: .newSession, combo: nil, clash: nil, refused: nil, recording: false, bundle: english.bundle, locale: english.locale).value == "None")
    #expect(shortcutRowText(command: .sessions, combo: combo, clash: nil, refused: combo, recording: false, bundle: english.bundle, locale: english.locale).warning == "⌘K is reserved for editing or macOS. Use other keys")
}

@Test func theWordsTheChoicesOfThePreferencesGiveAreSpanish() {
    #expect(WorkIn.allCases.map { $0.title(bundle: b, locale: l) } == ["La carpeta base", "Un worktree nuevo"])
    #expect(ColorSchemeChoice.allCases.map { $0.title(bundle: b, locale: l) } == ["Sistema", "Claro", "Oscuro"])
    #expect(Density.allCases.map { $0.title(bundle: b, locale: l) } == ["Compacta", "Cómoda"])
    #expect(ChatLineSpacing.allCases.map { $0.title(bundle: b, locale: l) } == ["Ajustado", "Normal", "Holgado"])
    #expect(MessageSpacing.allCases.map { $0.title(bundle: b, locale: l) } == ["Compacto", "Cómodo", "Amplio"])
    #expect(MessageWidth.allCases.map { $0.title(bundle: b, locale: l) } == ["Angosto", "Medio", "Ancho", "Ultra ancho", "El más ancho"])
    #expect([Copy.choiceSurfaceGlass(bundle: b, locale: l), Copy.choiceSurfaceFlat(bundle: b, locale: l)] == ["Vidrio", "Plano"])
    #expect(MessageTimes.allCases.map { $0.title(bundle: b, locale: l) } == ["Nunca", "Al pasar el cursor", "Siempre"])
    #expect(ToolOutputMode.allCases.map { $0.title(bundle: b, locale: l) } == ["Oculto", "Contraído", "Expandido"])
    #expect(DiffStyle.allCases.map { $0.title(bundle: b, locale: l) } == ["Unificado", "Dividido"])
    #expect(OutputLength.allCases.map { $0.title(bundle: b, locale: l) } == ["20 líneas", "50 líneas", "100 líneas"])
}

@Test func theWordsTheChoicesOfThePreferencesGiveSayTheSameEnglishAsBefore() {
    let e = english
    #expect(WorkIn.allCases.map { $0.title(bundle: e.bundle, locale: e.locale) } == ["The base folder", "A new worktree"])
    #expect(ColorSchemeChoice.allCases.map { $0.title(bundle: e.bundle, locale: e.locale) } == ["System", "Light", "Dark"])
    #expect(Density.allCases.map { $0.title(bundle: e.bundle, locale: e.locale) } == ["Compact", "Comfortable"])
    #expect(ChatLineSpacing.allCases.map { $0.title(bundle: e.bundle, locale: e.locale) } == ["Tight", "Normal", "Loose"])
    #expect(MessageSpacing.allCases.map { $0.title(bundle: e.bundle, locale: e.locale) } == ["Compact", "Comfortable", "Spacious"])
    #expect(MessageWidth.allCases.map { $0.title(bundle: e.bundle, locale: e.locale) } == ["Narrow", "Medium", "Wide", "Ultra wide", "Widest"])
    #expect([Copy.choiceSurfaceGlass(bundle: e.bundle, locale: e.locale), Copy.choiceSurfaceFlat(bundle: e.bundle, locale: e.locale)] == ["Glass", "Flat"])
    #expect(MessageTimes.allCases.map { $0.title(bundle: e.bundle, locale: e.locale) } == ["Never", "On hover", "Always"])
    #expect(ToolOutputMode.allCases.map { $0.title(bundle: e.bundle, locale: e.locale) } == ["Hidden", "Collapsed", "Expanded"])
    #expect(DiffStyle.allCases.map { $0.title(bundle: e.bundle, locale: e.locale) } == ["Unified", "Split"])
    #expect(OutputLength.allCases.map { $0.title(bundle: e.bundle, locale: e.locale) } == ["20 lines", "50 lines", "100 lines"])
}

@Test func theWindowSaysItsWordsInSpanish() {
    #expect(Copy.settingsWindowTitle(bundle: b, locale: l) == "Ajustes" && Copy.settingsSearchPrompt(bundle: b, locale: l) == "Buscar ajustes")
    #expect(Copy.settingsBack(bundle: b, locale: l) == "Atrás" && Copy.settingsForward(bundle: b, locale: l) == "Adelante")
    #expect(Copy.settingsPageActions(bundle: b, locale: l) == "Acciones de la página" && Copy.settingsResetMenu(name: "Terminal", bundle: b, locale: l) == "Restablecer «Terminal» a sus valores por defecto…" && Copy.settingsResetAllMenu(name: "Terminal", bundle: b, locale: l) == "Restablecer todo Terminal a sus valores por defecto…")
    #expect(Copy.settingsResetTitle(page: "Apariencia", bundle: b, locale: l) == "¿Restablecer Apariencia?")
    #expect(Copy.settingsResetCancel(bundle: b, locale: l) == "Cancelar" && Copy.settingsResetConfirm(bundle: b, locale: l) == "Restablecer")
    #expect(Copy.settingsResetMessage(name: "Colores", bundle: b, locale: l) == "Todos los ajustes de «Colores» vuelven a su valor por defecto. Esto no se puede deshacer.")
    #expect(Copy.settingsCopy(bundle: b, locale: l) == "Copiar")
}

@Test func theWindowSaysTheSameEnglishAsBefore() {
    let e = english
    #expect(Copy.settingsWindowTitle(bundle: e.bundle, locale: e.locale) == "Settings" && Copy.settingsSearchPrompt(bundle: e.bundle, locale: e.locale) == "Search settings")
    #expect(Copy.settingsResetTitle(page: "Appearance", bundle: e.bundle, locale: e.locale) == "Reset Appearance?")
    #expect(Copy.settingsResetMessage(name: "Colors", bundle: e.bundle, locale: e.locale) == "Every setting in “Colors” goes back to its default. This can’t be undone.")
    #expect(Copy.settingsResetMenu(name: "Terminal", bundle: e.bundle, locale: e.locale) == "Reset “Terminal” to defaults…" && Copy.settingsResetAllMenu(name: "Terminal", bundle: e.bundle, locale: e.locale) == "Reset all of Terminal to defaults…" && Copy.settingsPageActions(bundle: e.bundle, locale: e.locale) == "Page actions")
    #expect(SettingsPage.allCases.map { $0.title(bundle: e.bundle, locale: e.locale) } == [
        "Server", "Remote Hosts", "Providers", "Sessions", "Projects", "Watching", "Roles", "Identities", "Behavior",
        "General", "Appearance", "Notifications", "Keybindings", "Dictation", "Keep awake", "Chat", "Sidebar", "Terminal", "Permissions", "About",
    ])
}

@Test func theNoteOfAWatchedRepoIsSpanish() throws {
    let state = ConnectionState.running(try decodeSnapshot(Data(contentsOf: testPaths().fixtures.appendingPathComponent("snapshot.json"))))
    #expect(settingsNote(state: state, canReload: true, outcome: nil, bundle: b, locale: l) == "Fleet toma este repositorio en su próxima comprobación")
    #expect(settingsNote(state: state, canReload: false, outcome: .nobody, repo: "a/b", bundle: b, locale: l) == "Fleet lee a/b cuando arranca")
    #expect(settingsNote(state: state, canReload: true, outcome: .refused(.words("x")), bundle: b, locale: l) == "Sin usar: Fleet conservó su configuración anterior")
    #expect(settingsNote(state: state, canReload: true, outcome: .noAnswer, repo: "a/b", bundle: b, locale: l) == "Fleet no respondió: puede que no haya aplicado a/b")
    #expect(settingsNote(state: .stopped, canReload: true, outcome: nil, bundle: b, locale: l) == "Fleet está detenido. Lee este repositorio cuando arranca.")
    #expect(skillsFooter(state: .stopped, bundle: b, locale: l) == "Fleet está detenido. Un cambio se usa cuando arranque.")
    #expect(skillsFooter(state: state, bundle: b, locale: l) == "Un cambio se aplica a los epics que empiecen desde ahora.")
}

@Test func thePullRequestARunPublishedIsSaidInSpanish() {
    #expect(publishedNote("created 946 (main)", bundle: b, locale: l) == PublishedNote(verb: "Creado", number: 946, identifier: "946", branch: "main"))
    #expect(["pushed 1", "updated 1", "published 1", "merged 1", "closed 1"].compactMap { publishedNote($0, bundle: b, locale: l)?.verb } == ["Enviado a", "Actualizado", "Publicado", "Fusionado", "Cerrado"])
    #expect(publishedNote("deleted 5 (main)", bundle: b, locale: l) == nil)
}

@Test func whatVoiceOverReadsForTheLogIsSpanish() {
    #expect(spokenDuration(725, bundle: b, locale: l) == "725 milisegundos" && spokenDuration(1, bundle: b, locale: l) == "1 milisegundo")
    #expect(spokenDuration(2000, bundle: b, locale: l) == "2 segundos" && spokenDuration(1000, bundle: b, locale: l) == "1 segundo")
    // a fraction is written with the language's own separator
    #expect(spokenDuration(5240, bundle: b, locale: l) == "5,2 segundos")
    #expect(spokenDuration(125_000, bundle: b, locale: l) == "2 minutos 5 segundos" && spokenDuration(59_990, bundle: b, locale: l) == "1 minuto")
    #expect(spokenDuration(3_780_000, bundle: b, locale: l) == "1 hora 3 minutos")
    var call = ToolCall(start: ChatEvent(id: 1, at: 1000, kind: "tool_start", callId: "c", tool: "Skill", arg: "solve:ship"))
    call.status = .failed
    call.endedAt = 1725
    #expect(callAccessibilityLabel(call, bundle: b, locale: l) == "solve:ship, falló, 725 milisegundos")
    call.status = .ok
    #expect(callAccessibilityLabel(call, bundle: b, locale: l) == "solve:ship, correcta, 725 milisegundos")
    call.status = .running
    #expect(callAccessibilityLabel(call, bundle: b, locale: l) == "solve:ship, en ejecución")
    let done = resultCard(SessionResult(outcome: "completed", summary: "s", verification: .init(ci: "passed", evidence: "e"), reason: nil), bundle: b, locale: l)!
    #expect(resultAccessibilityLabel(done, open: true, bundle: b, locale: l).hasSuffix(", CI correcta, abierto"))
    #expect(resultAccessibilityLabel(done, open: false, bundle: b, locale: l).hasSuffix(", CI correcta, cerrado"))
}
