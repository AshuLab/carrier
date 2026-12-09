import Foundation

/// A formula in Unicode: the signs and Greek letters by their names, fractions, roots, powers and indexes. ponytail: not typesetting, a formula stays on one
/// line and what has no Unicode form keeps `^(…)` or its name; a typesetting package if formulas matter that much.
func mathText(_ formula: String) -> String {
    var text = formula
    for (pattern, replacement) in [
        ("\\\\(?:left|right|displaystyle)", ""), ("\\\\(?:text|mathrm|mathbf|operatorname)\\{([^{}]*)\\}", "$1"), ("\\\\[,;:!]", " "), ("\\\\\\\\", "\n"),
    ] { text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression) }
    // the innermost first, so a fraction under a root comes out
    for _ in 0..<4 {
        text = text.replacingOccurrences(of: "\\\\[dt]?frac\\{([^{}]*)\\}\\{([^{}]*)\\}", with: "($1)/($2)", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\\\sqrt\\{([^{}]*)\\}", with: "√($1)", options: .regularExpression)
    }
    // the longest name first, so `\inf` is not read inside `\infty`
    for (name, sign) in mathSigns.sorted(by: { $0.key.count > $1.key.count }) {
        text = text.replacingOccurrences(of: "\\\\\(name)(?![a-zA-Z])", with: sign, options: .regularExpression)
    }
    text = text.replacingOccurrences(of: "\\(([\\p{L}\\p{N}])\\)", with: "$1", options: .regularExpression)
    text = raised(text, mark: "^", with: superscripts)
    text = raised(text, mark: "_", with: subscripts)
    return text.replacingOccurrences(of: "\\{([^{}]*)\\}", with: "$1", options: .regularExpression).trimmingCharacters(in: .whitespaces)
}

/// The digits of a footnote mark, raised.
func superscript(_ text: String) -> String { String(text.map { superscripts[$0] ?? $0 }) }

private func raised(_ text: String, mark: Character, with signs: [Character: Character]) -> String {
    var out = ""
    var rest = text[...]
    while let at = rest.firstIndex(of: mark) {
        out += rest[..<at]
        var after = rest[rest.index(after: at)...]
        let part: Substring
        if after.first == "{", let close = after.firstIndex(of: "}") {
            part = after[after.index(after: after.startIndex)..<close]
            after = after[after.index(after: close)...]
        } else {
            part = after.prefix(1)
            after = after.dropFirst(part.count)
        }
        if part.isEmpty == false, part.allSatisfy({ signs[$0] != nil }) {
            out += String(part.map { signs[$0]! })
        } else {
            out += part.count > 1 ? "\(mark)(\(part))" : "\(mark)\(part)"
        }
        rest = after
    }
    return out + rest
}

private let superscripts: [Character: Character] = Dictionary(uniqueKeysWithValues: zip("0123456789+-=()nix", "⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁼⁽⁾ⁿⁱˣ"))
private let subscripts: [Character: Character] = Dictionary(uniqueKeysWithValues: zip("0123456789+-=()aeoxijn", "₀₁₂₃₄₅₆₇₈₉₊₋₌₍₎ₐₑₒₓᵢⱼₙ"))

private let mathSigns = [
    "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε", "theta": "θ", "lambda": "λ", "mu": "μ", "pi": "π", "rho": "ρ", "sigma": "σ", "tau": "τ",
    "phi": "φ", "omega": "ω", "Delta": "Δ", "Gamma": "Γ", "Lambda": "Λ", "Sigma": "Σ", "Phi": "Φ", "Omega": "Ω", "Pi": "Π",
    "sum": "∑", "prod": "∏", "int": "∫", "partial": "∂", "nabla": "∇", "infty": "∞", "cdot": "·", "times": "×", "div": "÷", "pm": "±", "le": "≤", "leq": "≤",
    "ge": "≥", "geq": "≥", "ne": "≠", "neq": "≠", "approx": "≈", "equiv": "≡", "sim": "∼", "propto": "∝", "to": "→", "rightarrow": "→", "leftarrow": "←",
    "Rightarrow": "⇒", "Leftrightarrow": "⇔", "mapsto": "↦", "in": "∈", "notin": "∉", "subset": "⊂", "subseteq": "⊆", "cup": "∪", "cap": "∩", "forall": "∀",
    "exists": "∃", "emptyset": "∅", "ldots": "…", "dots": "…", "cdots": "⋯", "log": "log", "ln": "ln", "max": "max", "min": "min", "lim": "lim", "sin": "sin",
    "cos": "cos", "tan": "tan", "quad": "  ", "qquad": "    ", "lfloor": "⌊", "rfloor": "⌋", "lceil": "⌈", "rceil": "⌉",
]
