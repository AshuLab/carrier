# Settings: the Health page

The Health tab of [Settings](settings.md) is alone with no heading, last above the sidebar's divider.

The Health tab is This Mac's only (Settings has no host choice, [ADR 0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)).
The health of a remote host is in its View sheet in [Remote Hosts](settings-servers.md): a read-only Health section that asks that host's doctor when you press Check health and draws the same cards (`HealthSectionBody`, `setupSection`), with the fix as text.

## Health tab

Settings has a Health tab (alone with no heading, last above the sidebar's divider) that answers "is everything Carrier needs ready?".
It has three layers, each row with a mark and a line saying what is wrong and what to do.

- **This Mac**: `git` and `gh` (and whether it is signed in to GitHub).
  These are checked by the sessions service, because a session runs in the host's environment, so a tool the app finds but the host does not would pass in the app and still fail in the session.
  The agent CLIs are on the Providers page.
- **Carrier**: the `carrier` command found (and its version), the sessions service running (and whether it is older than the installed `carrier`, so it needs a restart), and the engine configured and running.
- **Engine setup**: the checks of `carrier doctor`, which This Mac's sessions service runs and the app asks for (`listDoctorChecks`), shown only when the server has an `engine.json`.
  Without it the layer says the engine's setup needs the config.
  When the server does not answer, the layer says so in words ("The sessions service is not answering").

Each check on This Mac ends in one of four states:

| State | Row says | Meaning | What the app switches off |
|-------|----------|---------|---------------------------|
| `ready` | Ready | It is installed and, where it needs one, signed in. | Nothing. |
| `missing` | Not installed | The command is not found where the sessions service runs. | A `claude` or `codex` that is missing cannot be chosen for a new session. With `gh` missing, My GitHub repositories and From a GitHub URL are off in the workspace sheet. With `git` missing, New worktree is off in the new-session draft. Each says why and points to the Health tab. |
| `signedOut` | Signed out | The command is there but has no login (`git` is never signed out). | A signed-out `claude` or `codex` cannot be chosen for a new session, and a signed-out `gh` switches off the same two GitHub rows as a missing one, each with its reason. |
| `unknown` | Could not check | The check timed out, could not start or could not be read. | Nothing: it is shown as such and never blocks. |

Only what is broken is switched off: opening a local folder keeps working without `gh`, and a session that is already open is never blocked (if its provider loses the login it fails with the provider's own message).

A failure Carrier knows how to fix has a button that opens Terminal with the command: `claude auth login`, `codex login`, `gh auth login` or `xcode-select --install`.
A missing `claude`, `codex` or `gh` has no button: its row links to the installation page.
The doctor's own fix texts are shown as text and never run.

The checks run when the app opens, when it becomes active again (for example after coming back from Terminal) and on Check again; the sessions service keeps its answer for thirty seconds, which Check again skips.
The engine's setup asks the server for the doctor's checks when the Settings window opens (once, for the mark of the Health row in the sidebar: the number of checks that failed, none when the doctor could not run), when this tab opens and on Check again, never in the background and never after a save of its own, because the doctor makes GitHub calls.
A check that could not answer is "Could not check", never a pass.
The health only reads whether a login works: no email, organisation or token is shown or kept.

### How each layer is read

The Health tab (`Carrier/Features/Health/HealthTab.swift`; its checks are cards side by side, as many as fit, and the doctor's many checks are grouped into one card each for tools, provider logins and repository access, `groupedChecks` in `CarrierCore/Health/HealthRows.swift`; the tab is `SettingsPage.health`, which `WindowShell.openHealth()` selects) answers whether everything Carrier needs is ready, in layers, each row with a mark (green ready, yellow warning, orange needs attention, grey not known) and a line.
"This Mac" is This Mac's sessions service's `health` reply (`HealthStore.latest`, `AppHealth.store`, built on This Mac's host connection whichever host the app is looking at, [ADR 0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md); the New session draft keeps a health of its own for the host it starts on): `git`, `gh` and each chat agent, as ready, not installed, signed out or could not check, each with the fix of `healthFix` (a button that opens Terminal on the command, or the installation page).
Without a reply it says, in place of the rows, that the sessions service is not running, or that the check has not answered yet or failed and Check again retries it.
"Carrier" is what only the app knows (`CarrierFacts`): `carrier` found and its version (`carrier --version`, the one that decides on replacing the host), the sessions service running and whether it is older than the installed `carrier` (`hostReplacement`, so it needs a restart), and the engine not configured (no `engine.json`), configured and stopped, or running.
"Engine setup" is a third section, the checks of `carrier doctor --json` (`CarrierCore/Health/DoctorChecks.swift`): `DoctorStore` asks This Mac's sessions service for `listDoctorChecks` (the app runs no `carrier doctor` process) when the tab opens and on Check again, never in the background (the doctor makes GitHub calls and mints tokens), without waiting for it (the layer says "Running carrier doctor…" and the rest of the tab stays usable), not again while a run is in progress, and only when the server says it has an `engine.json` (`exists` of `getEngineConfig`); without one the section is a line saying the engine's setup needs the config and nothing is asked.
Each check is a row with its state (green ok, yellow warn, orange fail), its detail and its fix text, shown as text and never run.
The reply carries each check's `status` and no exit code, so a failed check is a reply like any other.
The host stops its doctor at 120 seconds and says so (`doctor.timedOut`), so the app waits longer than that (`doctorWait`, 135 s) and shows the host's words.
A host that does not answer, a doctor with no checks or one that stopped is one grey row, "Could not check" with the reason, never a pass.
A config the engine refuses (`doctor.configInvalid`) is shown with the host's reason, the key named, as "Carrier refuses the config".
Check again asks the host for a fresh health (`HealthMoment.refresh`) and reads the version (`carrier --version` is run each time here, never taken from what the launch remembered) and the host's socket again; the tab reads the last health the app has (it asks when the app opens and when it becomes active) and does not ask when it opens.
The reasons in the draft and the workspace sheet that point to Health (a blocked provider, `gh` or `git`) come with an "Open Health in Settings" button.

When something fails, look here first: [troubleshooting](../troubleshooting.md#start-with-the-health-tab).
