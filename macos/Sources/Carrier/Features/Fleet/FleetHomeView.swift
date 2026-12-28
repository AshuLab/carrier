import CarrierCore
import CarrierUI
import SwiftUI

/// The Fleet home in every state: the block of controls, then what goes with it. Running shows the home's sections, a start its steps,
/// and a stopped Fleet what it left (`CarrierCore/Fleet/FleetControl.swift` decides every word).
struct FleetHomeView: View {
    let state: ConnectionState?
    @Binding var selection: Selection
    let epics: EpicStore
    let openSettings: () -> Void
    @ObservedObject private var start = StartController.shared
    @ObservedObject private var setup = SetupController.shared

    var body: some View {
        let shown = FleetModel.shared.shown(state)
        let blocked = missing
        let control = fleetControl(
            FleetModel.shared.state(state), connection: state, starting: start.starting, failure: start.failure?.reason, kept: shown?.snapshot, missing: blocked?.sentence)
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.s24) {
                FleetControlBlock(control: control, snapshot: live) {
                    if let blocked { WindowController.shared.showSettings(blocked.page) } else { openSettings() }
                }
                if let live {
                    Running(snapshot: live, selection: $selection, epics: epics)
                } else if control.kind == .starting || control.kind == .failed {
                    steps(shown?.snapshot)
                } else if let shown, shown.off {
                    off(shown.snapshot)
                }
            }
            .padding(Tokens.Space.s18)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    private var live: PanelSnapshot? {
        if case .running(let snapshot)? = state { return snapshot }
        return nil
    }

    /// What keeps a stopped Fleet from starting and the page that fixes it: a program that is missing, else what the setup left unchosen.
    private var missing: (sentence: String, page: SettingsPage)? {
        let banner = readinessBanner(missing: setup.missing, detecting: setup.detecting)
        guard banner.state == .ready else { return (banner.title, .server) }
        guard case .stoppedMissing(let reasons) = FleetModel.shared.state(.stopped),
            let reason = reasons.first(where: { fleetMissingSentence($0) != nil }), let page = fleetMissingPage(reason)
        else { return nil }
        return (fleetMissingSentence(reason) ?? "", page)
    }

    private func steps(_ kept: PanelSnapshot?) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            OverviewTitle(title: Copy.fleetControlSteps())
            StartStepsCard(steps: fleetStartSteps(start.failure, kept: kept))
            if let log = fleetStartLog(start.failure) {
                Text(log).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }

    @ViewBuilder private func off(_ kept: PanelSnapshot) -> some View {
        let halfway = leftHalfway(kept)
        if halfway.isEmpty == false {
            VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                OverviewTitle(title: Copy.fleetOffHalfway(), detail: "\(halfway.count)")
                OverviewCard {
                    ForEach(halfway.indices, id: \.self) { index in
                        OverviewLinkRow(action: { selection = halfway[index].selection }) {
                            StateGlyph(state: .waiting).frame(width: 28, height: 28)
                            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                                Text(halfway[index].title).fontWeight(.semibold).lineLimit(1)
                                Text(halfway[index].line).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                        }
                    }
                }
            }
        }
        if yourTurn(kept).isEmpty == false {
            YourTurnView(snapshot: kept.asOfNow, title: Copy.fleetOffYourTurn(), selection: $selection)
        }
    }
}

extension PanelSnapshot {
    /// A kept snapshot's ages count from now, not from when it was read.
    var asOfNow: PanelSnapshot {
        var snapshot = self
        snapshot.now = Date().epochMilliseconds
        return snapshot
    }
}

