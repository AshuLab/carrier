import Foundation

/// Runs the context sources off the main thread for one session and hands back the newest result.
/// Requests that arrive while a read runs are coalesced into one more read; results of older requests are dropped.
final class ContextProbe {
    private let sources: [ContextSource]
    private let queue = DispatchQueue(label: "CarrierTerminal.context", qos: .utility)
    /// Main-thread state: what was asked last and whether a read is running.
    private var running = false
    private var next: (input: ContextInput, chips: Set<ContextChip>)?
    private var deliver: (PromptContext) -> Void = { _ in }

    init(sources: [ContextSource] = [NodeVersionSource(), GitStatusSource()]) {
        self.sources = sources
    }

    /// Main thread. `deliver` runs on the main thread with each result.
    func request(_ input: ContextInput, chips: Set<ContextChip>, deliver: @escaping (PromptContext) -> Void) {
        self.deliver = deliver
        next = (input, chips)
        startIfIdle()
    }

    private func startIfIdle() {
        guard running == false, let (input, chips) = next else { return }
        next = nil
        running = true
        let wanted = sources.filter { $0.chips.isDisjoint(with: chips) == false }
        queue.async { [weak self] in
            var context = PromptContext()
            for source in wanted { source.read(input, into: &context) }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                running = false
                // A newer request supersedes this result: read again instead of showing something stale.
                if next == nil { deliver(context) }
                startIfIdle()
            }
        }
    }
}
