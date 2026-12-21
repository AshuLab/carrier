import CarrierCore
import CarrierUI
import SwiftUI

/// Step 2: the phone, Tailscale and the host, and how to get the host's code, from its desktop app or from a terminal.
struct ConnectScreen: View {
    let servers: PhoneServers
    @State private var terminal = false
    @State private var tailscale = true
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                LinkDiagram(on: tailscale)
                pill.padding(.top, Tokens.Space.s6)
                OnboardingHeading(title: Copy.phoneConnectTitle(), lead: Copy.phoneConnectLead()).padding(.top, 18).rise(1)
                Picker(selection: $terminal) {
                    Text(Copy.phoneConnectDesktop()).tag(false)
                    Text(Copy.phoneConnectTerminal()).tag(true)
                } label: {
                    EmptyView()
                }
                .pickerStyle(.segmented)
                .padding(.top, Tokens.Space.s24)
                .rise(2)
                steps.padding(.top, Tokens.Space.s12).rise(3)
                if terminal {
                    Text(Copy.phoneTerminalNoBrew()).scaledFont(13).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.top, Tokens.Space.s8)
                }
            }
            .onboardingColumn()
            .padding(.bottom, Tokens.Space.s8)
        }
        .scrollBounceBehavior(.basedOnSize)
        // Tailscale is turned on in its own app, and the VPN takes a moment: looked at while this is on screen. It never blocks Scan code, since the look is a guess from the network's interfaces.
        .task(id: phase) {
            while Task.isCancelled == false {
                tailscale = Tailscale.isOn(fixture: servers.fixtureMode)
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Whether Tailscale is on; off, it opens Tailscale.
    @ViewBuilder private var pill: some View {
        let label = HStack(spacing: Tokens.Space.s8) {
            Circle().frame(width: 7, height: 7).accessibilityHidden(true)
            Text(tailscale ? Copy.phoneTailscaleOn() : Copy.phoneTailscaleOff()).scaledFont(13, weight: .semibold)
        }
        .foregroundStyle(tailscale ? Color.green : Color.orange)
        .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s6)
        .background(Capsule().fill((tailscale ? Color.green : Color.orange).opacity(0.16)))
        if tailscale {
            label.accessibilityElement(children: .combine)
        } else {
            Button { Tailscale.open(orElse: openURL) } label: { label.frame(minHeight: 44).contentShape(.rect) }.buttonStyle(.plain)
        }
    }

    private var steps: some View {
        VStack(spacing: 0) {
            if terminal {
                step(1, Copy.phoneTerminalInstall(), Copy.phoneTerminalInstallLine(), command: "brew install ashulab/tap/carrier")
                divider
                step(2, Copy.phoneTerminalStart(), Copy.phoneTerminalStartLine(), command: "carrier server --listen tailscale")
                divider
                step(3, Copy.phoneTerminalCode(), Copy.phoneTerminalCodeLine(), command: "carrier server status")
            } else {
                step(1, Copy.phoneDesktopOpen(), Copy.phoneDesktopOpenLine())
                divider
                step(2, Copy.phoneDesktopAllow(), Copy.phoneDesktopAllowLine())
                divider
                step(3, Copy.phoneDesktopScan(), Copy.phoneDesktopScanLine())
            }
        }
        .onboardingCard()
    }

    private var divider: some View { Divider().padding(.leading, 52) }

    private func step(_ number: Int, _ title: String, _ line: String, command: String? = nil) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            Text(number, format: .number).scaledFont(13, weight: .semibold).frame(minWidth: 24, minHeight: 24).background(Circle().fill(Color.primary.opacity(0.12)))
            VStack(alignment: .leading, spacing: 0) {
                Text(title).scaledFont(15, weight: .semibold)
                Text(line).scaledFont(13).foregroundStyle(.secondary)
                if let command { CommandLineText(command: command) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let command { CopyButton(command: command).buttonStyle(.borderless) }
        }
        .padding(.leading, Tokens.Space.s16).padding(.trailing, command == nil ? Tokens.Space.s16 : Tokens.Space.s4).padding(.vertical, Tokens.Space.s10)
        .frame(minHeight: 56)
    }
}

/// A command in the code font, on one line at the usual text sizes.
private struct CommandLineText: View {
    let command: String
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        Text(command).codeFont(13).kerning(-0.35).lineLimit(dynamicType.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.8)
    }
}

