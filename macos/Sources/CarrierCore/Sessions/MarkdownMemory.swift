import Foundation

/// The parse of the messages that ended, by their text: a row that comes back on screen, or a view made again, does not read a message twice.
/// What is still being written changes on every update, so it is read each time and never kept. When full, the one used longest ago goes.
public final class MarkdownMemory: @unchecked Sendable {
    public static let shared = MarkdownMemory(capacity: 256)

    private let capacity: Int
    private let lock = NSLock()
    /// Each text with the tick of its last use, so a hit costs a write and not a move; a miss that finds the memory full looks for the least tick.
    /// ponytail: that look is O(capacity) and only a miss pays it, beside a parse; a linked list if the capacity ever grows past a few thousand.
    private var blocks: [String: (blocks: [MarkdownBlock], used: Int)] = [:]
    private var tick = 0
    /// How many texts were read, for the tests.
    public var parses: Int {
        lock.lock()
        defer { lock.unlock() }
        return reads
    }
    private var reads = 0

    public init(capacity: Int) { self.capacity = max(1, capacity) }

    public func blocks(of text: String, ended: Bool) -> [MarkdownBlock] {
        guard ended else {
            lock.lock()
            reads += 1
            lock.unlock()
            return markdownBlocks(text)
        }
        lock.lock()
        tick += 1
        if let known = blocks[text] {
            blocks[text]?.used = tick
            lock.unlock()
            return known.blocks
        }
        reads += 1
        lock.unlock()
        // the parse runs outside the lock: two views that ask for the same new text at once read it twice, and the second keeps the same result
        let fresh = markdownBlocks(text)
        lock.lock()
        defer { lock.unlock() }
        tick += 1
        blocks[text] = (fresh, tick)
        if blocks.count > capacity, let oldest = blocks.min(by: { $0.value.used < $1.value.used })?.key { blocks[oldest] = nil }
        return fresh
    }
}
