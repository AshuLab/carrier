import Foundation

/// The kind of file an icon stands for. The system's own file icons are not used (a TypeScript file comes out as a video).
public enum FileCategory: CaseIterable {
    case code, data, text, image, style, shell, lock, test, other

    /// The one place that says which symbol each category gets, so the source can be replaced later (story 45).
    public var symbol: AppIcon {
        switch self {
        case .code: .code
        case .data: .braces
        case .text: .fileText
        case .image: .photo
        case .style: .brush
        case .shell: .terminal
        case .lock: .lock
        case .test: .sealCheck
        case .other: .file
        }
    }
}

private let categoryByExtension: [String: FileCategory] = {
    let table: [FileCategory: [String]] = [
        .code: ["ts", "tsx", "js", "jsx", "mjs", "cjs", "swift", "py", "rb", "go", "rs", "java", "kt", "c", "h", "cpp", "hpp", "cs", "php", "html", "vue", "svelte"],
        .data: ["json", "yml", "yaml", "toml", "xml", "plist", "ini", "cfg", "conf", "env", "csv", "sql", "prisma"],
        .text: ["md", "mdx", "markdown", "txt", "rst"],
        .image: ["png", "jpg", "jpeg", "gif", "svg", "webp", "ico", "heic"],
        .style: ["css", "scss", "sass", "less"],
        .shell: ["sh", "bash", "zsh", "fish", "command"],
        .lock: ["lock"],
    ]
    return Dictionary(uniqueKeysWithValues: table.flatMap { category, extensions in extensions.map { ($0, category) } })
}()

func isFileExtension(_ ending: String) -> Bool { categoryByExtension[ending] != nil }

/// Files without an extension, and dotfiles, by their whole (lower-case) name.
private let categoryByName: [String: FileCategory] = [
    "dockerfile": .data, "makefile": .shell,
    "package-lock.json": .lock, "pnpm-lock.yaml": .lock,
    ".env": .data, ".zshrc": .shell, ".bashrc": .shell, ".zprofile": .shell, ".profile": .shell,
]

/// The category of a path, from its name alone. Names are not case sensitive.
public func fileCategory(_ path: String) -> FileCategory {
    let parts = path.lowercased().split(separator: "/").map(String.init)
    guard let name = parts.last else { return .other }
    if let known = categoryByName[name] { return known }
    let stem = name.split(separator: ".").first.map(String.init) ?? name
    let isTest =
        name.contains(".test.") || name.contains(".spec.") || stem.hasSuffix("_test") || stem.hasPrefix("test_")
        || parts.dropLast().contains { $0 == "tests" || $0 == "__tests__" }
    if isTest { return .test }
    // A leading dot is part of the name, not an extension: `.gitignore` has none.
    guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return .other }
    return categoryByExtension[String(name[name.index(after: dot)...])] ?? .other
}
