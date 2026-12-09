import Foundation

// The identity icon of a file (docs/specs/macos-app-redesign.md, story 45): a subset of Material Icon Theme (MIT)
// bundled as SVGs in `Resources/FileIcons`, with its licence next to them. Anything it does not cover gets the symbol of
// its category. `fileIcon` is the one entry point; the view only draws what it returns.

public enum FileIcon: Equatable {
    /// An SVG inside the bundle, by the name Material Icon Theme gives it.
    case bundled(name: String, url: URL)
    case symbol(AppIcon)
}

private let iconByExtension: [String: String] = {
    let table: [String: [String]] = [
        "typescript": ["ts"], "react_ts": ["tsx"], "javascript": ["js", "mjs", "cjs"], "react": ["jsx"],
        "json": ["json"], "markdown": ["md", "mdx", "markdown"], "yaml": ["yml", "yaml"], "css": ["css"],
        "html": ["html"], "swift": ["swift"], "python": ["py"], "go": ["go"], "rust": ["rs"],
        "console": ["sh", "bash", "zsh"], "database": ["sql"], "prisma": ["prisma"], "lock": ["lock"],
        "image": ["png", "jpg", "jpeg", "gif", "svg", "webp", "ico", "heic"],
    ]
    return Dictionary(uniqueKeysWithValues: table.flatMap { icon, extensions in extensions.map { ($0, icon) } })
}()

/// By the whole (lower-case) name, before the extension is looked at.
private let iconByName: [String: String] = [
    "dockerfile": "docker", "package-lock.json": "lock", "pnpm-lock.yaml": "lock",
]

/// The name of the bundled icon for a path, from its file name alone, or nil when the set does not cover it.
public func bundledIconName(_ path: String) -> String? {
    let name = path.lowercased().split(separator: "/").last.map(String.init) ?? ""
    if let known = iconByName[name] { return known }
    // A leading dot is part of the name, not an extension: `.gitignore` has none.
    guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return nil }
    return iconByExtension[String(name[name.index(after: dot)...])]
}

/// The icon of a path: the bundled one when there is one, else its category's symbol.
public func fileIcon(_ path: String) -> FileIcon {
    var lookups = 0
    return fileIcon(path, lookups: &lookups)
}

/// `lookups` counts the times the bundle was asked for an icon: once per icon, however many files use it.
func fileIcon(_ path: String, lookups: inout Int) -> FileIcon {
    if let name = bundledIconName(path) {
        if let url = bundledIconURL(name, lookups: &lookups) { return .bundled(name: name, url: url) }
    }
    return .symbol(fileCategory(path).symbol)
}

/// The bundle is asked for an icon's file the first time only; a name it does not have is remembered too.
private func bundledIconURL(_ name: String, lookups: inout Int) -> URL? {
    iconURLs.lock.lock()
    defer { iconURLs.lock.unlock() }
    if let known = iconURLs.byName[name] { return known }
    lookups += 1
    let url = carrierResources.url(forResource: name, withExtension: "svg", subdirectory: "FileIcons")
    iconURLs.byName[name] = .some(url)
    return url
}

private let iconURLs = IconURLs()

private final class IconURLs: @unchecked Sendable {
    let lock = NSLock()
    var byName: [String: URL?] = [:]
}

/// Where `text` names a file, with the path it names (less the `:line` after it): a known extension, or a name that is a file's without one. With `whole`
/// (a code span) only a text that is a file name and nothing else counts, so a command keeps no icon.
public func fileMentions(in text: String, whole: Bool = false) -> [(range: Range<String.Index>, path: String)] {
    fileToken.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
        guard var range = Range(match.range(at: 1), in: text), let all = Range(match.range, in: text) else { return nil }
        // the full stop of the sentence is not part of the name
        while text[range].hasSuffix(".") { range = range.lowerBound..<text.index(before: range.upperBound) }
        let path = String(text[range])
        if whole, all != text.startIndex..<text.endIndex { return nil }
        // `res.json()` calls something
        guard text[all.upperBound...].hasPrefix("(") == false, namesFile(path) else { return nil }
        return (range, path)
    }
}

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

/// The upstream licence text that ships with the icons, inside the app bundle.
public var fileIconsLicenceURL: URL? {
    carrierResources.url(forResource: "LICENSE", withExtension: nil, subdirectory: "FileIcons")
}
