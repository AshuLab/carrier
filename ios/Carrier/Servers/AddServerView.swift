import CarrierCore
import CarrierUI
import SwiftUI

/// The Add server button of the Remote Hosts tab: the onboarding's server step (`ServerStep`) as a full view of its own, with the main button under it. A server already added (the same id) is updated, not added twice, and the view closes either way.
struct AddServerView: View {
    let servers: PhoneServers
    @Environment(\.dismiss) private var dismiss
    @State private var model = ServerEntryModel()
    @State private var scanning = false

    var body: some View {
        NavigationStack {
            ServerStep(model: model, servers: servers, heading: false, scan: startScan)
                .safeAreaInset(edge: .bottom, spacing: 0) { addButton }
                .themedWindowBackground()
                .navigationTitle(Copy.phoneAddServer())
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { dismiss() } label: { Glyph(.close, size: 16) }.accessibilityLabel(Copy.phoneServersClose())
                    }
                }
        }
        .fullScreenCover(isPresented: $scanning) {
            ScannerScreen(found: { text in
                scanning = false
                Task { await model.scanned(text) }
            }, close: { scanning = false })
        }
        .sensoryFeedback(.success, trigger: model.added?.id)
        .sensoryFeedback(.error, trigger: model.outcomes) { _, _ in model.problem != nil }
        .onChange(of: model.succeeded) { _, now in if now { dismiss() } }
    }

    private var addButton: some View {
        Button { Task { await model.add() } } label: {
            HStack(spacing: Tokens.Space.s8) {
                if model.checking { ProgressView().controlSize(.small) }
                Text(model.checking ? Copy.phoneChecking() : Copy.phoneAddServer()).scaledFont(17, weight: .semibold).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 30)
        }
        .buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.large)
        .disabled(model.canAdd == false)
        .frame(maxWidth: 420)
        .padding(.horizontal, Tokens.Space.s24).padding(.top, Tokens.Space.s12).padding(.bottom, Tokens.Space.s12)
        .frame(maxWidth: .infinity)
    }

    /// Scan code: the camera is asked for now, and a refusal leaves the typing with a line that says so.
    private func startScan() {
        Task {
            model.scanProblem = await ScanAccess.check()
            scanning = model.scanProblem == nil
        }
    }
}
