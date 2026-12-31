import CarrierCore
import CarrierUI
import SwiftUI

/// The hosts with Fleet: how it goes on each one, to pause it, resume it or ask them all to look at GitHub now.
struct FleetHostsSheet: View {
    let fleet: HostsFleet
    /// The hosts something was asked of and that have not answered.
    @State private var asking: Set<String> = []
    @State private var checking = false
    /// What was done or could not be, for the toast.
    @State private var told: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let rows = fleet.rows
        NavigationStack {
            ThemedList {
                Section {
                    ForEach(rows) { row($0) }
                } footer: {
                    Text(rows.count > 1 ? Copy.phoneFleetHostsSeveral() : Copy.phoneFleetHostsOne()).scaledFont(13)
                }
                Section {
                    Button { Task { await checkNow() } } label: {
                        HStack(spacing: Tokens.Space.s12) {
                            if checking { ProgressView().controlSize(.small) } else { Glyph(.refresh, size: 18) }
                            Text(Copy.phoneFleetCheckNow()).scaledFont(15)
                        }
                    }
                    .disabled(checking || rows.contains { $0.command != nil } == false)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(Copy.phoneFleetHosts())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(Copy.chatClose()) } }
            .failureToast($told)
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ row: FleetHostRow) -> some View {
        let line = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.s8)) : AnyLayout(HStackLayout(spacing: Tokens.Space.s12))
        return line {
            HStack(spacing: Tokens.Space.s12) {
                HostGlyph(icon: row.host.icon, size: 18).foregroundStyle(.secondary).frame(width: 22).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(row.host.name).scaledFont(15, weight: .medium)
                    Text(row.line).scaledFont(13).foregroundStyle(row.attention ? AnyShapeStyle(Color.attention) : AnyShapeStyle(.secondary)).fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            if typeSize.isAccessibilitySize == false { Spacer(minLength: Tokens.Space.s8) }
            if let command = row.command {
                let word = command == .pause ? Copy.lifecycleIntakePause() : Copy.lifecycleIntakeResume()
                Button(word) { Task { await ask(command, of: row.id) } }
                    .buttonStyle(.carrier(size: .large)).disabled(asking.contains(row.id))
                    .accessibilityLabel("\(word), \(row.host.name)")
            }
        }
        .padding(.vertical, Tokens.Space.s2)
    }

    private func ask(_ command: Command, of id: String) async {
        guard let host = fleet.host(id) else { return }
        asking.insert(id)
        if let failure = await host.send(command) { told = failure }
        asking.remove(id)
    }

    private func checkNow() async {
        checking = true
        let missed = await fleet.checkNow()
        told = missed.isEmpty ? Copy.phoneFleetChecked() : Copy.phoneFleetFailed(name: missed.formatted())
        checking = false
    }
}
