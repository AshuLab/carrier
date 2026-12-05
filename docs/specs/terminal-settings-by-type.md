# Settings › Terminal by type

Status: implemented (unreleased)

Part of epic [#1696](https://github.com/AshuLab/carrier/issues/1696) (Carrier's own terminal replaces Ghostty in the app), [its spec](carrier-terminal-replaces-ghostty.md).
The design source is the final prototype, [`terminal-settings-by-type.html`](../research/macos-app-design/explorations/terminal-settings-by-type.html): one self-contained page whose script holds the screens, the rows and the previews this spec lists.

## Problem

Settings › Terminal is one endless scroll: 16 groups and about 156 rows, 66 of them the same slider, and the Command line is four groups under one title.
The epic's own slices gave the page about sixty look sliders, so what a person wants is somewhere in the scroll and nothing says where.
The only preview is one row inside Appearance that scrolls away as soon as the person scrolls, and it reflects about 25 of the 150 `terminal.*` settings that have a row.
The owner of Carrier, who is its only known user, tunes the terminal from this page and cannot see what a setting does while he is changing it.

## Solution

The page is reorganised by type into nine screens in three families, with a home of cards, titled subsections in each screen, the everyday rows visible and the fine-tuning rows folded, and a live preview, one block of the screen's own content, on the six screens where a setting changes how the terminal looks.
It is presentation only: no `terminal.*` key is renamed or removed, none changes its default or range, and a change still applies to the open panes at once (150 keys have a row; `terminal.drawerHeight` has none, as today, because the drawer is resized by dragging).

**Home.**
Opening Settings › Terminal shows the family names (Appearance; Blocks and command line; Behavior) and, under each, its cards, one under another, each as wide as the page: a coloured icon tile, the screen's title and a one-line description that has the room to read whole.
All nine cards are the same: no card shows a picture (the thumbnails of the first design were dropped), and none is smaller than the rest.
A card shows no count of changes: the person sees what differs on entering a screen, by the ↺ of each row (and, since the footer was dropped, the screen's Reset in the toolbar's ⋯ menu).
There is no other counter anywhere: no "N settings", "N fine" or "N screens", and no "N changed" text in a screen.

**Screens.**
A card opens its screen: the title bar reads the screen's name, and Settings' own ‹ › history walks back to the home and through the screens as it does through Dictation's (there is no "‹ Terminal" button of its own).
A screen is titled subsections, each a group of rows, then a footer at the end of the scrolling content (not pinned), the same on all nine: a line saying what it does and a "Restore section" button at its right, disabled while nothing on the screen differs from its default (a hidden Blocks screen, which shows no row, keeps the footer with the button disabled).
In a subsection the everyday rows come first; the fine-tuning rows are behind a collapsed "Fine tuning" disclosure at the end of that subsection, which remembers whether it is open while the page lives.
Nothing in a screen says how many rows there are or how many are fine.

**Rows and restoring.**
A row whose value differs from its default shows a restore icon (↺, icon only) right next to the text of its title; pressing it returns the setting to its default.
For a colour, and for a setting that follows another (the theme, Appearance, Translucent windows), the default is following, so ↺ stores nothing.
There is no coloured dot, no "changed" text, no "follows the theme" or "same as Appearance" text on a row that has a slider or a colour.
A colour follows the theme until the person picks one and then it is its own, as today (the same two `ColorDisc` pieces as the rows have now); many colours are laid out as a grid, and the 16 ANSI colours are one row, an 8x2 grid of swatches, with one ↺ for all sixteen, a small marker on each swatch that was changed, and an icon-only ↺ in the popover of a single colour.
A slider that follows another setting while unset (Opacity follows Translucent windows) shows the inherited value in its normal readout with no ↺ and no "same as" text; moving it makes the value its own, and then ↺ takes it back.
A pop-up keeps its real option "Same as Appearance" (Font family, Ligatures and the size, which is a pop-up of whole points in the app today).
The Settings page draws no pointer-over effect and no tooltip: only pressed, keyboard focus, selected and disabled.

**The preview** is on Style and theme, Colors, Text, Cursor, Blocks and Command line, as an ordinary block of the screen's scrolling content under a "Preview" heading: it is not pinned, does not stay while the rows scroll and cannot be hidden.
Where it goes depends on the screen: on Style and theme after Theme and Style and before Window and margins; on Text between Font and Line height and styles; on Colors, Cursor, Blocks and Command line at the bottom, just above the "Restore section" footer, which is the last thing of every screen. (The owner placed Style and theme, Colors, Text and Cursor; Blocks and Command line were left open and follow Colors and Cursor.)
It has a fixed height per screen (and, on Command line, per mode), so changing a value never moves the rows.
It is drawn in the container a real terminal pane has in the main window (the rounded card with the pane's glass or the theme's own colour and a fine edge), so it looks like a terminal and not like a picture.
Moving or changing any control redraws the preview at once; it reads the value the row shows (the inherited one, while a row follows another setting).
The preview has no control of its own: no switch, slider or choice. The preview is in the same container as a real pane, as wide as the cards of the screen, and draws no backdrop of its own: below 100 % Opacity the glass of that container shows, as in a pane.
The preview has no highlight pulse, callout, "before → after" chip, helper text or pointer effect.
Changing or focusing a control (never pointing at it) makes the preview show what that control edits, by itself: the page keeps the one row last changed or focused on the screen and draws the preview in the state that row needs (the table below says which): the mode of Command line (Lists for the rows of the lists and Tab completion, Search for the find bar's, Line for the rest) and the states of Blocks (pointer over a block), Cursor (a window without focus) and Command line (a running command, an empty list, the completion list). Any other row, and leaving the screen, gives the plain state, so a preview is never left on something an earlier row needed.
Rows that do not change the look (a history size, the bell, the shell) simply have no preview and no tag or label that says so.
Input and panes, Alerts and safety and Shell and new terminals are rows only.

**Classic and no shell integration.**
Blocks and Command line exist only in the Carrier style and where the shell has Carrier's hooks.
While the style is Classic, or Shell integration is off, those two screens are hidden, not dimmed: their home cards say "Only in the Carrier style" (or "Needs shell integration") under the row, with a button "Switch to Carrier style" (and "Turn on shell integration", one button per cause, both when both hold) that sets the setting; the screen itself shows only that notice with the same button(s), and Blocks has no preview then, and its Restore section footer stays with the button disabled.
The search does not list their rows while they are hidden, and ends its list with a line that says some results are hidden and the same button(s).
The find bar subsection of Command line is the exception, because ⌘F works in both styles, and this is as the prototype does it: the Command line card stays and also says that ⌘F stays available, the screen shows the notice and below it only the find bar subsection (its rows, its Fine tuning and the link row to Colors), the preview shows only the Search mode, "Restore section" restores only the rows that are visible, and the search lists the find bar's rows.
Everything hidden keeps its values and comes back when the person switches.

**Search.**
Every row has an identifier and an entry in the settings index in its new screen; the subsections and the screens are entries too.
A result opens its screen scrolled to the row and, when the row is in a Fine tuning, opens it; the result's group line says it is fine tuning.
`Sidebar list` leaves Settings › Terminal for the Sidebar page, where it keeps only `terminal.listSize` (List size), with the same key and the same words, and is found there. Its other row, `terminal.groupStyle` (Group color), only tints the groups of the Terminal list and the Terminal home, so it is a row of Style and theme › Theme (a restorable row like the rest, restored by that screen's "Restore section" and the Terminal page's Reset, found by search under Style and theme) with the same key and the same words; it shows no tag and changes nothing in the pinned preview, which draws no sidebar.

**The preview engine** is in the terminal package, so a preview cannot drift from the terminal.
It draws the same `TerminalConfiguration` that the app maps for real panes with the package's own renderer and views over a static fake transcript: blocks (a success, a failure with its exit code, one that is running, one with a pinned command and its fold tab), the command line with chips, an autosuggestion, the history and completion lists and the find bar.
It is a public, documented view fed by a configuration and a static content (no shell, no session, no input), with the simulations as parameters, and the app has a thin wrapper that maps the preferences to the configuration.
This replaces the SwiftUI mock the epic's spec kept (`TerminalPagePreview`).

### The nine screens

Keys are written without the `terminal.` prefix.
The Spanish label is the prototype's; where `design/copy/es.json` already has the row, es.json wins, and the English label is the one in `en.json`.
A subsection title, a card description and a notice are new copy: the Spanish below is the prototype's proposal.
Family A, Appearance: Style and theme (Estilo y tema), Colors (Colores), Text (Texto), Cursor (Cursor).
Family B, Blocks and command line (Bloques y línea de comandos): Blocks (Bloques), Command line (Línea de comandos).
Family C, Behavior (Comportamiento): Input and panes (Entrada y paneles), Alerts and safety (Alertas y seguridad), Shell and new terminals (Shell y terminales nuevas).
Card descriptions, Spanish as in the prototype, English to be written with it: Style and theme "Carrier o Clásico, el tema, la ventana y los márgenes"; Colors "Texto, fondo, cursor, selección, búsqueda y la paleta ANSI"; Text "Fuente, tamaño, interlineado y fuentes de respaldo"; Cursor "Forma, grosor y parpadeo del cursor"; Blocks "Separación, barras de estado, puntero y comando fijado"; Command line "Chips, sugerencias, listas y la búsqueda ⌘F"; Input and panes "Teclado, ratón, memoria y paneles"; Alerts and safety "La campana, el pegado y el portapapeles"; Shell and new terminals "Qué shell se abre, con qué entorno y al cerrar".
Card tile colours, from the prototype: #0a84ff, #bf5af2, #ff9f0a, #30d158, #ff375f, #64d2ff, #5e5ce6, #ff9f0a, #8e8e93, in the order above.

#### Style and theme (Estilo y tema): 7 everyday keys, 0 fine tuning keys

- Theme (Tema): `theme` Tema de los paneles; `groupStyle` Color de los grupos (tints the groups of the Terminal list; it is in no preview).
- Style (Estilo): `style` Estilo del terminal.
- The preview goes here, after Style and before Window and margins (see The previews).
- Window and margins (Ventana y márgenes): `opacity` Opacidad; `padding.x` Margen horizontal; `padding.y` Margen vertical.
- Legibility (Legibilidad): `minimumContrast` Contraste mínimo.

#### Colors (Colores): 26 everyday keys, 2 fine tuning keys

- Text and background (Texto y fondo): `colors.foreground` Primer plano; `colors.background` Fondo; `colors.bold` Texto en negrita; `colors.boldAsBright` Negrita como brillante.
- Cursor (Cursor): `colors.cursor` Cursor; `colors.cursorText` Texto del cursor.
- Selection (Selección): `colors.selection` Selección; `colors.selectionText` Texto seleccionado.
- Search (Búsqueda): `colors.searchMatch` Coincidencia de búsqueda; `colors.searchCurrent` Coincidencia actual de la búsqueda. Fine tuning: `colors.searchMatchTint` Intensidad del resaltado de búsqueda; `colors.searchTextContrast` Contraste del texto sobre una coincidencia.
- ANSI palette (16) (Paleta ANSI (16)): one row, the 16 colours `colors.palette.0` to `colors.palette.15` (ANSI 0 Negro to ANSI 15 Blanco brillante) as an 8x2 grid.

#### Text (Texto): 6 everyday keys, 3 fine tuning keys

- Font (Fuente): `font.family` Fuente; `font.size` Tamaño; `font.ligatures` Ligaduras; `font.thicken` Engrosar la fuente.
- Line height and styles (Interlineado y estilos): `font.lineHeight` Altura de línea. Fine tuning: `font.faintOpacity` Texto tenue; `font.underlineThickness` Grosor del subrayado; `font.strikethroughThickness` Grosor del tachado.
- Fallback fonts (Fuentes de respaldo): `font.fallbacks` Fuentes a probar.

#### Cursor (Cursor): 3 everyday keys, 2 fine tuning keys

- Shape (Forma): `cursor.style` Estilo del cursor. Fine tuning: `cursor.thickness` Grosor del cursor; `cursor.unfocusedStroke` Contorno del cursor sin foco.
- Blinking (Parpadeo): `cursor.blink` Cursor parpadeante; `cursor.blinkInterval` Intervalo de parpadeo.

#### Blocks (Bloques): 21 everyday keys, 17 fine tuning keys

- Spacing and dividers (Separación y divisores): `blocks.spacing` Espaciado; `blocks.showDividers` Divisores. Fine tuning: `blocks.dividerOpacity` Opacidad del divisor; `blocks.dividerThickness` Grosor del divisor.
- Block header (Encabezado del bloque): `blocks.showDuration` Mostrar duración. Fine tuning: `blocks.headerFontStep` Tamaño del texto del encabezado; `blocks.headerGap` Separación del encabezado; `blocks.headerOpacity` Opacidad del encabezado.
- Status bars (Barras de estado): `blocks.statusBars.succeeded` Barra de estado en bloques exitosos; `blocks.statusBars.failed` Barra de estado en bloques fallidos; `blocks.statusBars.running` Barra de estado en bloques en ejecución; `blocks.colors.succeeded` Color de la barra de éxito; `blocks.colors.failed` Color de la barra de fallo; `blocks.colors.running` Color de la barra en ejecución; `blocks.statusBarWidth` Ancho de la barra de estado. Fine tuning: `blocks.statusBarGap` Separación de la barra de estado; `blocks.statusBarInset` Margen de la barra de estado.
- Failed block (Bloque con error): `blocks.tintFailures` Teñir fallos. Fine tuning: `blocks.failureTintOpacity` Tinte del bloque fallido.
- Pointer over a block (Al pasar el puntero): `blocks.hover.color` Color de relleno al pasar el puntero; `blocks.hover.tint` Intensidad del hover; `blocks.hover.border` Borde al pasar el puntero. Fine tuning: `blocks.hover.borderDarkening` Oscuridad del borde del hover; `blocks.hover.margin` Margen al pasar el puntero; `blocks.hover.cornerRadius` Radio de las esquinas al pasar el puntero.
- Pinned and folded command (Comando fijado y plegado): `blocks.pinCommand` Comando fijado. Fine tuning: `blocks.pinnedInset` Margen del comando fijado; `blocks.foldedTabWidth` Ancho de la pestaña plegada; `blocks.foldedTabHeight` Alto de la pestaña plegada; `blocks.foldedTabCornerRadius` Radio de esquina de la pestaña plegada; `blocks.foldedTabBorderWidth` Borde de la pestaña plegada; `blocks.chevronWidth` Flecha de la pestaña plegada.
- Bar and actions (Barra y acciones): `blocks.showBar` Barra en los bloques; `blocks.actions.copyCommand` Copiar comando; `blocks.actions.copyOutput` Copiar salida; `blocks.actions.selectOutput` Seleccionar salida; `blocks.actions.runAgain` Ejecutar de nuevo; `blocks.runningRevealDelay` Demora de ejecución.

#### Command line (Línea de comandos): 15 everyday keys, 27 fine tuning keys

- Content (Contenido): `input.chips` Chips de contexto; `input.autosuggestions` Autosugerencias; `input.completions` Completado con Tab; `input.showStop` Botón Detener; `input.historySize` Tamaño del historial.
- Size (Tamaño): `input.editorMaxLines` Altura de la línea de comandos.
- Chips (Chips): `input.chipWeight` Grosor del texto de los chips; `input.chipCornerRadius` Esquinas del chip. Fine tuning: `input.chipGap` Separación de los chips; `input.chipIconGap` Separación del ícono del chip; `input.chipFontStep` Tamaño del texto de los chips; `input.chipPaddingX` Margen lateral del chip; `input.chipPaddingY` Margen vertical del chip; `input.chipBackgroundOpacity` Relleno del chip; `input.chipBorderOpacity` Borde del chip; `input.chipDimmedOpacity` Opacidad del chip callado.
- Suggestions and busy line (Sugerencias y línea ocupada): `input.suggestionOpacity` Opacidad de la sugerencia; `input.inactiveOpacity` Opacidad de la línea de comandos ocupada.
- History and completion lists (Listas de historial y completado): `input.menuRows` Filas de la lista; `input.historyMenuMatches` Coincidencias del historial; `input.completionLimit` Completados listados; `input.historyFileMaxBytes` Historial leído del archivo. Fine tuning: `input.menuRowExtra` Altura de las filas de la lista; `input.menuRowGap` Separación del pie de la lista; `input.menuRowCornerRadius` Esquinas de las filas de la lista; `input.menuPaddingX` Margen lateral de la lista; `input.menuIconGap` Separación del ícono de la lista; `input.menuIconWidth` Ancho del ícono de la lista; `input.menuIconOpacity` Opacidad del ícono de la lista; `input.menuIconFontStep` Tamaño del ícono de la lista; `input.menuTextOpacity` Opacidad de las filas de la lista; `input.menuEmptyOpacity` Opacidad del mensaje de lista vacía; `input.menuFooterOpacity` Opacidad del pie de la lista; `input.menuFooterFontStep` Tamaño del pie de la lista.
- Find bar (⌘F) (Barra de búsqueda (⌘F)): `find.material` Material de la barra de búsqueda. Fine tuning: `find.padding` Margen interno de la barra de búsqueda; `find.cornerRadius` Esquinas de la barra de búsqueda; `find.margin` Margen externo de la barra de búsqueda; `find.spacing` Separación de la barra de búsqueda; `find.fieldMinWidth` Ancho mínimo del campo de búsqueda; `find.fieldMaxWidth` Ancho máximo del campo de búsqueda; `find.countMinWidth` Ancho del contador de coincidencias.

#### Input and panes (Entrada y paneles): 8 everyday keys, 0 fine tuning keys

- Keyboard and mouse (Teclado y ratón): `input.optionAsAlt` Option como Alt; `input.copyOnSelect` Copiar al seleccionar; `input.programsUseMouse` Dejar que los programas usen el mouse; `input.wordSeparators` Separadores de palabra; `input.scrollSpeed` Velocidad de desplazamiento.
- Memory (Memoria): `scrollback.limit` Límite del historial.
- Panes (Paneles): `panes.dimInactive` Atenuar los paneles inactivos; `panes.focusFollowsMouse` El foco sigue al ratón.

#### Alerts and safety (Alertas y seguridad): 6 everyday keys, 1 fine tuning keys

- Bell (Campana): `behavior.bell` Campana; `behavior.bellFlashOpacity` Intensidad del destello de campana; `behavior.bellFlashDuration` Duración del destello de campana. Fine tuning: `behavior.bellMinInterval` Intervalo de campana.
- Safety (Seguridad): `behavior.confirmUnsafePaste` Confirmar pegado inseguro; `behavior.clipboardWrite` Programas que escriben en el portapapeles; `behavior.secureKeyboardEntry` Entrada de teclado segura.

#### Shell and new terminals (Shell y terminales nuevas): 6 everyday keys, 0 fine tuning keys

- Shell (Shell): `shell.path` Shell; `shell.integration` Integración con el shell.
- When a terminal opens (Al abrir una terminal): `shell.startFolder` Carpeta de inicio; `shell.environment` Variables de entorno, una NOMBRE=valor por línea; `shell.unsetEnvironment` Variables eliminadas, un nombre o PREFIJO* por línea.
- On closing (Al cerrar): `confirmCloseRunningProcess` Confirmar antes de cerrar comandos en ejecución.

Rows that are not a plain control, as the app draws them today and keeps drawing them: `theme` is the gallery of themes; `font.family`, `font.size` and `font.ligatures` are pop-ups with "Same as Appearance"; `font.fallbacks` and `input.chips` are ordered lists; `shell.environment` and `shell.unsetEnvironment` are text areas; the colours are the two-disc colour row.
The Command line screen's find bar subsection also has one link row, "Colors of matches", that opens the Colors screen, because the match colours live in Colors › Search.
Totals: 150 keys on the nine screens, 98 everyday and 52 fine tuning; the 16 palette keys are one row.

### The previews

Heights are the prototype's, in points, and the owner looks at them in `--fixture` and may ask to move them.

- Style and theme: 216 high, or 160 when the style is Classic (Carrier: a block or two over the command line with chips and an autosuggestion, a cursor; Classic: the shell's own prompt in a plain grid with bold, warning and error colours).
  No backdrop of its own: below 100 % Opacity the container's glass shows, as in a pane; no control.
  It reads theme, contrast, padding and opacity, and the Opacity preview uses the value the row shows (the prototype's 60 % sample is only its own value).
- Colors: 168 high. Foreground, bold, bold-as-bright, selection, search matches (the current one apart), the cursor and a strip of the 16 ANSI colours as 8x2. No simulation.
- Text: 188 high. A prompt with an icon glyph, bold, faint, underline, strikethrough, italic, ligature pairs (`!=`, `=>`, `>=`, `->`), the icon glyphs of a Nerd Font through the first fallback, CJK and box drawing. No simulation.
- Cursor: 112 high. A prompt line with the cursor in the pane and the same cursor magnified beside it. State: a window without focus (the hollow cursor), drawn while the last row changed or focused is `cursor.unfocusedStroke`.
- Blocks: 272 high. Four blocks: one that succeeded, one that failed (with its exit code and duration), one running, one long one with its pinned command and its fold tab. State: the pointer over a block, drawn while the last row changed or focused is one of `blocks.hover.*`, `blocks.showBar` or `blocks.actions.*`.
- Command line: three modes, each with its own fixed height.
  - Line, 172 high: output above, the context chips, a multi-line editor with its autosuggestion and the Stop button. State: a running command (chips dimmed, editor inactive, Stop shown), drawn while the last row changed or focused is `input.showStop`, `input.chipDimmedOpacity` or `input.inactiveOpacity`. It is the mode of every row of Content, Size, Chips and Suggestions and busy line.
  - Lists, 240 high: the history list (Ctrl+R) or the completion list (Tab), over a one-line editor. The other rows of the lists draw the history; `input.completions` and `input.completionLimit` draw the completion list, and `input.menuEmptyOpacity` draws the empty message. It is the mode of every row of History and completion lists and of `input.completions`.
  - Search, 160 high: a pane with highlighted matches and the ⌘F find bar. It is 640 points wide. It is the mode of the find bar subsection's rows, and the only mode while the Command line screen is hidden.
- The rows whose setting never shows in a preview (`blocks.runningRevealDelay`, `input.historySize`, `input.historyFileMaxBytes`, and Style and theme's `terminal.groupStyle`, which tints the Terminal list) have no tag and change nothing there.
- A setting that only shows in a state (`cursor.thickness` in a bar or underline cursor, `blocks.hover.borderDarkening` with a border) stays enabled, and the preview draws what the package draws.

## Scope

1. Opening Settings › Terminal shows the home: three families and nine cards, one under another and as wide as the page, with a title and a one-line description each (the thumbnails the first design gave six of them were dropped).
2. A card shows no "N changes" pill or count: inside a screen, a row that differs shows its ↺ and the "Restore section" footer is enabled.
3. A card opens its screen, and ‹ › of Settings go back to the home and walk through the screens.
4. A screen has titled subsections, its everyday rows visible, and each subsection's fine-tuning rows behind a collapsed "Fine tuning" disclosure; the nine screens hold exactly the rows of the table, each key once.
5. A row that differs from its default has ↺ next to its title, which returns it to its default (to following, for a colour or a "same as" setting).
6. Each screen ends with a "Restore section" footer, always there, its button disabled while nothing differs (a hidden Blocks screen, which shows no row, has it disabled).
7. The ANSI palette is one row of 16 swatches in an 8x2 grid, with one ↺ for all, a marker on each changed swatch and a ↺ in a single colour's popover.
8. A slider that follows another setting while unset (Opacity) shows the inherited value and has no ↺ and no "same as" text; moving it makes it its own; pop-ups keep "Same as Appearance".
9. The Settings page draws no pointer-over effect and no tooltip, no counts, no dot and no "changed" text.
10. The six screens have a preview of fixed height, an ordinary block of the screen's content (not pinned, not collapsible), in the place the previews section says, drawn in the container of a real pane.
11. A change to any control redraws the preview at once, from the same configuration the panes get and with the value the row shows.
12. No preview has a control. Changing or focusing a control (never pointing) shows in the preview the mode and the states that the row needs, and any other row or leaving the screen gives the plain state, except that the few controls the docs name (the chips list, the chip weight and find bar material pop-ups, the colour pair) tell the page of a change only.
13. Input and panes, Alerts and safety, and Shell and new terminals have no preview and no tag about it.
14. While the style is Classic or Shell integration is off, Blocks and Command line are hidden with a notice and a button that fixes the cause, on their cards and in their screens, and the search says that results are hidden and offers the button.
15. The find bar subsection stays reachable while those screens are hidden (to be confirmed by the owner).
16. The settings search finds every row, subsection and screen, opens the screen scrolled to the row and opens Fine tuning when the row is in it.
17. Sidebar list is on the Sidebar page with only List size, with its key and words unchanged; Group color is a row of Style and theme › Theme, with its key and words unchanged.
18. The previews are drawn by a public, documented view of the terminal package from the same `TerminalConfiguration` and a static fake transcript, with tests of its pure layout.
19. Every new word (screens, subsections, descriptions, notices, buttons) is a copy key in English and Spanish, and the docs, the Pieces gallery and `docs/ui.md` say what is true.
20. No preference key, default, range or live-apply behaviour changes, and the page's own Reset still restores what it restored (minus List size, plus nothing: Group color stays in it).

## Decisions

**Presentation only.**
The `terminal.*` keys, their types, defaults and ranges stay as they are, a change applies live as today, and the toolbar's Reset of the page keeps restoring the Terminal page's keys, now without `terminal.listSize`, whose `page` in `design/preferences.json` becomes `sidebar` (regenerated with `pnpm design`); `terminal.groupStyle` keeps `terminal`.

**One table.**
A pure table (screens, subsections, rows by identifier, key(s), fine or not) is what the screen views, the settings index, the hidden rule, the "Restore section" button and the tests read, as `TerminalLookSettings.rows` already is for the sliders, so they cannot disagree.
No new ADR: this is presentation inside [0064](../adr/app/0064-the-embedded-terminal-is-carriers-own-on-libghostty-vt-and-ghostty-is-removed.md).

**Reuse.**
`SettingsGroup`, `SettingsTabRow`, `NavigationRow`, `SettingsPlace` and `SettingsTitle`, `ColorDisc`, `TerminalSliderRow` and `TerminalLookRows`, `SegmentedChoice` and `ChoicePopUp` are reused, and a screen is a `SettingsPlace` of the Terminal page, as Dictation's are.
No `.inspector` in a `NavigationSplitView`, and no file over 400 lines under `macos/Sources`.
The new pieces, each documented in `docs/ui.md` in the slice that adds it and drawn in the Pieces session of `--fixture`, are the section card (the home's), the section screen scaffold, the Fine tuning disclosure, the title-side restore icon and the notice with a button.

**Native feel.**
The pieces the Terminal screens use draw no pointer-over state and no tooltip there, through one setting of the page's environment, so the other Settings pages keep theirs.
The word of the decision, "the Settings page", is read as this page.

**Restore.**
A row is modified when its stored value differs from the default; for a colour, a "same as" pop-up or an inherited slider the default is no stored value.
Restoring removes the stored value (or writes the default), applies live, and for the ANSI row restores the 16 keys at once.
The "Restore section" button is enabled when any key of the rows the screen shows is modified, hidden or fine ones and each of the 16 palette keys included; a hidden screen's card shows its notice.

**Visibility.**
A pure rule takes the style and Shell integration and says which screens and rows are hidden and why (one cause, the other, or both); the find bar's rows are always visible, the search reads the same rule, and the buttons write `terminal.style` and `terminal.shell.integration`.
This is the one point the owner did not answer: that the find bar stays reachable in Classic, and the exact way (the notice, then only that subsection, and the Search-only preview).
It is to be confirmed by the owner; changing it later is the rule's one case and one view.

**Design notes where the prototype and the app differ.**
Font size stays a pop-up of whole points with "Same as Appearance (N pt)", the control the app has; the prototype draws a slider, and the preview reads the size the row shows either way.
The colour rows keep today's pair of `ColorDisc`s; the prototype draws one swatch; the ↺ is the new way back, and the popover of an ANSI swatch is today's pair plus the icon-only ↺ (the prototype's strip of theme colours and hex field are not built).
The prototype's home draws a thumbnail of the preview on six cards and the other three smaller, side by side; the app has none of that: every card is one full-width row.
Search keeps the Settings window's own search and its result list; the prototype's in-page search is not built.
The prototype's note on Style about Sidebar list (Group color is a row of Theme in the app), its ribbon of proposed changes and its "prototype notes" box are not in the app.

**Copy.**
Spanish labels reuse `es.json` where the row exists; the families, screens, subsections, card descriptions, notices, and buttons are new English and Spanish keys in `design/copy` regenerated with `pnpm design`, and `TerminalSpanishTests` covers them.
The fake transcript is program output and stays English; the package's own views take their words as they do in a real pane.

**Testing seams**, the broadest that isolates each story:

- Stories 1, 4 and 20: a pure test over the table that every `terminal.*` preference with a row is on exactly one screen exactly once, and fails for one with no screen or two (the prototype's coverage check, in Swift); the names it allows without a row are `terminal.drawerHeight` and `terminal.listSize`, which it requires on the Sidebar page.
- Stories 16 and 19: `SettingsIndexDriftTests` (identifiers drawn against entries) and `SettingsIndexTests` for the screens, subsections and results, and `TerminalSpanishTests` for the words; `pnpm design:check` for the generated files.
- Story 20: the store and mapper tests that exist (`CarrierTerminalStoreTests`, `TerminalBehaviorMappingTests`, `TerminalLookMappingTests`, `TerminalDefaultsTests`, `TerminalConfigurationCompletenessTests`) stay green unchanged.
- Stories 11, 12 and 18: the package's `swift test` for the preview engine's pure layout (what a scene holds for a configuration and a simulation, which list rows fit its height, the find bar's width at a pane width, a changed value of each look setting changing the scene), and a mapper test that the preview's configuration equals the pane's.
- Stories 5, 6, 7, 8 and 14 and 15: the restore, the count and the visibility rules as pure functions with tests (every row kind; the four combinations of style and integration; the find rows; the restore of a hidden screen).
- Stories 2, 3, 9, 10, 13 and 17: views, checked by hand in `--fixture` (the Pieces session and the Terminal screens, Light and Dark, English and Spanish), as the earlier slices of the epic were, plus `macos/scripts/check-structure.sh`.
- Previews cannot be pixel-checked by an agent: it checks what it can through the accessibility tree and the pure tests, and the owner looks at them.

## Out of scope

Any new, renamed or removed preference, a changed default or range, and any change to what a setting does to the terminal.
A preview of a behaviour screen, and a preview drawn by a real terminal session (the epic's own exclusion).
Hover effects, tooltips, highlight pulses, callouts and counters.
Changing other Settings pages except the Sidebar page that takes the list size.
The prototype's ribbon, its notes box and its in-page search.
A new ADR, and a web front-end version of the screens.
