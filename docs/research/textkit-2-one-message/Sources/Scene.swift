import AppKit

typealias CaptureFn = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

/// The window as a PNG, as the window server composited it (what `spike-theme-reach` does): needs a logged-in desktop and no permission for the app's own window.
func savePNG(window: NSWindow, to path: String) -> Bool {
    guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return false }
    let capture = unsafeBitCast(sym, to: CaptureFn.self)
    guard let image = capture(.null, 1 << 3, UInt32(window.windowNumber), (1 << 0) | (1 << 4))?.takeRetainedValue(), let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return false }
    return (try? data.write(to: URL(fileURLWithPath: path))) != nil
}

/// One column of the picture: the message and its table, in one engine.
@MainActor final class Column {
    let title: String
    let message: NSTextView
    let cells: [[NSTextView]]

    static func show(_ view: NSTextView, _ text: NSAttributedString) { (view as? Tk2View)?.show(text); (view as? TodayView)?.show(text) }
    func fit(_ view: NSTextView, _ width: CGFloat?) -> CGSize { (view as? Tk2View)?.fitting(width: width) ?? (view as? TodayView)!.fitting(width: width) }

    init(title: String, tk2: Bool, text: NSAttributedString, table: [[NSAttributedString]]) {
        self.title = title
        func make() -> NSTextView { tk2 ? Tk2View.make() : TodayView.make() }
        message = make()
        Column.show(message, text)
        cells = table.map { row in row.map { let v = make(); Column.show(v, $0); return v } }
    }

    var asTk2: Tk2View? { message as? Tk2View }
    var asToday: TodayView? { message as? TodayView }
}

@MainActor final class Scene {
    let window: NSWindow
    let today: Column, tk2: Column
    let width: CGFloat
    let dark: Bool
    var height: CGFloat = 0

    init(width: CGFloat, dark: Bool) {
        self.width = width
        self.dark = dark
        let look = Look(dark: dark)
        let text = sampleMessage(look), table = sampleTable(look)
        today = Column(title: "Today: TextKit 1, ChipLayoutManager", tk2: false, text: text, table: table)
        tk2 = Column(title: "TextKit 2, layout fragments", tk2: true, text: text, table: table)
        window = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 2 * width + 60, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.title = "Spike: one message in TextKit 2"
        layout()
    }

    func layout() {
        let content = FlippedView(frame: NSRect(x: 0, y: 0, width: 2 * width + 60, height: 700))
        window.backgroundColor = dark ? NSColor(white: 0.14, alpha: 1) : NSColor(white: 0.97, alpha: 1)
        var tallest: CGFloat = 0
        for (index, column) in [today, tk2].enumerated() {
            let x = 20 + CGFloat(index) * (width + 20)
            let label = NSTextField(labelWithString: column.title)
            label.font = .systemFont(ofSize: 11, weight: .semibold)
            label.textColor = .secondaryLabelColor
            label.frame = NSRect(x: x, y: 8, width: width, height: 16)
            content.addSubview(label)
            let size = column.fit(column.message, width)
            column.message.frame = NSRect(x: x, y: 30, width: width, height: size.height)
            content.addSubview(column.message)
            // the table: a cell as wide as its longest line, a column as wide as its widest cell
            let sizes = column.cells.map { $0.map { column.fit($0, nil) } }
            let widths = (0..<column.cells[0].count).map { c in sizes.map { $0[c].width }.max()! + 16 }
            var y = 30 + size.height + 14
            for (r, row) in column.cells.enumerated() {
                let rowHeight = sizes[r].map(\.height).max()! + 10
                var cx = x
                for (c, cell) in row.enumerated() {
                    let box = FlippedView(frame: NSRect(x: cx, y: y, width: widths[c], height: rowHeight))
                    box.wantsLayer = true
                    box.layer?.borderWidth = 1
                    box.layer?.borderColor = NSColor(white: dark ? 1 : 0, alpha: 0.15).cgColor
                    if r == 0 { box.layer?.backgroundColor = NSColor(white: dark ? 1 : 0, alpha: 0.05).cgColor }
                    content.addSubview(box)
                    cell.frame = NSRect(x: cx + 8, y: y + 5, width: widths[c] - 16, height: sizes[r][c].height)
                    content.addSubview(cell)
                    cx += widths[c]
                }
                y += rowHeight
            }
            tallest = max(tallest, y)
        }
        height = tallest + 20
        content.frame.size.height = height
        window.setContentSize(NSSize(width: 2 * width + 60, height: height))
        window.contentView = content
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        settle()
    }

    func settle(_ seconds: Double = 0.4) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
        window.contentView?.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
    }
}

final class FlippedView: NSView { override var isFlipped: Bool { true } }
