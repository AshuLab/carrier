# 0061 - The terminal sidebar keeps its own state in a file beside the terminal layout

- Status: accepted
- Date: 2026-12-01

## Context

The sidebar list of standalone terminals is about to hold what the terminal layout never had: groups, which terminal is in which group and in what order, pins, names, colours, icons (some of them uploaded images) and group templates.
The terminal layout is `terminals.json` (`PersistedTerminalWorkspace`, schema 1), which holds owners, tabs, split trees and working directories.
The code has no migration for it: a file whose `schemaVersion` is not the current one is read as an empty registry and the app stops writing to it (`TerminalRegistry(restoring:)`, `TerminalHost`), so an app that does not know a newer schema shows no terminals at all.
A key added under schema 1 would be dropped silently by the next save of an older app.

## Decision

We keep the sidebar's state in `<Carrier folder>/app/state/terminal-sidebar.json`, a file of its own with its own schema version, written the way `terminals.json` is (atomic, `0600`, a corrupt file moved aside), and the uploaded icons in `<Carrier folder>/app/terminal-icons/` under random names.
`terminals.json` stays at schema 1 and does not learn about any of it.
The sidebar state refers to terminals by the id of their owner and is reconciled against the terminals that exist every time it is read, so a terminal that is gone leaves nothing behind, a group whose terminals are all gone stays (it is the person's), and the pruned state is not written back while `terminals.json` is blocked from writing.

## Alternatives considered

Bump `terminals.json` to schema 2 with a migration: one file and one write, but an older Carrier that meets schema 2 shows no terminals and never saves, so a downgrade costs the person the whole view of their terminals for a sidebar detail; and the migration would be the first one the code has.
Optional keys under schema 1: no bump, but an older app decodes without them and writes the file back without them, losing the groups on a downgrade and giving no sign of it.
`@AppStorage` strings like the sessions' pins: no file to manage, but a pin string has no order, is never pruned, and cannot hold groups, templates or an image.

## Consequences

A downgrade loses only the sidebar's organisation and never a terminal.
Two files describe one list, so the order a person sees comes from the sidebar file and the one the registry keeps (first terminal after a close, the Terminal home, the menu-bar group) has to be read through the same function, or they disagree.
Writing is split in two places, each with its own debounce and failure; a failure of the sidebar file is logged and shown as plain, ungrouped terminals, never as a missing terminal.
