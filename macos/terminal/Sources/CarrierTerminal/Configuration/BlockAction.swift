/// What a person can do with a command block, once: the right-click menu lists them all and the bar over the block shows Copy Output and Run Again.
/// Adding one: a case here, its rule in `BlockControls.actions`, its words in `BlockActionStrings`, its row in docs/configuration.md.
public enum BlockAction: String, CaseIterable, Codable, Sendable {
    case copyCommand, copyOutput, selectOutput, runAgain
}
