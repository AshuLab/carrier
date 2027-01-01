#if os(macOS)
import SwiftUI
import Testing

@testable import CarrierCore
@testable import CarrierUI

/// The open view under its first row, in the height it may take.
@MainActor @Suite struct FleetActivityWordsTests {
    private func height(_ epic: FleetActivityContent.Epic, scheme: String = "dev.ashulab.carrier", width: CGFloat) -> CGFloat {
        let view = NSHostingView(rootView: FleetActivityWords(epic, stale: false, scheme: scheme).frame(width: width).fixedSize(horizontal: false, vertical: true))
        return view.fittingSize.height
    }

    private func epic(title: String, lines: Int, line: String, button: String?) -> FleetActivityContent.Epic {
        .init(
            repo: "tienda-web", title: title, titleLines: lines, step: "Needs you", narrow: .symbol("hammer"), tone: .needsYou, line: line,
            button: button.map { .init(title: $0, address: .epic(repo: "acme/tienda-web", issue: 128)) })
    }

    @Test(arguments: ["Answer in Carrier", "Responder en Carrier", "Open the pull request", "Abrir el pull request", "Open in Carrier", "Abrir en Carrier"], [CGFloat(260), 300, 340])
    func withAButtonTheWordsTakeThreeLinesAtMost(button: String, width: CGFloat) {
        let long = String(repeating: "¿Guardar la tarjeta para la próxima vez? ", count: 12)
        let question = height(epic(title: long, lines: 2, line: long, button: button), width: width), stop = height(epic(title: long, lines: 1, line: long, button: button), width: width)
        #expect(max(question, stop) <= 130)
        // two lines are there to read
        #expect(question > height(epic(title: "a", lines: 2, line: "a", button: button), width: width) + 15)
        #expect(stop > height(epic(title: "a", lines: 1, line: "a", button: button), width: width) + 12)
    }

    @Test func theButtonIsThereOnlyWithAnAddressToOpen() {
        let with = epic(title: "a", lines: 1, line: "a", button: "Open"), without = epic(title: "a", lines: 1, line: "a", button: nil)
        #expect(height(with, width: 300) == height(without, width: 300) + 50)
        #expect(height(with, scheme: "", width: 300) == height(without, width: 300))
    }
}
#endif
