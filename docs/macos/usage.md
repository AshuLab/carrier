# Usage

The Usage page: the live quotas of each provider and the history of what was used.

## Quotas

The Usage icon button (at the right end of the foot, Settings at the left) selects `Selection.usage`: `Carrier/Features/Usage/UsageView.swift` shows what `UsageStore` (`CarrierCore/Usage/UsageStore.swift`) got from the sessions service's `usage` request. The page is This Mac's: it reads the usage of This Mac's connection (`HostConnections.shared.thisMac.usage`, and `AppUsage.refresher` keeps it current), whichever host the app is looking at, and the page does not say it is another host's because it is not.
Each host connection keeps a `UsageStore` of its own (`HostConnection.usage`), asked of that host's sessions service.
The context button of a session reads the one of its session's host, not this page's, so the same account name on two hosts shows two sets of numbers ([chat](chat.md#context-and-limits-beside-the-microphone)).
Making the page itself show the usage of a chosen host is not built.
Sign in and Check again on the page are This Mac's too.
The live quotas are one `SettingsTabCard` list with a row each for Claude, Codex, Antigravity and Local Servers (a provider with no quota has none): `usageProviders` (`CarrierCore/Usage/UsagePage.swift`) decides every row from the quotas and a clock, and the view only draws it.
A row has the 16 pt `StatusMark`, the provider's status words, the pooled `5h` and `Weekly` meters (4 px track, clamped to [0, 1]; the use that the earliest reset gives back is drawn hatched after the solid part, `meterShape`), a `Stale` badge when the numbers are the last known ones behind a rate limit, the earliest reset still ahead (`Resets in 2h 14m`, kept current by a one-minute timeline) and a chevron.
The chevron opens the drawer with every account: Claude's `5h`/`Weekly`, model-scoped windows, extra usage spend and limit, `Sign in` (the Providers page's Terminal script) for a signed-out account (the probe never refreshes a token: an expired login is `signed_out`) and `Check again`; Codex's limits (every `rateLimitsByLimitId` entry), plan, credits and reset credits; Antigravity's three pools with their own resets and `AI credits: Unavailable via native CLI`; Local Servers' LM Studio and Ollama readiness, loaded models and `$0 local compute`.
A click on the rest of a provider's row toggles `providerFilter` (`UsageStore.toggleFilter`) and asks again; the list keeps showing the quotas of every provider (`UsageStore.quotas`) while the host narrows the history.
`UsageRefresher` (`CarrierCore/Usage/UsageRefresher.swift`) holds the five refresh triggers: the page appearing, the app becoming active while it is open, `Check again` (`refresh: true`, skipping the host's one-minute cache), a usage-limit stop (`usageLimitEntered`: an epic entering `needsHumanKind == "usage_limit"` in `PanelModel.state`, or a chat turn whose new error row says a quota ran out, `ConversationModel.onQuotaError`; both ask with `refresh: true`), and a 60 s timer that runs only between `appear` and `disappear`.

## Consumption

Under the quotas is the consumption (`Carrier/Features/Usage/UsageConsumptionView.swift`, `ConsumptionSection`; `CarrierCore/Usage/UsageConsumption.swift` decides every number and word): the filter strip first (a `Cost ($)` / `Tokens` switch that only changes what is drawn, `24h` / `7d` / `14d` / `30d` / `90d` (`24h` asks the host for `days: 1`: the last 24 hours, one bar an hour from 23 hours ago to the hour running now, labelled in the Mac's hour style, with the date under the hour in the tooltip, no weekend bands, and "Hourly" in the chart's title; the others are a bar a day), a Source pop-up, a removable `FilterChip` for the provider chosen in the quota list above, and a search of models and workspaces asked 350 ms after the last key; each of the others asks the host again through `UsageStore.load`), then eight cards (`usageFigures`, drawn by `StatisticsCards`: the same cards as Dictation's statistics, two rows of four, the first one tinted) and, in the order of the page, where the tokens go, the daily chart, the records and the two tables.
The page opens on Tokens, and the switch picks which eight cards: with Tokens, Total Tokens (input + cache read + cache write + output, reasoning being part of output), Fresh Input (input and cache written), Cache Hit Rate (the part of the input read from the cache), Output Tokens, Tokens per Turn, Reasoning (its share of the output), Top Model (by tokens, with its share) and Turns; with Cost, Est. API Cost (with a line in orange while models are unpriced because their cost is missing and not zero), Cost per Day (the range's days, or 24 hours), Cost per Turn, Cost per 1M Tokens, Cache Hit Rate, Run Locally (the share of the tokens that local models ran), Top Model (by cost) and Turns.
Nothing compares with the period before: the host answers for one range.
Where the tokens go (`usageTokenMix`) is one stacked bar of Fresh input, Cache read, Cache write and Output, with each one's amount and share under it and Reasoning told beside them as part of the output; it is always in tokens.
The records (`usageRecords`, the same cards again) are the busiest and the costliest day (hour, in the last 24 hours), the workspace that spent the most (its sources added together) and the longest run of days (hours) in a row with use; with nothing used they say Nothing yet.
The daily chart is native SwiftUI Charts stacked by provider in the order Claude, Codex, Antigravity, Local (`usageBars` from the `providers` split the host gives each day).
Hovering a day shows its breakdown and a click keeps it until a second click (`usageTooltip`: each provider that ran that day with its share in the metric, and the total).
A period or a filter with no turns draws an empty state instead, `Nothing matches these filters` with a Clear filters button while a filter is on (`UsageStore.hasActiveFilters`, `clearFilters`) or `No usage in the last N days`.
`By model` (`usageModelRows`) shows `in · cache · out` (cache being read plus write), `$0.00 · Local` for local compute and an orange `Unpriced · Map` button for a model the price table does not know; a model the person priced (`overridden` in the host's reply) shows a `Custom` badge that opens the same sheet.
`By workspace & source` (`usageWorkspaceRows`) groups by repository or folder and `Epic` / `Chat` / `External`.
The Map sheet offers `$0.00 local`, a catalog model (`catalogModels`), custom `$/1M` rates (input and output required, cached read and cache write optional, each finite, from 0 to 10 000) and `Clear` for a model already priced; `UsageOverrideDraft.check` validates before `usageOverride` is called and says which field is wrong, the sheet keeps what was typed when the host refuses, and a save asks `usage` again so the cost follows.
`CarrierCore/Usage/UsageModels.swift` holds the tolerant `Codable` mirror of the reply and the `usageOverride` request; `SessionsHost.usage` and `usageOverride` ask the host.
Under `--fixture` the host answers `apple/Tests/Fixtures/chat-usage.json`.

## In the conversation

The meters of `5h`, `Weekly` and `Monthly` of the Providers page (`AccountUsageMeters`, `UsageMeterLine`) are also what the ring beside the message box's microphone opens to ([sessions](chat.md#context-and-limits-beside-the-microphone)), so a limit reads the same everywhere.

## Words

The words of the whole area are copy keys (`usage*` in `design/copy/`): the page, the consumption section, the Map sheet, the context button and the sentences `UsagePage`, `UsageConsumption` and `ContextRing` build from data.
A function that says words takes `bundle` and `locale` (`usageProviders`, `usageKpis`, `usageModelRows`, `usageWorkspaceRows`, the totals, `usageTooltip`, `UsageOverrideDraft.check`, `contextRingWords`, `contextLimitsWords`, `UsageStore.override`), and a property that said words is a method (`QuotaKind.title`).
Numbers and money follow the locale they are given (`usageCount`, `usageGrouped`, `usageMoney`); the day labels and weekday names of the chart (`Nov 7`, `Saturday`) are still English and wait for the step that makes dates follow the person's locale.
What a view draws by is never a word: `UsageLine.ready` (a server's green dot), `UsageKpi.warns` (the orange footnote), `UsageWorkspaceRow.sourceKind` (the symbol) and `UsageTooltipLine.providerId` (the color) carry what used to be read back from the English text.
The text of a quota that Node sent comes with its code and is said by `Copy.text`; one with no code is the host's own English.
`UsageSpanishTests` renders each of these in Spanish, with every plural and select; `macos/scripts/check-structure.sh` fails on a literal passed to `Text`, `Label`, `Button`, `.help`, `.accessibilityLabel` or a `title:` in the files of the area (its `COPY_AREAS`).
