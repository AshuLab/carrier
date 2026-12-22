import CarrierCore
import CarrierUI
import SwiftUI

/// By model: the name, how its tokens split (`1.2M in · 12M cache · 380K out`), its cost with Local told, and an orange `Unpriced` for a model with no price: read only here, the price form is the Mac's.
struct UsageModelsSection: View {
    let snapshot: UsageSnapshot

    var body: some View {
        let rows = usageModelRows(snapshot)
        Section {
            ForEach(rows) { row in
                UsageRow(title: row.model, line: row.detail) {
                    if let cost = row.cost { Text(cost).scaledFont(14, weight: .medium).monospacedDigit() }
                    if row.unpriced { Badge(Copy.phoneUsageUnpriced(), tone: .warning, icon: .warningFilled) }
                    else if row.overridden { Badge(Copy.usageCustom(), tone: .neutral, icon: .pencil) }
                }
            }
            if rows.isEmpty == false {
                let total = usageModelTotal(snapshot)
                UsageRow(title: total.model, line: total.detail, bold: true) { Text(total.cost ?? "").scaledFont(14, weight: .semibold).monospacedDigit() }
            }
        } header: {
            UsageHeader(Copy.usageByModel())
        }
    }
}

/// By workspace and source: the workspaces that spent the most tokens, one row for each source it ran as, with the Mac's total under them.
struct UsageWorkspacesSection: View {
    let snapshot: UsageSnapshot

    var body: some View {
        let rows = usageWorkspaceRows(snapshot)
        Section {
            ForEach(rows) { row in
                UsageRow(title: row.name, line: "\(row.source) · \(row.detail)") { Text(row.cost).scaledFont(14, weight: .medium).monospacedDigit() }
            }
            if rows.isEmpty == false {
                let total = usageWorkspaceTotal(snapshot)
                UsageRow(title: total.name, line: total.detail, bold: true) { Text(total.cost).scaledFont(14, weight: .semibold).monospacedDigit() }
            }
        } header: {
            UsageHeader(Copy.usageByWorkspace())
        }
    }
}

/// A row of a table: a name over a line of detail, and at the end the cost (or what stands in for it).
private struct UsageRow<Trailing: View>: View {
    let title: String
    let line: String
    var bold = false
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: Tokens.Space.s12) {
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(title).scaledFont(15, weight: bold ? .semibold : .medium).lineLimit(bold ? 3 : 1).truncationMode(.middle)
                Text(line).scaledFont(12).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: Tokens.Space.s8)
            trailing
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}
