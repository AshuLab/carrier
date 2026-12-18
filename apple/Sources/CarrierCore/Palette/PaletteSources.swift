// The groups of rows the palette lists, one line each: a new group is a new source in a file of its own and a line here.
// `.gitattributes` merges this file by keeping the lines both sides added, and `order` (not the place in this list) puts a group in the list.
public let paletteSources: [PaletteSource] = [
    viewsSource,
    newSessionSource,
    openActionsSource,
    settingsSource,
    thingsSource,
    carrierAppSource,
    newTerminalSource,
]
