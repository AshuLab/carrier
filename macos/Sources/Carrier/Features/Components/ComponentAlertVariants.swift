#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// The alert's page, read left to right and top to bottom: each variant solid beside glass, then what it carries, what it does, a narrow room and no card.
struct ComponentAlertVariants: View {
    var body: some View {
        ComponentSection("1 · variant — .solid | .glass") {
            // one list with an id of its own for each pair: two nested lists repeat the surface's id, and the lazy grid draws the first pair only
            ForEach(AlertVariant.allCases.flatMap { variant in AlertSurface.allCases.map { Face(variant: variant, surface: $0) } }) { face in
                item(".\(face.variant), .\(face.surface)") {
                    AlertView(face.variant, title: sample(.title), line: sample(.detail), action: (sample(.action), {})).environment(\.alertSurface, face.surface)
                }
            }
        }
        ComponentSection("2 · content") {
            item("title") { AlertView(title: sample(.title)) }
            item("title, line") { AlertView(title: sample(.title), line: sample(.detail)) }
            item("long title and line") { AlertView(title: [String](repeating: sample(.title), count: 3).joined(separator: " "), line: long) }
            item(".detailLines(2)") { AlertView(title: sample(.title), line: long).detailLines(2) }
            item(".tagged") { AlertView(.info, title: sample(.title), line: sample(.detail)).tagged(sample(.tag)) }
            item(".hint") { AlertView(.warning, title: sample(.title), line: sample(.detail)).hint(sample(.hint)) }
            item(".media") { AlertView(.error, title: sample(.title), line: sample(.detail)).media { AccountMark(tool: "claude", size: 13) } }
            item(".footer") { AlertView(.info, title: sample(.title), line: sample(.detail)).footer { Button(sample(.hint)) {}.buttonStyle(.carrier(.link)) } }
            item("icon:") { AlertView(icon: .lock, title: sample(.title), line: sample(.detail)) }
        }
        ComponentSection("3 · buttons") {
            item("action") { AlertView(title: sample(.title), line: sample(.detail), action: (sample(.action), {})) }
            item("action, other, actionIcon") {
                AlertView(title: sample(.title), line: sample(.detail), action: (sample(.action), {}), other: (sample(.cancel), {}), actionIcon: .refresh)
            }
            item(".dismiss") { AlertView(title: sample(.title), line: sample(.detail)).dismiss(sample(.cancel)) {} }
            item("action, .dismiss") { AlertView(title: sample(.title), line: sample(.detail), action: (sample(.action), {})).dismiss(sample(.cancel)) {} }
            item(".copyDetails") { AlertView(.error, title: sample(.title), line: sample(.detail)).copyDetails {} }
            item(".copyDetails, action") {
                AlertView(.error, title: sample(.title), line: sample(.detail), action: (sample(.action), {}), actionIcon: .refresh).copyDetails {}
            }
            item(".actions (one disabled)") {
                AlertView(title: sample(.title), line: sample(.detail)).actions { Button(sample(.action)) {}.disabled(true) }
            }
            item(".onTap (the text is a button)") { AlertView(icon: .clock, title: sample(.title), line: sample(.detail)).onTap {} }
        }
        ComponentSection("4 · narrow") {
            narrow("the buttons go under") { AlertView(.warning, title: sample(.title), line: sample(.detail), action: (sample(.action), {}), other: (sample(.cancel), {})) }
            narrow(".plain(), two .actions") {
                AlertView(icon: .lock, line: sample(.detail)).actions { ForEach([sample(.action), sample(.hint)], id: \.self) { Button($0) {} } }.plain()
                    .padding(Tokens.Space.s10)
            }
        }
        ComponentSection("5 · .plain()") {
            item("line") { AlertView(.info, line: sample(.detail)).plain().padding(Tokens.Space.s10) }
            item("line, action") { AlertView(icon: .eyeOff, line: sample(.detail), action: (sample(.action), {})).plain().padding(Tokens.Space.s10) }
        }
    }

    private struct Face: Identifiable {
        let variant: AlertVariant
        let surface: AlertSurface
        var id: String { "\(variant) \(surface)" }
    }

    private var long: String { [String](repeating: sample(.detail), count: 3).joined(separator: " ") }

    private func item<Content: View>(_ code: String, @ViewBuilder _ content: () -> Content) -> some View { ComponentSample(code, content: content) }

    private func narrow<Content: View>(_ code: String, @ViewBuilder _ content: () -> Content) -> some View { ComponentSample(code, width: 250, content: content) }
}
#endif
