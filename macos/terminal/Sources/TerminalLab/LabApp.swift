import AppKit
import CarrierTerminal
import SwiftUI

@MainActor
@Observable
final class Lab {
    var sessions: [TerminalSession] = []
    var selection: UUID?
    /// Every pane follows it live, and it survives a relaunch in `.run/configuration.json`.
    var configuration: TerminalConfiguration {
        didSet {
            for session in sessions { session.configuration = configuration }
            Self.save(configuration)
        }
    }
    var showsSettings = false
    var showsPreviews = false

    init() {
        configuration = Self.load()
        add()
        add()
    }

    func add() {
        var configuration = configuration
        // The lab keeps its shell hooks with everything else it writes.
        configuration.shell.integrationDirectory = integrationDirectory.path
        // As Carrier does: a lab started from a Claude Code session must not hand its session's variables to the
        // shells (a Claude started in them would think it is a child session); its config folder stays.
        configuration.shell.unsetEnvironment = ["CLAUDECODE", "CLAUDE_*"]
        if let folder = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"] {
            configuration.shell.environment["CLAUDE_CONFIG_DIR"] = folder
        }
        do {
            let session = try TerminalSession(configuration: configuration)
            sessions.append(session)
            selection = session.id
        } catch {
            NSLog("TerminalLab: could not create a session: \(error)")
        }
    }

    /// The pane with the keys, else the one selected in the sidebar: what ⌘F and the other menu commands act on.
    var active: TerminalSession? {
        sessions.first { $0.hasFocus } ?? sessions.first { $0.id == selection }
    }

    /// ⌘+ and ⌘− by one step of the font size, ⌘0 (0 steps) back to the default size; every pane follows.
    func zoom(by steps: Int) {
        let step = TerminalConfiguration.Appearance.fontSizeStep
        configuration.appearance.fontSize = steps == 0
            ? TerminalConfiguration.Appearance().fontSize
            : configuration.appearance.fontSize + CGFloat(steps) * step
    }

    func close(_ id: UUID) {
        sessions.removeAll { $0.id == id }
        if selection == id { selection = sessions.last?.id }
    }

    private static let file = runDirectory.appendingPathComponent("configuration.json")

    private static func load() -> TerminalConfiguration {
        guard let data = try? Data(contentsOf: file) else { return TerminalConfiguration() }
        do {
            return try JSONDecoder().decode(TerminalConfiguration.self, from: data)
        } catch {
            NSLog("TerminalLab: \(file.path) is not a configuration, using the defaults: \(error)")
            return TerminalConfiguration()
        }
    }

    private static func save(_ configuration: TerminalConfiguration) {
        do {
            try FileManager.default.createDirectory(at: runDirectory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(configuration).write(to: file, options: .atomic)
        } catch {
            NSLog("TerminalLab: could not save the configuration: \(error)")
        }
    }
}

struct LabApp: App {
    @State private var lab = Lab()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    var body: some Scene {
        WindowGroup("TerminalLab") {
            LabView(lab: lab).frame(minWidth: 900, minHeight: 500)
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("New Pane") { lab.add() }.keyboardShortcut("t")
            }
            CommandGroup(after: .pasteboard) {
                Button("Clear") { NSApp.sendAction(#selector(TerminalView.clearScreen(_:)), to: nil, from: nil) }
                    .keyboardShortcut("k")
            }
            CommandGroup(after: .textEditing) {
                Button("Find…") { lab.active?.isFindOpen = true }.keyboardShortcut("f")
                Button("Find Next") { lab.active?.selectNextMatch() }.keyboardShortcut("g")
                    .disabled(lab.active?.searchState == nil)
                Button("Find Previous") { lab.active?.selectPreviousMatch() }.keyboardShortcut("g", modifiers: [.command, .shift])
                    .disabled(lab.active?.searchState == nil)
            }
            CommandGroup(after: .toolbar) {
                Button("Bigger") { lab.zoom(by: 1) }.keyboardShortcut("+")
                Button("Smaller") { lab.zoom(by: -1) }.keyboardShortcut("-")
                Button("Actual Size") { lab.zoom(by: 0) }.keyboardShortcut("0")
            }
        }
    }
}

struct LabView: View {
    @Bindable var lab: Lab

