import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The call's floating control: a panel over the other apps, on every Space, that never takes the keyboard. It shows during a call while the sidebar, which has the same control, is not in sight.
@MainActor final class CallWidget {
    static let shared = CallWidget()
    private let call = CallController.shared
    private var panel: WidgetPanel?
    private var area = CGRect.zero
    private var size = CGSize.zero

    /// Follows the call, the window and the preferences from now on.
    func start() {
        follow()
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { if CallController.shared.active { CallWidget.shared.update() } }
        }
    }

    private func follow() {
        withObservationTracking { update() } onChange: { [weak self] in Task { @MainActor in self?.follow() } }
    }

    /// Whether the main window is in front is no observed state: `WindowController.refreshPace` calls this when it changes.
    func update() {
        let inSight = WindowController.shared.callBarInSight
        guard call.active, call.widgetHidden == false, inSight == false, AppPreferences().value(Preference.callWidgetShown) else {
            panel?.orderOut(nil)
            return
        }
        let panel = panel ?? makePanel()
        self.panel = panel
        if panel.isVisible == false {
            area = DictationWidget.activeScreen()?.visibleFrame ?? .zero
            place()
            panel.orderFrontRegardless()
        } else {
            place()
        }
    }

    private func makePanel() -> WidgetPanel {
        let panel = WidgetPanel(contentRect: .zero)
        panel.ignoresMouseEvents = false
        panel.onDragged = { [unowned self] in dragged() }
        let host = FirstClickHost(rootView: CallWidgetView(resized: { [unowned self] in size = $0; place() }).themed())
        host.appearance = NSAppearance(named: .darkAqua)
        host.sizingOptions = []
        panel.contentView = host
        return panel
    }

    private func place() {
        guard let panel, size.height > 0 else { return }
        let preferences = AppPreferences()
        let origin = callWidgetOrigin(size: size, in: area, position: preferences.value(Preference.callWidgetPosition), spot: preferences.callWidgetSpot)
        let frame = NSRect(origin: origin, size: size).insetBy(dx: -DictationWidget.glow, dy: -DictationWidget.glow)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    private func dragged() {
        guard let panel else { return }
        let centre = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(centre) }) { area = screen.visibleFrame }
        AppPreferences().callWidgetSpot = DictationWidgetSpot(frame: panel.frame.insetBy(dx: DictationWidget.glow, dy: DictationWidget.glow), in: area)
        place()
    }
}

/// The panel is never the key window, and its buttons answer the first click all the same.
final class FirstClickHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct CallWidgetView: View {
    let resized: (CGSize) -> Void
    private let call = CallController.shared
    @AppStorage(Preference.callWidgetText) private var showsText

    var body: some View {
        CallWidgetBox(
            request: call.request, answering: call.request.map { call.conversation?.isAnswering($0.approvalId) == true } ?? false, caption: showsText ? call.caption : nil,
            open: { call.showConversation() }, answer: { allow in if let request = call.request { call.answer(request, allow: allow) } }, face: CallBar().face(bare: true)
        )
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { resized($0) }
        .nativeContextMenu {
            callMenu(call) + [[NativeMenuItem(title: Copy.callsWidgetHide(), image: .symbol(AppIcon.eyeOff.systemSymbolName), action: { call.widgetHidden = true })]]
        }
    }
}

/// The control as it is drawn: the call, and over it what the operator asks for, or what it says.
struct CallWidgetBox: View {
    var request: ApprovalCard?
    var answering = false
    var caption: CallController.Caption?
    var open: () -> Void = {}
    var answer: (Bool) -> Void = { _ in }
    let face: CallFace

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            Group {
                if let request {
                    CallRequestView(card: request, answering: answering, open: open, answer: answer)
                } else if let caption {
                    VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                        Text(caption.about ?? Copy.callsOperator()).scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
                        Text(caption.text).scaledFont(13).lineLimit(5).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, Tokens.Space.s10).padding(.top, Tokens.Space.s8).padding(.bottom, Tokens.Space.s6)
            face
        }
        .padding(Tokens.Space.s4)
        .frame(width: request == nil && caption == nil ? 236 : 340)
        .modifier(WidgetSurface(shape: RoundedRectangle(cornerRadius: CallFace.height / 2 + Tokens.Space.s4, style: .continuous), theme: .glassDark))
        .environment(\.colorScheme, .dark)
    }
}

/// The In other apps group of the Calls page.
struct CallWidgetGroup: View {
    @AppStorage(Preference.callWidgetShown) private var shown
    @AppStorage(Preference.callWidgetText) private var text
    @AppStorage(Preference.callWidgetPosition) private var position
    @AppStorage(Preference.callWidgetSpot) private var spot

    var body: some View {
        SettingsGroup(id: "call-widget", title: Copy.callsGroupWidget(), footer: Copy.callsWidgetFooter()) {
            SettingsTabRow(id: "widget-shown", title: Copy.callsWidgetShown(), detail: Copy.callsWidgetShownDetail(), first: true) {
                Toggle(Copy.callsWidgetShown(), isOn: $shown).labelsHidden().toggleStyle(.switch)
            }
            Group {
                SettingsTabRow(id: "widget-text", title: Copy.callsWidgetText(), detail: Copy.callsWidgetTextDetail()) {
                    Toggle(Copy.callsWidgetText(), isOn: $text).labelsHidden().toggleStyle(.switch)
                }
                SettingsTabRow(id: "widget-position", title: Copy.callsWidgetPlace(), detail: Copy.callsWidgetPlaceDetail()) {
                    ChoicePopUp(label: Copy.callsWidgetPlace(), options: places, selection: place)
                }
                SettingsPreview {
                    CallWidgetBox(
                        caption: text ? .init(text: Copy.callsWidgetPreviewSample()) : nil,
                        face: CallFace(active: true, phase: .speaking, answeredAt: Self.sample, muted: false, sound: { _ in VoiceSound() }, bare: true)
                    )
                    .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .disabled(shown == false).opacity(shown ? 1 : 0.4)
        }
    }

    private static let sample = Date() - 84
    private var dragged: Bool { DictationWidgetSpot(text: spot ?? "") != nil }

    /// Custom is only what it reads while the control is where the person dragged it.
    private var places: [(value: CallWidgetPosition?, title: String)] {
        CallWidgetPosition.allCases.map { (value: $0, title: $0.title()) } + (dragged ? [(value: nil, title: Copy.dictationPositionCustom())] : [])
    }

    private var place: Binding<CallWidgetPosition?> {
        Binding(
            get: { dragged ? nil : position },
            set: { if let corner = $0 { (position, spot) = (corner, nil) } })
    }
}
