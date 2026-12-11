import CarrierCore

/// A message as the box makes it: what was typed, then each pasted text in its block, as if they had been pasted after it.
func messageWithPastes(_ text: String, pastes: [String]) -> String {
    guard pastes.isEmpty == false else { return text }
    return (text.isEmpty ? "" : text + "\n\n") + pastes.map(pastedBlock).joined(separator: "\n\n")
}
