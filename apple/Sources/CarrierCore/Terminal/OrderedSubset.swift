import Foundation

/// The rules of a list a person orders and switches items of (Settings › Terminal's context chips and fallback fonts): the items that are on, in their order.
/// Pure and shared, so each list the page draws this way follows the same rules and the rules have one test.
public enum OrderedSubset {
    /// The items with each one once, in its first place.
    public static func cleaned<Item: Hashable>(_ items: [Item]) -> [Item] {
        var seen = Set<Item>()
        return items.filter { seen.insert($0).inserted }
    }

    /// An item that is on goes off, one that is not goes on at the end.
    public static func toggling<Item: Hashable>(_ item: Item, in items: [Item]) -> [Item] {
        let items = cleaned(items)
        return items.contains(item) ? items.filter { $0 != item } : items + [item]
    }

    /// An item that is on, one place earlier (`-1`) or later (`1`); any other item or an end of the list changes nothing.
    public static func moving<Item: Hashable>(_ item: Item, by step: Int, in items: [Item]) -> [Item] {
        var items = cleaned(items)
        guard let index = items.firstIndex(of: item), items.indices.contains(index + step) else { return items }
        items.swapAt(index, index + step)
        return items
    }
}
