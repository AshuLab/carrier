import Foundation

// The identity icon of a file (docs/specs/macos-app-redesign.md, story 45), in the set the person chose in Appearance. Each set is
// bundled as SVGs in a folder of `Resources`, with its licence and its own table of which file wears which
// (`scripts/update-file-icons.mjs`). Anything it does not cover gets the symbol of its category. `fileIcon` is the one entry point;
// the view only draws what it returns.

public enum FileIconSet: String, CaseIterable, Sendable {
    case material, catppuccin, symbols, charmed

    public static let defaultSet = Preference.appearanceFileIconSet.defaultValue

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .material: Copy.choiceFileIconSetMaterial(bundle: bundle, locale: locale)
        case .catppuccin: Copy.choiceFileIconSetCatppuccin(bundle: bundle, locale: locale)
        case .symbols: Copy.choiceFileIconSetSymbols(bundle: bundle, locale: locale)
        case .charmed: Copy.choiceFileIconSetCharmed(bundle: bundle, locale: locale)
        }
    }

    /// The saved set; the default while none was saved or the saved one is not one of these.
    public static func stored(in defaults: UserDefaults = .standard) -> FileIconSet {
        AppPreferences(defaults: defaults).value(Preference.appearanceFileIconSet)
    }

    var folder: String {
        switch self {
        case .material: "FileIcons"
        case .catppuccin: "CatppuccinIcons"
        case .symbols: "SymbolsIcons"
        case .charmed: "CharmedIcons"
        }
    }

    /// The upstream licence text that ships with the icons, inside the app bundle.
    public var licenceURL: URL? { carrierResources.url(forResource: "LICENSE", withExtension: nil, subdirectory: folder) }
}

public enum FileIcon: Equatable {
    /// An SVG inside the bundle, by the name its set gives it.
    case bundled(name: String, url: URL)
    case symbol(AppIcon)
}

private struct IconTable: Decodable {
    var fileExtensions: [String: String]
    var fileNames: [String: String]
    var folderNames: [String: String]
    /// The icon of a folder whose name the set does not know.
    var folder: String
}

private let iconTables: [FileIconSet: IconTable] = Dictionary(
    uniqueKeysWithValues: FileIconSet.allCases.map { set in
        let table = carrierResources.url(forResource: "icons", withExtension: "json", subdirectory: set.folder)
            .flatMap { try? JSONDecoder().decode(IconTable.self, from: Data(contentsOf: $0)) }
        return (set, table ?? IconTable(fileExtensions: [:], fileNames: [:], folderNames: [:], folder: ""))
    })

/// The name of the bundled icon for a path, or nil when the set does not cover it. A path that ends in `/` is a folder, which
/// always has one. Names are not case sensitive.
public func bundledIconName(_ path: String, in set: FileIconSet = .material) -> String? {
    let parts = path.lowercased().split(separator: "/").map(String.init)
    guard let name = parts.last, let table = iconTables[set] else { return nil }
    if path.hasSuffix("/") { return table.folderNames[name] ?? table.folder }
    // a few are known with their folder (`.github/dependabot.yml`), which says more than the name alone
    if parts.count > 1, let known = table.fileNames[parts.suffix(2).joined(separator: "/")] { return known }
    if let known = table.fileNames[name] { return known }
    // the longest extension first: `a.test.ts` is a test before it is TypeScript
    var rest = Substring(name)
    while let dot = rest.firstIndex(of: ".") {
        rest = rest[rest.index(after: dot)...]
        if let known = table.fileExtensions[String(rest)] { return known }
    }
    return nil
}

/// The icon of a path: the bundled one when the set has one, else its category's symbol.
public func fileIcon(_ path: String, in set: FileIconSet = .material) -> FileIcon {
    if let name = bundledIconName(path, in: set), let url = bundledIconURL(name, in: set) { return .bundled(name: name, url: url) }
    return .symbol(fileCategory(path).symbol)
}

/// The bundle is asked for an icon's file the first time only; a name it does not have is remembered too.
private func bundledIconURL(_ name: String, in set: FileIconSet) -> URL? {
    let key = "\(set.folder)/\(name)"
    iconURLs.lock.lock()
    defer { iconURLs.lock.unlock() }
    if let known = iconURLs.byName[key] { return known }
    let url = carrierResources.url(forResource: name, withExtension: "svg", subdirectory: set.folder)
    iconURLs.byName[key] = .some(url)
    return url
}

private let iconURLs = IconURLs()

private final class IconURLs: @unchecked Sendable {
    let lock = NSLock()
    var byName: [String: URL?] = [:]
}

/// Where `text` names a file, with the path it names and the name as it was written, the `:line` after it included (`path` leaves that out): a known extension, or a name that
/// is a file's without one. With `whole` (a code span) only a text that is a file name and nothing else counts, so a command keeps no icon; there a folder counts too, written with its `/`.
public func fileMentions(in text: String, whole: Bool = false) -> [(range: Range<String.Index>, path: String, name: String)] {
    fileToken.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
        guard var range = Range(match.range(at: 1), in: text), let all = Range(match.range, in: text) else { return nil }
        let written = range.upperBound
        // the full stop of the sentence is not part of the name
        while text[range].hasSuffix(".") { range = range.lowerBound..<text.index(before: range.upperBound) }
        let path = String(text[range])
        if whole, all != text.startIndex..<text.endIndex { return nil }
        // `res.json()` calls something
        guard text[all.upperBound...].hasPrefix("(") == false, namesFile(path) || (whole && namesFolder(path)) else { return nil }
        // `:42` goes with the name unless a full stop came off it first
        return (range, path, path + (range.upperBound == written ? text[written..<all.upperBound] : ""))
    }
}

/// `src/`, not `//` or `~/`. In running text `and/or/` is not a folder, so only a code span asks.
private func namesFolder(_ path: String) -> Bool { path.hasSuffix("/") && path.contains(where: \.isLetter) }

private func namesFile(_ path: String) -> Bool {
    let name = path.split(separator: "/").last.map(String.init) ?? ""
    if bareFileNames.contains(name) { return true }
    guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return false }
    let ending = name[name.index(after: dot)...].lowercased()
    guard isFileExtension(ending) else { return false }
    if path.contains("/") { return true }
    // alone, `self.lock` and `process.env` are code, and Node.js is not a file
    return codeLikeExtensions.contains(ending) == false && (ending == "js" && name.first?.isUppercase == true) == false
}

private let fileToken = try! NSRegularExpression(pattern: "(?<![\\w@~.+/\\-])([\\w@~.+/\\-\\[\\]]+)(?::\\d+(?:[:\\-]\\d+)?)?")
private let codeLikeExtensions: Set<String> = ["env", "lock", "command"]
private let bareFileNames: Set<String> = ["LICENSE", "Dockerfile", "Makefile", "CODEOWNERS", ".gitignore", ".gitattributes", ".env", ".zshrc", ".bashrc", "yarn.lock", "Cargo.lock", "Gemfile.lock"]
