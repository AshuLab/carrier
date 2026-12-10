import AppKit
@testable import Carrier
import Testing

@MainActor
@Test func aValidDiagramRendersWithAltTextInBothSchemes() {
    let source = "flowchart TD\n  A[Start] --> B[End]"
    for dark in [false, true] {
        let image = mermaidImage(source, dark: dark, accent: .systemBlue)
        #expect(image != nil)
        #expect((image?.size.width ?? 0) > 0)
        #expect((image?.size.height ?? 0) > 0)
        #expect((image?.accessibilityDescription ?? "").isEmpty == false)
    }
}

@MainActor
@Test func aSafeSpacedPipeSubgraphRendersWithoutCrashing() {
    let source = "flowchart TD\n  subgraph \"Auth | Billing\"\n    A --> B\n  end\n  X --> A"
    #expect(mermaidImage(source, dark: false, accent: .systemBlue) != nil)
}

@MainActor
@Test(arguments: [
    "not a mermaid diagram at all",
    "flowchart TD\nB-->C\nsubgraph a|b\nC\nend",
    "flowchart TD\nB-->C\nsubgraph \"a[x]|b\"\nC\nend",
    "sequenceDiagram\nautonumber 9223372036854775807\nA->>B: x\nB->>A: y",
])
func invalidOrFilteredDiagramsReturnNil(source: String) {
    #expect(mermaidImage(source, dark: false, accent: .systemBlue) == nil)
}
