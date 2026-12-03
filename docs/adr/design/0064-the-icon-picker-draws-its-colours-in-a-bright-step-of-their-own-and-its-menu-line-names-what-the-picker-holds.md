# 0064 - The icon picker draws its colours in a bright step of their own, and its menu line names what the picker holds

- Status: accepted
- Date: 2026-12-03

## Context

The Terminal list's Change Icon… popover (`ProjectIconPopover`, opened by `TerminalIconPicker`) offers eight colours and 24 marks, and the Projects page uses the same popover.
Its colour circles and the fill of its mark cells were drawn in `projectColor`, the eight muted hues made for the tile of a project, where white initials must stay readable.
Over the popover's own surface those hues were dim, the circles hardly stood out from each other and the cells had little contrast.
A hue already has a second step, `projectColorText`, a darker one in light and a lighter one in dark for a name or a glyph over its own tint.
It is no use for a circle: in light it is the dark brown of a name, not a colour a person picks.
The menu line that opens the popover said Change Icon…, but the popover also changes the colour, so the line named half of what it did.
In a terminal that is in a group the popover has no colours, because the terminal wears its group's.

## Decision

A hue has three steps, each for one use, all in `design/tokens.json`.
`projectColor` is the tile, under white initials.
`projectColorText` is a name or a glyph over the hue's own tint.
`projectColorSwatch` (new, a light and a dark value) is the bright step the colour pickers show: the circles and the fill of the mark cells, at 30 %.
`ProjectColor.swatch` reads it, and the picker, and the group's colour square on its Auto cell, use it.
The dark value is the bright one; the light value is the same hue deepened until it keeps 3:1 over the popover's lightest surface, since a pale circle is lost on a pale popover.
The tile, the group's header tint and every text step do not change.

The line that opens the popover says what the popover holds.
Change Icon & Color… (Cambiar icono y color…) is for a loose terminal and for a group.
A terminal in a group keeps Change Icon…, because its popover has no colours.
The line is chosen in `terminalMenu`, from the terminal's group, the same fact the popover reads to show or hide its colours (`showsColor`); they are two readings of one condition and a test pins the words, so a change to one has to change the other.
The two keys are `terminalChangeIconColor` and `terminalChangeIcon`.

The colours stay in the popover and not in the menu.

## Alternatives considered

- **Brighten `projectColor`.** One set of colours, but every project tile and group tint would change at once, and white initials would lose the contrast the palette was drawn for ([ui](../../ui.md) says they stay readable over every `projectColor`).
- **Use `projectColorText`'s dark step for the circles.** Already tokens, but the light values are dark browns, not colours to pick from.
- **One line, Change Icons and Colors…, for every terminal.** Simple, but it promises colours a terminal in a group does not have.
- **Colours inside the context menu.** A second place to pick a colour, next to a popover that already holds them together with the marks; the menu is the native one, where a row of swatches does not fit, and each colour would need its own entry and copy.
- **A swatch step only for the Terminal list.** The Projects page shows the same popover, so it would draw two looks of one piece.

## Consequences

- The Projects page's picker is brighter too; the tiles of its list are not.
- A swatch is not the colour of the tile or the header it chooses, only the same hue brighter, so the circle and the result are close and not equal.
- A ninth hue, or a change of one, touches three token groups; `ThemeTests` pins `projectColor` to its hue and `ProjectColorTextTests` the text step, and `ProjectColorSwatchTests` the swatch: its hue, 3:1 over the popover in both appearances (the lightest and darkest surfaces it shows, assumed and not measured) and a mark's 3:1 over its cell.
- The menu line depends on the terminal's group; a new place that opens the picker for a terminal takes its words from `terminalMenu` and does not write its own.