    var body: some View {
        NavigationSplitView {
            List(selection: $lab.selection) {
                ForEach(lab.sessions, id: \.id) { session in
                    SessionRow(session: session)
                        .tag(session.id)
                        .contextMenu { Button("Close") { lab.close(session.id) } }
                }
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        } detail: {
            Group {
                if lab.showsPreviews {
                    PreviewsView(configuration: lab.configuration)
                } else if lab.sessions.isEmpty {
                    ContentUnavailableView {
                        Label("No panes", systemImage: "terminal")
                    } actions: {
                        Button("New Pane") { lab.add() }
                    }
                } else {
                    HSplitView {
                        ForEach(lab.sessions, id: \.id) { session in
                            PaneView(session: session).id(session.id).frame(minWidth: 160)
                                // The shell ended (exit, Ctrl+D): its pane goes with it, as in Ghostty.
                                .onChange(of: session.exitStatus) { _, status in
                                    if status != nil { lab.close(session.id) }
                                }
                        }
                    }
                }
            }
            .inspector(isPresented: $lab.showsSettings) {
                SettingsPanel(configuration: $lab.configuration).inspectorColumnWidth(min: 260, ideal: 300)
            }
            .toolbar {
                Button { lab.showsPreviews.toggle() } label: { Label("Previews", systemImage: "rectangle.on.rectangle") }
                Button { lab.showsSettings.toggle() } label: { Label("Settings", systemImage: "slider.horizontal.3") }
            }
        }
    }
}

/// A pane: the package's grid with its block controls, the find bar, and the command line under it.
struct PaneView: View {
    let session: TerminalSession

    var body: some View {
        VStack(spacing: 0) {
            TerminalPane(session: session).overlay(alignment: .bottomTrailing) { FindBar(session: session) }
            if session.showsInputPanel { InputPanel(session: session) }
        }
        // The host's glass: what a pane below full background opacity shows through (Carrier has its own).
        .background { if session.configuration.appearance.backgroundOpacity < 1 { Glass() } }
    }
}

/// The command line pinned under the grid: where you are, what is running, and the native editor.
struct InputPanel: View {
    let session: TerminalSession

    private var look: TerminalConfiguration { session.configuration }
    private var ink: Color { Color(rgb: look.appearance.theme.foreground) }
    private var type: Font { Font(look.appearance.resolvedFont()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if session.inputMenu != nil { InputMenuView(session: session) }
            HStack(spacing: 6) {
                ContextChipsView(session: session)
                if session.showsRunning, let running = session.blocks.last, running.finishedAt == nil {
                    Chip(text: running.command, symbol: nil, look: look, busy: true)
                }
                StopButton(session: session)
                Spacer(minLength: 0)
                if session.isSecureKeyboardEntryOn {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(ink.opacity(0.6))
                        .help("Secure Keyboard Entry: other apps cannot read what you type")
                }
            }
            ZStack(alignment: .topLeading) {
                // As in Warp: no placeholder at the prompt, only the cursor; a hint while keys go to a program.
                if session.inputText.isEmpty, session.isNativeInputActive == false, session.showsRunning {
                    Text("Running… keys go to the program")
                        .font(type)
                        .foregroundStyle(ink.opacity(0.35))
                        .allowsHitTesting(false)
                }
                CommandEditor(session: session)
            }
        }
        .padding(.horizontal, look.appearance.horizontalPadding)
        .padding(.vertical, 10)
        // The same see-through as the grid's, so the host's glass reads as one surface under both.
        .background(Color(rgb: look.appearance.theme.background).opacity(look.appearance.backgroundOpacity))
        .overlay(alignment: .top) { Rectangle().fill(ink.opacity(0.12)).frame(height: 1) }
    }

}

/// A small pill for context in the input panel (folder, running command).
struct Chip: View {
    let text: String
    let symbol: String?
    let look: TerminalConfiguration
    var busy = false

