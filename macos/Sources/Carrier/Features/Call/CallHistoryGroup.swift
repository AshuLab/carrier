import CarrierCore
import CarrierUI
import SwiftUI

func callsSummary(_ count: Int) -> String { count == 0 ? Copy.callsNoneYet() : Copy.callsCount(count: count) }

/// The History screen of the Calls page: how long a call is kept, which is a setting of this Mac's server, and every call it has, by day. A call opens in its window.
struct CallHistoryGroup: View {
    var log = CallController.shared.log
    private let host = HostConnections.shared.thisMac.client.launching(config: .app)
    /// Nil until the server says it.
    @State private var kept: SessionAge?
    @State private var problem: String?
    @State private var query = ""
    @State private var limit = dictationHistoryPage

    private var days: Int { if case .days(let days) = kept { days } else { 0 } }
    /// The usual ones, and the one the file has when somebody wrote another.
    private var choices: [DictationAudioLimit] { dictationAudioLimits.contains { $0.days == days } ? dictationAudioLimits : [DictationAudioLimit(days: days)] + dictationAudioLimits }

    var body: some View {
        SettingsGroup(id: "call-history", title: "") {
            SettingsTabRow(id: "delete-calls-after", title: Copy.callsDeleteAfter(), detail: Copy.callsDeleteAfterDetail(), first: true, problem: problem) {
                if kept != nil {
                    ChoicePopUp(label: Copy.callsDeleteAfter(), options: choices.map { (value: $0.days, title: $0.title()) }, selection: Binding(get: { days }, set: { save($0 == 0 ? .never : .days($0)) }))
                }
            }
        }
        .task { await load() }
        if log.isEmpty {
            // nothing is said until the server has told its sessions
            if HostConnections.shared.thisMac.sessions != nil { SettingsGroup(title: "") { EmptyStateView(icon: .call, title: Copy.callsNoneYet(), line: Copy.callsNoneYetLine()).frame(minHeight: 220) } }
        } else {
            SettingsGroup(title: "") {
                TextField("", text: $query, prompt: Text(Copy.callsSearch())).accessibilityLabel(Copy.callsSearch()).settingsField(icon: .search)
                    .padding(.vertical, Tokens.Space.s4)
            }
            let found = callDays(log, matching: query)
            if found.isEmpty {
                SettingsGroup(title: "") { EmptyStateView(icon: .search, title: Copy.dictationNothingMatches(), line: Copy.callsNoMatchLine()).frame(minHeight: 220) }
            }
            let shown = callDays(Array(found.flatMap(\.calls).prefix(limit)), matching: "")
            ForEach(shown, id: \.day) { day, calls in
                SettingsGroup(title: dictationDayTitle(day, now: Date())) {
                    ForEach(calls) { CallHistoryRow(entry: $0) }
                }
            }
            let more = found.reduce(0) { $0 + $1.calls.count } - limit
            if more > 0 {
                SettingsGroup(title: "", card: false) {
                    Button(Copy.dictationShowMore(count: min(dictationHistoryPage, more))) { limit += dictationHistoryPage }.buttonStyle(CarrierButtonStyle()).frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func load() async {
        do { (kept, problem) = (try await host.sessionsSettings().callAge, nil) } catch { (kept, problem) = (nil, Self.words(error, Copy.sessionsSettingsUnreadable(error: error.localizedDescription))) }
    }

    private func save(_ age: SessionAge) {
        kept = age
        Task {
            do {
                _ = try await host.editSessionsSettings(.callAge(age))
                problem = nil
            } catch {
                let words = Self.words(error, Copy.sessionsSettingsSaveFailed(error: error.localizedDescription))
                await load()
                problem = words
            }
        }
    }

    private static func words(_ error: Error, _ other: String) -> String {
        if case ControlError.remote(let refusal) = error { return refusal.shown() }
        return other
    }
}

private struct CallHistoryRow: View {
    let entry: CallEntry
    private let call = CallController.shared
    @State private var hovered = false
    @State private var confirmingDelete = false
    @State private var refusal: String?
    @FocusState private var trashFocused: Bool

    private var key: SessionKey { SessionKey(host: HostConnections.shared.thisMac.id, id: entry.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
            HStack(alignment: .top, spacing: Tokens.Space.s10) {
                Button { CallWindowController.shared.show(key) } label: {
                    HStack(alignment: .top, spacing: Tokens.Space.s10) {
                        Text(entry.started.formatted(date: .omitted, time: .shortened)).scaledFont(11).monospacedDigit().foregroundStyle(.secondary).frame(width: 64, alignment: .leading)
                        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
                            Text(entry.said ?? entry.answered ?? Copy.callsNothingSaid()).lineLimit(2).foregroundStyle(entry.said == nil ? .secondary : .primary)
                            Text([call.isOn(key) ? Copy.callsNow() : entry.duration, entry.agent].compactMap(\.self).joined(separator: " · ")).scaledFont(11.5).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint(Copy.callsSeeHint())
                // quiet until the pointer is on the row; still there for the keyboard and VoiceOver
                IconButton(icon: .trash, name: Copy.callsDeleteOne(), enabled: call.isOn(key) == false) { confirmingDelete = true }.focused($trashFocused).opacity(hovered || trashFocused || confirmingDelete ? 1 : 0)
            }
            if let refusal { ProblemNotice(text: refusal) }
        }
        .padding(.vertical, Tokens.Space.s10)
        .onHover { hovered = $0 }
        .confirmationDialog(Copy.callsDeleteTitle(), isPresented: $confirmingDelete) {
            Button(Copy.dictationDelete(), role: .destructive) { Task { await delete() } }
        } message: {
            Text(Copy.callsDeleteMessage())
        }
    }

    private func delete() async {
        refusal = await WindowController.shared.model.actions.delete(key)
        guard refusal == nil else { return }
        CallWindowController.shared.leave(key)
        call.forget(key)
    }
}