/// A Fleet page that is not the home (the setup, a file that does not load) keeps the controls of an engine that still runs.
struct ControlsWhileRunning<Page: View>: View {
    let state: ConnectionState?
    @ViewBuilder let page: Page

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            if case .running(let snapshot)? = state {
                FleetControlBlock(control: fleetControl(.running, connection: state, starting: false), snapshot: snapshot, settings: {})
                    .padding(Tokens.Space.s18)
            }
            page.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

extension FleetButton {
    /// What the ones that start or pause Fleet do, for the block and for the sidebar's row.
    @MainActor func press() {
        switch self {
        case .pause, .resume: MenuControls.shared.pauseOrResume()
        case .keepRunning: MenuControls.shared.keepRunning()
        case .stopNow: MenuControls.shared.stopCarrier()
        case .start, .retry: StartController.shared.start(alert: false)
        default: break
        }
    }
}

/// State, one sentence and the buttons, in the same place whatever Fleet is doing.
struct FleetControlBlock: View {
    let control: FleetControl
    /// The running engine's, for Check now.
    let snapshot: PanelSnapshot?
    let settings: () -> Void
    @State private var checkAsked: CheckAsked?

    var body: some View {
        HStack(spacing: Tokens.Space.s16) {
            Glyph(icon, size: 20)
                .foregroundStyle(tint)
                .frame(width: 46, height: 46)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.panel).fill(tint.opacity(0.15)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(control.title).font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
                Text(control.line).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            Spacer(minLength: Tokens.Space.s12)
            ForEach(control.buttons, id: \.self) { button($0) }
        }
        .padding(Tokens.Space.s18)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.panel).fill(Color.secondary.opacity(0.08)))
        .onChange(of: control.kind) { _, kind in
            if kind == .failed { AccessibilityNotification.Announcement("\(control.title). \(control.line)").post() }
        }
    }

    private var icon: AppIcon {
        switch control.kind {
        case .running, .idle, .connecting: .bolt
        case .paused: .pauseFilled
        case .starting: .refresh
        case .failed: .exclamation
        case .stopping: .stopFilled
        case .stopped: .power
        case .problem: .warning
        }
    }

    private var tint: Color {
        switch control.kind {
        case .running: .blue
        case .paused, .stopping, .problem: .attention
        case .failed: .red
        case .idle, .starting, .stopped, .connecting: .secondary
        }
    }

    @ViewBuilder private func button(_ button: FleetButton) -> some View {
        switch button {
        case .checkNow:
            if let snapshot {
                // the engine polls on its own after the answer: the button says so until the next check is scheduled again
                CheckAgainButton(title: Copy.epicsToolbarCheckNow(), checking: isChecking(snapshot, asked: checkAsked, now: Date())) {
                    checkAsked = CheckAsked(at: Date(), nextCheckAt: snapshot.nextCheckAt)
                    MenuControls.shared.checkNow()
                }
                .help(Copy.epicsToolbarCheckGithub())
            }
        case .pause:
            plain(Copy.lifecycleIntakePause(), .pauseFilled) { button.press() }.help(Copy.epicsToolbarPauseIntake())
        case .resume:
            primary(Copy.lifecycleIntakeResume(), .playFilled) { button.press() }.help(Copy.epicsToolbarResumeIntake())
        case .stop:
            plain(Copy.epicsToolbarStop(), .stopFilled) { MenuControls.shared.stopCarrier() }.help(Copy.epicsToolbarStopCarrier())
        case .stopNow:
            plain(Copy.stopChoiceNow(), .stopFilled) { button.press() }
        case .keepRunning:
            primary(Copy.fleetControlKeepRunning(), .playFilled) { button.press() }
        case .start:
            primary(Copy.lifecycleStart(), .playFilled) { button.press() }.disabled(control.canStart == false)
        case .retry:
            primary(Copy.updatesActionRetry(), .refresh) { button.press() }.disabled(control.canStart == false)
        case .cancel:
            plain(Copy.epicsCancel(), .close) { StartController.shared.cancel() }
        case .settings:
            plain(Copy.lifecycleOpenSettings(), .settings, action: settings)
        }
    }

    private func plain(_ title: String, _ icon: AppIcon, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, icon: icon) }.buttonStyle(.carrier()).labelStyle(.titleAndIcon)
    }

    private func primary(_ title: String, _ icon: AppIcon, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, icon: icon) }.buttonStyle(.carrier(.primary)).labelStyle(.titleAndIcon)
    }
}
