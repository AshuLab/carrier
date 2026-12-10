import CarrierCore
import Foundation
import Testing

@Test func aDiagramTooBigToLayOutAtOnceStaysCode() {
    #expect(isDrawableDiagram("flowchart TD\n  A --> B"))
    #expect(isDrawableDiagram("classDiagram\n" + String(repeating: "A <|-- B\n", count: 300)) == false)
    #expect(isDrawableDiagram("flowchart TD\n  A[" + String(repeating: "x", count: 9_000) + "]") == false)
}

// each of these ends the process when MermaidKit draws it
@Test(arguments: [
    "sequenceDiagram\nautonumber 9223372036854775807\nA->>B: x\nB->>A: y",
    "sequenceDiagram\nautonumber 1 9223372036854775807\nA->>B: x\nB->>A: y\nA->>B: z",
    "flowchart TD\nB-->C\nsubgraph a|b\nC\nend",
    "flowchart TD\nB-->C\nsubgraph |a\nC\nend",
    "flowchart TD\nB-->C\nsubgraph a|b[T]\nC\nend",
    "flowchart TD\nB-->C\nsubgraph a | b [T]\nC\nend",
    "flowchart TD\nB-->C\nsubgraph \"a|b\"\nC\nend",
    "flowchart TD\nB-->C\nsubgraph \"a[x]|b\"\nC\nend",
    "flowchart TD\nB-->C\nsubgraph \"a | b\" [T]\nC\nend",
    "flowchart TD\nB-->C\nsubgraph |a|\nC\nend",
    "flowchart TD\nB-->C\nsubgraph a||b\nC\nend",
    "flowchart TD\nB-->C\nsubgraph \"|a|\"\nC\nend",
    "flowchart TD; B-->C; subgraph ||; C; end",
    "architecture-beta\nservice a(server)[A]\na --> :",
    "architecture-beta\nservice a(server)[A]\n<: -- a",
    "architecture-beta\nservice a(server)[A]\na -- ::",
])
func aDiagramThatWouldCrashTheLibraryStaysCode(source: String) {
    #expect(isDrawableDiagram(source) == false)
}

@Test(arguments: [
    "sequenceDiagram\nautonumber 10 5\nA->>B: x",
    "flowchart TD\nA -->|yes| B\nB -->|no| A",
    "flowchart TD\nsubgraph\n  A -->|yes| B\nend",
    "flowchart TD\nsubgraph s[a|b|c]\nC\nend",
    "flowchart TD\nsubgraph \"Auth | Billing\"\n  A --> B\nend",
    "architecture-beta\nservice a(server)[A]\nservice b(server)[B]\na:R --> L:b",
    "classDiagram\nA -- B : has",
    "erDiagram\nREPO ||--o{ EPIC : has",
])
func whatLooksLikeThoseButIsFineIsDrawn(source: String) {
    #expect(isDrawableDiagram(source))
}

@Test func aDiagramOpensFittedAndZoomsOnlyAsFarAsItCanBeDrawn() {
    let room = CGSize(width: 800, height: 500)
    let small = diagramZoom(of: CGSize(width: 200, height: 100), in: room)
    #expect(small.fitted == 2)
    #expect(small.range == 0.25...4)
    let huge = diagramZoom(of: CGSize(width: 4_000, height: 1_000), in: room)
    #expect(huge.fitted == 0.2)
    #expect(huge.range == 0.2...2)
    let degenerate = diagramZoom(of: .zero, in: room)
    #expect(degenerate.fitted == 1)
    #expect(degenerate.range == 0.25...4)
    let emptyRoom = diagramZoom(of: CGSize(width: 200, height: 100), in: CGSize(width: 0, height: -10))
    #expect(emptyRoom.fitted == 1)
    #expect(emptyRoom.range == 0.25...4)
}
