import AVFoundation
import CarrierCore
import CarrierUI
import SwiftUI

/// A host's icon: the app's icon in the set the person chose, or the Carrier mark.
struct ServerGlyph: View {
    let icon: HostIcon
    var size: CGFloat = 18

    var body: some View {
        if let app = icon.appIcon {
            Glyph(app, size: size)
        } else {
            BrandMark().frame(width: size, height: size)
        }
    }
}

/// The address form, of the onboarding and of Add server: by its code or by its address. Scan code is the main way (the camera is asked for only when it is tapped); the address, a name and an icon are the other; a token is asked for when the server wants one.
/// What the last try found says so under the fields: nobody answered ("Is Tailscale on?"), another version, an address that cannot be opened.
struct ServerStep: View {
    @Bindable var model: ServerEntryModel
    let servers: PhoneServers
    /// The onboarding's step says what the step is; Add server has the title in its bar.
    var heading = true
    /// Nil in the onboarding, where the code is scanned from the foot of the screen.
    let scan: (() -> Void)?
    @FocusState private var focus: Field?
    @Environment(\.openURL) private var openURL

    private enum Anchor { case problem }
    private enum Field: Hashable { case address, name, token }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: Tokens.Space.s12) {
                if heading { OnboardingHeading(title: Copy.phoneServerTitle(), lead: Copy.phoneServerLead()).padding(.bottom, Tokens.Space.s12) }
                if let scan { scanButton(scan) }
                if let problem = model.scanProblem { scanLine(problem) }
                fields
                if let problem = model.problem { problemView(problem).id(Anchor.problem).moving(.opacity.combined(with: .scale(scale: 0.97, anchor: .top))) }
                if servers.fixtureMode, servers.script.chips.isEmpty == false { fixtureChips }
            }
            .padding(.top, heading ? Tokens.Space.s12 : Tokens.Space.s24).padding(.bottom, Tokens.Space.s16)
            .onboardingColumn()
            .smoothly(0.3, value: model.problem)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: model.asksForToken) { _, asks in if asks { focus = .token } }
        // what the last try found shows when it lands, even with the keyboard up; the token's own card is brought by focus
        .onChange(of: model.outcomes) {
            guard model.problem != nil, model.asksForToken == false else { return }
            withSmooth(0.3) { proxy.scrollTo(Anchor.problem, anchor: .bottom) }
        }
        // the scroll area ends above the step bar and the keyboard (the bar is a bottom inset), so centering the field puts it in sight; the pause lets the keyboard finish rising
        .task(id: focus) {
            guard let field = focus else { return }
            try? await Task.sleep(for: .milliseconds(350))
            withSmooth(0.3) { proxy.scrollTo(field, anchor: .center) }
        }
        }
    }

    private func scanButton(_ scan: @escaping () -> Void) -> some View {
        Button(action: scan) {
            Label { Text(Copy.phoneScanCode()).scaledFont(17, weight: .semibold) } icon: { Image(systemName: "qrcode.viewfinder").font(.system(size: 20, weight: .medium)) }
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.large)
        .disabled(model.checking)
    }

    private func scanLine(_ problem: ServerEntryModel.ScanProblem) -> some View {
        VStack(spacing: Tokens.Space.s8) {
            Text(problem == .refused ? Copy.phoneCameraRefused() : Copy.phoneScanUnavailable()).scaledFont(13).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if problem == .refused {
                Button(Copy.phoneOpenSettings()) { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                    .buttonStyle(.glass).scaledFont(15, weight: .semibold)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            label(Copy.phoneAddressLabel())
            HStack(spacing: Tokens.Space.s8) {
                Glyph(.link, size: 16).foregroundStyle(.tertiary)
                TextField(Copy.phoneAddressPlaceholder(), text: $model.address)
                    .codeFont(15).focused($focus, equals: .address)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.URL).submitLabel(.next)
                    .onSubmit { focus = .name }
                    .onChange(of: model.address) { model.edited() }
                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first else { return }
                    Task { @MainActor in model.fill(text) }
                }
                .labelStyle(.iconOnly).buttonBorderShape(.capsule).accessibilityLabel(Copy.phonePaste())
            }
            .modifier(FieldBox())
            .id(Field.address)
            label(Copy.phoneNameLabel()).padding(.top, Tokens.Space.s10)
            HStack(spacing: Tokens.Space.s8) {
                Glyph(.pencil, size: 16).foregroundStyle(.tertiary)
                TextField(Copy.phoneNamePlaceholder(), text: $model.name).scaledFont(17).focused($focus, equals: .name)
                    .submitLabel(model.asksForToken ? .next : .go)
                    .onSubmit { if model.asksForToken { focus = .token } else { Task { await model.add() } } }
            }
            .modifier(FieldBox())
            .id(Field.name)
            iconRow
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).scaledFont(13, weight: .semibold).foregroundStyle(.secondary).padding(.leading, Tokens.Space.s4)
    }

    private var iconRow: some View {
        HStack(spacing: Tokens.Space.s6) {
            ForEach(ServerEntryModel.icons, id: \.self) { icon in
                let on = model.icon == icon
                Button { model.icon = icon } label: {
                    ServerGlyph(icon: icon, size: 19).frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.07)))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.accentColor, lineWidth: on ? 1.5 : 0))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Copy.phoneIconAccessibility(name: icon.title()))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.top, Tokens.Space.s4)
    }

    @ViewBuilder private func problemView(_ problem: ServerEntryModel.Problem) -> some View {
        switch problem {
        case .needsToken(let wrong):
            OnboardingProblem(icon: .lock, title: Copy.phoneTokenTitle(), line: wrong ? Copy.phoneTokenWrong() : Copy.phoneTokenDetail()) {
                SecureField(Copy.phoneTokenPlaceholder(), text: $model.token)
                    .codeFont(15).focused($focus, equals: .token).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.go)
                    .onSubmit { Task { await model.add() } }
                    .modifier(FieldBox())
                    .id(Field.token)
            }
        case .blocked:
            OnboardingProblem(icon: .hand, title: Copy.phoneServerBlocked(), line: Copy.phoneBlockedDetail()) { EmptyView() }
        case .noAnswer:
            OnboardingProblem(icon: .cloudWarning, title: Copy.phoneNoAnswerTitle(), line: Copy.phoneNoAnswerDetail()) { EmptyView() }
        case .unexpectedStatus(let status):
            OnboardingProblem(icon: .warning, title: Copy.phoneUnexpectedTitle(), line: Copy.phoneUnexpectedStatus(status: String(status))) { EmptyView() }
        case .invalid(let reason):
            OnboardingProblem(icon: .warning, title: Copy.phoneInvalidTitle(), line: reason == .urlInsecure ? Copy.phoneInsecureAddress() : Copy.phoneInvalidAddress()) { EmptyView() }
        case .notKept:
            OnboardingProblem(icon: .lock, title: Copy.phoneNotKeptTitle(), line: Copy.phoneNotKept()) { EmptyView() }
        case .differentVersion(let match, let info):
            if match == .carrierOlder {
                OnboardingProblem(icon: .warning, title: Copy.phoneVersionServerTitle(), line: info.map { Copy.phoneVersionServerDetail(version: $0.version, theirs: String($0.protocolVersion), lowest: String(lowestSupportedProtocol)) } ?? Copy.phoneVersionServerTooOld()) {
                    VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                        Text(Copy.phoneVersionServerCommand()).scaledFont(13).foregroundStyle(.secondary)
                        CommandChip(command: ServerUpdate.command)
                    }
                }
            } else {
                OnboardingProblem(icon: .warning, title: Copy.phoneVersionAppTitle(), line: info.map { Copy.phoneVersionAppDetail(version: $0.version, theirs: String($0.protocolVersion), highest: String(supportedProtocol)) } ?? "") { EmptyView() }
            }
        }
    }

    /// Fixture mode only: the fixture servers as the codes they would show, since the Simulator has no camera. A tap is a scan.
    private var fixtureChips: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            label("Fixture servers (a tap is a scan)").frame(maxWidth: .infinity, alignment: .leading)
            FlowLayout(spacing: Tokens.Space.s6) {
                ForEach(servers.script.chips, id: \.name) { chip in
                    Button(chip.name) { Task { await model.scanned(chip.link) } }.buttonStyle(.glass).scaledFont(13, weight: .medium)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The solid box of a text field: rows and fields stay solid, glass is for the controls.
private struct FieldBox: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s10)
            .frame(minHeight: 56)
            .onboardingCard()
    }
}
