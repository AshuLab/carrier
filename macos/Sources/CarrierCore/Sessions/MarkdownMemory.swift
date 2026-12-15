import Foundation

/// The parse of the messages that ended, by their text: a row that comes back on screen, or a view made again, does not read a message twice.
/// What is still being written changes on every update, so it is read each time and never kept. When full, the one used longest ago goes.
public final class MarkdownMemory: @unchecked Sendable {
    public static let shared = MarkdownMemory(capacity: 256)

    private let capacity: Int
    private let lock = NSLock()
    private var blocks: [String: [MarkdownBlock]] = [:]
    /// Least recently used first. ponytail: a move is O(capacity); a linked list if the capacity ever grows past a few thousand.
    private var order: [String] = []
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
        defer { lock.unlock() }
        if let known = blocks[text] {
            order.removeAll { $0 == text }
            order.append(text)
            return known
        }
        reads += 1
        let fresh = markdownBlocks(text)
        blocks[text] = fresh
        order.append(text)
        if order.count > capacity { blocks[order.removeFirst()] = nil }
        return fresh
    }
}
