import Foundation

/// `1.8M`, `702K`, `85`: a count of tokens short enough for a card, a table cell or the line under an answer, with the decimal mark of the locale. It is the one
/// way the app writes a count of tokens (Usage, the chat's footer, the compaction line, a paste's size), so that the same number reads the same everywhere.
public func tokenCount(_ count: Int, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let units: [(Double, Copy.TokenCountUnit)] = [(1e9, .billion), (1e6, .million), (1e3, .thousand)]
    guard let (size, unit) = units.first(where: { Double(count) >= $0.0 }) else { return String(count) }
    var number = String(format: "%.1f", locale: locale, (Double(count) / size * 10).rounded() / 10)
    let whole = (locale.decimalSeparator ?? ".") + "0"
    if number.hasSuffix(whole) { number.removeLast(whole.count) }
    return number + Copy.tokenCountUnit(which: unit, bundle: bundle, locale: locale)
}
