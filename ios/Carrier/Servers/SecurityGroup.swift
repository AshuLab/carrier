import CarrierCore
import CarrierUI
import SwiftUI

/// The Servers view's Security group: Require Face ID and how long the app may be away before it asks.
/// Turning it off asks for Face ID first; with no passcode on the iPhone it says so, because then the app cannot lock.
struct SecurityGroup: View {
    @Environment(AppLock.self) private var lock
    @AppStorage(Preference.lockRequire.name) private var required = Preference.lockRequire.defaultValue
    @AppStorage(Preference.lockDelay.name) private var delay = Preference.lockDelay.defaultValue

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { required }, set: turn)) { row(.shieldCheck, Copy.phoneLockRequire()) }
            Picker(selection: $delay) {
                ForEach(LockDelay.allCases, id: \.self) { Text($0.title()).tag($0) }
            } label: {
                row(.timer, Copy.phoneLockAfter())
            }
            .pickerStyle(.menu)
            .disabled(required == false)
        } header: {
            Label(Copy.phoneSecurityTitle(), icon: .lock, size: 12)
        } footer: {
            if lock.canAsk {
                Text(Copy.phoneLockAfterNote())
            } else {
                Text(Copy.phoneLockNoPasscode()).foregroundStyle(.orange)
            }
        }
        .listRowBackground(ServersView.card)
        .onAppear { lock.refreshAvailability() }
    }

    private func row(_ icon: AppIcon, _ title: String) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            OnboardingTile { Glyph(icon, size: 18) }
            Text(title).scaledFont(17)
        }
    }

    private func turn(_ on: Bool) {
        guard on == false else { return required = true }
        Task { if await lock.confirmTurnOff() { required = false } }
    }
}