/// The phone and the host, with Tailscale between them: traffic runs while it is on, and the line is faint and still while it is not.
private struct LinkDiagram: View {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Space.s6) {
            node(Copy.phoneConnectPhone()) { Image(systemName: "iphone").font(.system(size: 30, weight: .light)) }
            wire.frame(height: 70)
            node(Copy.phoneConnectHost()) { Glyph(.server, size: 30) }
        }
    }

    private func node<Icon: View>(_ title: String, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(spacing: Tokens.Space.s8) {
            icon()
                .frame(width: 70, height: 70)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.primary.opacity(0.08)))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
                .accessibilityHidden(true)
            Text(title).scaledFont(13).foregroundStyle(.secondary).lineLimit(1).fixedSize()
        }
        .frame(width: 70)
    }

    private var wire: some View {
        TimelineView(.animation(paused: on == false || reduceMotion)) { timeline in
            Canvas { context, size in
                var line = Path()
                line.move(to: CGPoint(x: 0, y: size.height / 2))
                line.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                context.stroke(line, with: .color(.primary.opacity(on ? 0.3 : 0.12)), style: StrokeStyle(lineWidth: 2, dash: [5, 5]))
                guard on, reduceMotion == false else { return }
                for packet in 0..<3 {
                    let phase = ((timeline.date.timeIntervalSinceReferenceDate - Double(packet) * 0.6) / 1.8).truncatingRemainder(dividingBy: 1)
                    var dot = context
                    dot.opacity = min(1, min(phase, 1 - phase) / 0.15)
                    dot.addFilter(.shadow(color: .blue, radius: 5))
                    dot.fill(Path(ellipseIn: CGRect(x: phase * (size.width - 8), y: size.height / 2 - 4, width: 8, height: 8)), with: .color(.blue))
                }
            }
        }
        .overlay { TailscaleMark().frame(width: 42, height: 42).background(Circle().fill(Color(.systemBackground))).overlay(Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 0.5)) }
        .accessibilityHidden(true)
    }
}

/// Tailscale's nine dots, five of them lit.
private struct TailscaleMark: View {
    var body: some View {
        Grid(horizontalSpacing: 2.4, verticalSpacing: 2.4) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<3, id: \.self) { column in
                        Circle().frame(width: 4.8, height: 4.8).opacity(row == 1 || (row == 2 && column == 1) ? 1 : 0.3)
                    }
                }
            }
        }
    }
}

/// The host wants a token: where it comes from, and a field for it.
struct TokenScreen: View {
    @Bindable var model: ServerEntryModel

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Glyph(.lock, size: 30).foregroundStyle(.orange)
                    .frame(width: 70, height: 70).background(Circle().fill(Color.orange.opacity(0.16)))
                    .padding(.top, Tokens.Space.s12)
                    .accessibilityHidden(true)
                OnboardingHeading(title: Copy.phoneTokenNeededTitle(), lead: Copy.phoneTokenNeededLead()).padding(.top, 66).rise(1)
                run.padding(.top, Tokens.Space.s24).rise(2)
                field.padding(.top, Tokens.Space.s12).rise(3)
                if case .needsToken(true) = model.problem {
                    Text(Copy.phoneTokenWrong()).scaledFont(13).foregroundStyle(.orange).multilineTextAlignment(.center).padding(.top, Tokens.Space.s8)
                }
            }
            .onboardingColumn()
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    private var run: some View {
        HStack(spacing: Tokens.Space.s12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Copy.phoneTokenRun()).scaledFont(15, weight: .semibold)
                CommandLineText(command: "carrier server status")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            CopyButton(command: "carrier server status").buttonStyle(.borderless)
        }
        .padding(.leading, Tokens.Space.s16).padding(.trailing, Tokens.Space.s4).padding(.vertical, Tokens.Space.s10)
        .onboardingCard()
    }

    private var field: some View {
        HStack(spacing: Tokens.Space.s12) {
            Text(Copy.phoneTokenLabel()).scaledFont(15, weight: .semibold).accessibilityHidden(true)
            SecureField(Copy.phoneTokenPlaceholder(), text: $model.token)
                .codeFont(15).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.go)
                .onSubmit { Task { await model.add() } }
            PasteButton(payloadType: String.self) { strings in
                guard let text = strings.first else { return }
                Task { @MainActor in model.token = text.trimmingCharacters(in: .whitespacesAndNewlines) }
            }
            .labelStyle(.titleOnly).buttonBorderShape(.capsule)
        }
        .padding(.leading, Tokens.Space.s16).padding(.trailing, Tokens.Space.s12)
        .frame(minHeight: 56)
        .onboardingCard()
    }
}

/// Nothing answered at the address: what to look at, over the line that is cut.
struct NothingAnsweredScreen: View {
    let address: String
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                LinkDiagram(on: false)
                OnboardingHeading(title: Copy.phoneNothingAnsweredTitle(), lead: Copy.phoneNothingAnsweredLead()).padding(.top, 52).rise(1)
                Text(address).codeFont(13).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.top, Tokens.Space.s8).rise(2)
                Button { Tailscale.open(orElse: openURL) } label: {
                    HStack(spacing: Tokens.Space.s12) {
                        TailscaleMark().frame(width: 24).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(Copy.phoneOpenTailscale()).scaledFont(15, weight: .semibold)
                            Text(Copy.phoneTailscaleCheckLine()).scaledFont(13).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s10)
                    .frame(minHeight: 56)
                    .onboardingCard()
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.top, Tokens.Space.s24)
                .rise(3)
            }
            .onboardingColumn()
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}