    var body: some View {
        HStack(spacing: 5) {
            if busy { ProgressView().controlSize(.mini) }
            if let symbol { Image(systemName: symbol).imageScale(.small) }
            Text(text).lineLimit(1).truncationMode(.head)
        }
        .font(.system(size: max(look.appearance.fontSize - 2, 10)))
        .foregroundStyle(Color(rgb: look.appearance.theme.foreground).opacity(0.75))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color(rgb: look.hoverColor), in: Capsule())
    }
}

extension RGB {
    init(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        self.init(UInt8(ns.redComponent * 255), UInt8(ns.greenComponent * 255), UInt8(ns.blueComponent * 255))
    }
}

/// The chips shown above the command line: on or off, and their order. Shown ones first, in their order.
struct ChipList: View {
    @Binding var chips: [ContextChip]

    private var all: [ContextChip] { chips + ContextChip.allCases.filter { chips.contains($0) == false } }

    var body: some View {
        ForEach(all, id: \.self) { chip in
            HStack {
                Toggle(Self.title(chip), isOn: Binding(
                    get: { chips.contains(chip) },
                    set: { on in
                        if on { chips.append(chip) } else { chips.removeAll { $0 == chip } }
                    }
                ))
                Spacer()
                if let index = chips.firstIndex(of: chip) {
                    Button { chips.swapAt(index, index - 1) } label: { Image(systemName: "chevron.up") }
                        .disabled(index == 0)
                    Button { chips.swapAt(index, index + 1) } label: { Image(systemName: "chevron.down") }
                        .disabled(index == chips.count - 1)
                }
            }
            .buttonStyle(.borderless)
        }
    }

    static func title(_ chip: ContextChip) -> String {
        switch chip {
        case .nodeVersion: "Node version"
        case .directory: "Folder"
        case .gitBranch: "Git branch"
        case .gitChanges: "Git changes"
        case .time: "Time"
        }
    }
}

/// A view of `TerminalConfiguration`, applied live to every pane. Ranges come from the configuration itself.
struct SettingsPanel: View {
    /// The shells with hooks that are installed here.
    static let shells = ["/bin/zsh", "/bin/bash", "/opt/homebrew/bin/bash", "/opt/homebrew/bin/fish", "/usr/local/bin/fish"]
        .filter { FileManager.default.isExecutableFile(atPath: $0) }

    @Binding var configuration: TerminalConfiguration
    private let families = TerminalConfiguration.Appearance.monospacedFamilies
    private let scrollbackChoices = [1, 10, 50, 100]

