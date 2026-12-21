import CarrierCore
import CarrierUI
import SwiftUI

/// How this iPhone reaches a host: only what the phone knows of it. A long press copies a value.
struct HostNetworkPage: View {
    let connection: HostConnection
    let checks: ServerChecks

    var body: some View {
        List {
            if case .remote(let record) = connection.choice {
                Section {
                    row(Copy.phoneServerAddress(), record.url.host(percentEncoded: false) ?? "")
                    row(Copy.phoneNetworkPort(), String(record.url.port ?? 443))
                    row(Copy.phoneNetworkOver(), HostNetwork(record.url).words)
                    row(Copy.phoneNetworkAnswersIn(), checks.millis[connection.id].map { Copy.phoneNetworkMs(ms: String($0)) })
                    row(Copy.phoneServerSignsIn(), ServerRegistry.shared.hasToken(for: record) ? Copy.phoneServerSignsInToken() : Copy.phoneServerSignsInDevice())
                    row(Copy.phoneNetworkProtocol(), protocolLevel)
                } header: {
                    Text(Copy.phoneNetworkFromPhone()).scaledFont(13).foregroundStyle(.secondary).textCase(nil)
                }
                .listRowBackground(ServersView.card)
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, Tokens.Space.s8, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .themedWindowBackground()
        .navigationTitle(Copy.phoneNetworkTitle())
        .navigationBarTitleDisplayMode(.inline)
        // asked again as the page opens, so the time is of now
        .task { await checks.look(connection) }
        .refreshable { await checks.look(connection) }
    }

    private var protocolLevel: String? {
        if case .answered(let info)? = checks.latest[connection.id] { String(info.protocolVersion) } else { nil }
    }

    private func row(_ title: String, _ value: String?) -> some View {
        LabeledContent {
            Text(value ?? "—").scaledFont(15).monospacedDigit()
        } label: {
            Text(title).scaledFont(15)
        }
        .contentShape(Rectangle())
        .contextMenu {
            if let value {
                Button { UIPasteboard.general.string = value } label: { Label(Copy.sessionMenuCopy(), systemImage: "doc.on.doc") }
            }
        }
    }
}
