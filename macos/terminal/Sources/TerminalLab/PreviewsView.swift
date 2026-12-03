import CarrierTerminal
import SwiftUI

/// Every scene of `TerminalPreview` for the lab's configuration, with the simulations to switch on, and each scene again as a thumbnail.
/// It reads the same configuration as the panes, so the settings panel changes what it draws.
struct PreviewsView: View {
    let configuration: TerminalConfiguration
    @State private var simulation = PreviewSimulation()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                controls
                ForEach(PreviewScene.allCases, id: \.self) { scene in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(scene.rawValue).font(.headline)
                        HStack(alignment: .top, spacing: 16) {
                            TerminalPreview(configuration: configuration, scene: scene, simulation: simulation)
                            TerminalPreview(configuration: configuration, scene: scene, simulation: simulation, size: CGSize(width: 160, height: 100))
                        }
                    }
                }
            }
            .padding()
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Simulations").font(.headline)
            HStack(spacing: 16) {
                Toggle("Pointer over a block", isOn: $simulation.pointerOverBlock)
                Toggle("Command running", isOn: $simulation.runningCommand)
                Toggle("Empty list", isOn: $simulation.emptyList)
                Toggle("Window without focus", isOn: $simulation.windowWithoutFocus)
                Toggle("Translucent window", isOn: $simulation.translucentWindow)
            }
            HStack(spacing: 16) {
                Picker("List", selection: $simulation.list) {
                    ForEach(PreviewList.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .frame(width: 200)
                HStack {
                    Text("Pane width")
                    Slider(value: $simulation.paneWidth, in: PreviewSimulation.paneWidthRange)
                    Text("\(Int(simulation.paneWidth))")
                }
                .frame(width: 320)
            }
        }
    }
}