    var body: some View {
        Form {
            Section("Style") {
                Picker("Terminal", selection: $configuration.style) {
                    Text("Carrier (blocks, native input)").tag(TerminalStyle.carrier)
                    Text("Classic (your shell's prompt)").tag(TerminalStyle.classic)
                }
                Picker("Shell for new panes", selection: $configuration.shell.path) {
                    Text("Login shell ($SHELL)").tag(String?.none)
                    ForEach(Self.shells, id: \.self) { Text($0).tag(String?.some($0)) }
                }
            }
            Section("Context chips") {
                ChipList(chips: $configuration.input.chips)
            }
            Section("Command line") {
                Stepper(configuration.input.historySize == 0 ? "Off" : "\(configuration.input.historySize) commands",
                        value: $configuration.input.historySize,
                        in: TerminalConfiguration.Input.historySizeRange, step: 1_000)
                Toggle("Suggestions", isOn: $configuration.input.autosuggestions)
                Toggle("Tab completion", isOn: $configuration.input.completions)
                Toggle("Stop button", isOn: $configuration.input.showStop)
            }
            Section("Text") {
                Picker("Font", selection: $configuration.appearance.fontName) {
                    Text("System monospaced").tag(String?.none)
                    ForEach(families, id: \.self) { Text($0).tag(String?.some($0)) }
                }
                Stepper("Size \(Int(configuration.appearance.fontSize)) pt", value: $configuration.appearance.fontSize,
                        in: TerminalConfiguration.Appearance.fontSizeRange, step: 1)
                Toggle("Ligatures", isOn: $configuration.appearance.ligatures)
            }
            Section("Colours") {
                Picker("Theme", selection: $configuration.appearance.theme) {
                    Text("Dark").tag(TerminalTheme.dark)
                    Text("Light").tag(TerminalTheme.light)
                }
                LabeledContent("Minimum contrast \(configuration.appearance.minimumContrast, specifier: "%.1f")") {
                    Slider(value: $configuration.appearance.minimumContrast, in: TerminalConfiguration.Appearance.minimumContrastRange)
                }
                LabeledContent("Background \(Int(configuration.appearance.backgroundOpacity * 100))%") {
                    Slider(value: $configuration.appearance.backgroundOpacity, in: TerminalConfiguration.Appearance.opacityRange)
                }
            }
            Section("Cursor") {
                Picker("Style", selection: $configuration.appearance.cursorShape) {
                    ForEach(CursorShape.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                Toggle("Blink", isOn: $configuration.appearance.cursorBlink)
                LabeledContent(String(format: "Blink every %.1f s", configuration.appearance.cursorBlinkInterval)) {
                    Slider(value: $configuration.appearance.cursorBlinkInterval,
                           in: TerminalConfiguration.Appearance.cursorBlinkIntervalRange, step: 0.1)
                }
                .disabled(configuration.appearance.cursorBlink == false)
            }
            Section("Padding") {
                slider("Horizontal", $configuration.appearance.horizontalPadding, TerminalConfiguration.Appearance.paddingRange)
                slider("Vertical", $configuration.appearance.verticalPadding, TerminalConfiguration.Appearance.paddingRange)
            }
            Section("Blocks") {
                slider("Spacing", $configuration.blocks.spacing, TerminalConfiguration.Blocks.spacingRange)
                Toggle("Dividers", isOn: $configuration.blocks.showDividers)
                LabeledContent("Divider opacity \(Int(configuration.blocks.dividerOpacity * 100)) %") {
                    Slider(value: $configuration.blocks.dividerOpacity, in: TerminalConfiguration.Blocks.opacityRange, step: 0.01)
                }
                .disabled(configuration.blocks.showDividers == false)
                Toggle("Bar on succeeded", isOn: $configuration.blocks.statusBars.succeeded)
                Toggle("Bar on failed", isOn: $configuration.blocks.statusBars.failed)
                Toggle("Bar while running", isOn: $configuration.blocks.statusBars.running)
                slider("Bar width", $configuration.blocks.statusBarWidth, TerminalConfiguration.Blocks.statusBarWidthRange)
                    .disabled(configuration.blocks.statusBars == StatusBars(succeeded: false, failed: false, running: false))
                ColorPicker("Succeeded", selection: blockColor(\.succeeded), supportsOpacity: false)
                ColorPicker("Failed", selection: blockColor(\.failed), supportsOpacity: false)
                ColorPicker("Running", selection: blockColor(\.running), supportsOpacity: false)
                Toggle("Tint failed blocks", isOn: $configuration.blocks.tintFailures)
                Toggle("Pinned command", isOn: $configuration.blocks.pinCommand)
                    .help("Keeps a long block's command at the top while its output scrolls")
                Toggle("Duration in the header", isOn: $configuration.blocks.showDuration)
                    .disabled(configuration.style == .classic)
                Button("Use the theme's colours") { configuration.blocks.colors = nil }
                    .disabled(configuration.blocks.colors == nil)
            }
            Section("Block bar and menu") {
                Toggle("Bar on the block under the pointer", isOn: $configuration.blocks.showBar)
                    .disabled(configuration.style == .classic)
                ForEach(BlockAction.allCases, id: \.self) { action in
                    Toggle(BlockActionStrings().title(of: action), isOn: Binding(
                        get: { configuration.blocks.actions.contains(action) },
                        set: { if $0 { configuration.blocks.actions.insert(action) } else { configuration.blocks.actions.remove(action) } }
                    ))
                }
            }
            Section("Hover") {
                ColorPicker("Colour", selection: hoverColor, supportsOpacity: false)
                Toggle("Border", isOn: $configuration.blocks.hover.border)
                slider("Margin", $configuration.blocks.hover.margin, BlockHover.marginRange)
                slider("Corner radius", $configuration.blocks.hover.cornerRadius, BlockHover.cornerRadiusRange)
                    .disabled(configuration.blocks.hover.margin == 0)
                Button("Use the default colour") { configuration.blocks.hover.color = nil }
                    .disabled(configuration.blocks.hover.color == nil)
            }
            Section("Behaviour") {
                Picker("Option as Alt", selection: $configuration.behavior.optionAsAlt) {
                    ForEach(OptionAsAlt.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                Toggle("Copy on select", isOn: $configuration.behavior.copyOnSelect)
                Picker("Programs copying (OSC 52)", selection: $configuration.behavior.clipboardWrite) {
                    Text("Allow (background panes ask)").tag(ClipboardWrite.allow)
                    Text("Ask every time").tag(ClipboardWrite.ask)
                    Text("Never").tag(ClipboardWrite.deny)
                }
                Toggle("Ask before a paste that would run", isOn: $configuration.behavior.confirmUnsafePaste)
                Picker("Bell", selection: $configuration.behavior.bell) {
                    Text("Sound").tag(BellStyle.sound)
                    Text("Flash").tag(BellStyle.visual)
                    Text("Sound and flash").tag(BellStyle.both)
                    Text("Off").tag(BellStyle.off)
                }
                Picker("Secure Keyboard Entry", selection: $configuration.behavior.secureKeyboardEntry) {
                    Text("Off").tag(SecureKeyboardEntry.off)
                    Text("For passwords").tag(SecureKeyboardEntry.passwords)
                    Text("Always").tag(SecureKeyboardEntry.always)
                }
                Picker("Scrollback", selection: $configuration.behavior.scrollbackBytes) {
                    ForEach(scrollbackChoices, id: \.self) { Text("\($0) MB").tag($0 * 1_000_000) }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func slider(_ title: String, _ value: Binding<CGFloat>, _ range: ClosedRange<CGFloat>) -> some View {
        LabeledContent("\(title) \(Int(value.wrappedValue)) pt") { Slider(value: value, in: range, step: 1) }
    }

    private var hoverColor: Binding<Color> {
        Binding(get: { Color(rgb: configuration.hoverColor) }, set: { configuration.blocks.hover.color = RGB($0) })
    }

    /// One of the bar's colours; picking one stops following the theme for all three.
    private func blockColor(_ key: WritableKeyPath<BlockColors, RGB>) -> Binding<Color> {
        Binding(
            get: { Color(rgb: configuration.blockColors[keyPath: key]) },
            set: { color in
                var colors = configuration.blockColors
                colors[keyPath: key] = RGB(color)
                configuration.blocks.colors = colors
            }
        )
    }
}

/// What Carrier's sidebar would read from each pane: the contract, nothing else.
struct SessionRow: View {
    let session: TerminalSession

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Circle().fill(phaseColor).frame(width: 7, height: 7)
                Text(name).font(.headline).lineLimit(1)
                if session.isAltScreen { Text("full screen").font(.caption2).foregroundStyle(.secondary) }
            }
            if let folder = session.workingDirectory {
                Text(abbreviatedPath(folder)).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            }
            if let last = session.blocks.last {
                Text(describe(last)).font(.caption.monospaced()).foregroundStyle(last.exitCode == 0 || last.exitCode == nil ? Color.secondary : Color.red).lineLimit(1)
            }
            if let status = session.exitStatus { Text("exited \(status)").font(.caption).foregroundStyle(.red) }
        }
        .padding(.vertical, 2)
    }

    private var name: String {
        if session.title.isEmpty == false { return session.title }
        return session.foregroundProcess ?? "shell"
    }

    private var phaseColor: Color {
        switch session.phase {
        case .running: .orange
        case .input, .prompt: .green
        case .unknown: .gray
        }
    }

    private func describe(_ block: CommandBlock) -> String {
        var text = block.command
        if let code = block.exitCode { text += "  → \(code)" }
        if let duration = block.duration { text += String(format: " · %.2fs", duration) }
        return text
    }

}

/// The desktop behind the window, blurred: the lab's stand-in for Carrier's glass card.
struct Glass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
