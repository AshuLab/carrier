import Foundation
import Testing
@testable import CarrierCore

@Test(arguments: [
    ("src/app.ts", "typescript"), ("src/View.tsx", "react_ts"), ("a.js", "javascript"), ("a.mjs", "javascript"),
    ("data.json", "json"), ("notes.md", "markdown"), ("ci/build.yml", "yaml"), ("ci/build.yaml", "yaml"),
    ("app.css", "css"), ("index.html", "html"), ("a/b/View.swift", "swift"), ("tool.py", "python"), ("main.go", "go"),
    ("lib.rs", "rust"), ("scripts/run.sh", "console"), ("schema.sql", "database"), ("schema.prisma", "prisma"),
    ("Cargo.lock", "lock"), ("pnpm-lock.yaml", "pnpm"), ("package.json", "nodejs"),
    ("Dockerfile", "docker"), ("logo.png", "image"), ("photo.JPG", "image"), ("icon.svg", "svg"),
    // a whole name beats the extension, the longest extension beats the shorter one, a dotfile is known too
    ("README.md", "readme"), ("src/token.test.ts", "test-ts"), (".gitignore", "git"), ("LICENSE", "license"), (".env", "tune"),
    ("App.rb", "ruby"), ("Main.kt", "kotlin"), ("data.toml", "toml"),
    // an icon whose upstream file is a clone
    ("App.svelte.ts", "svelte_ts"),
])
func eachCoveredNameAndExtensionGetsItsBundledIcon(path: String, name: String) throws {
    guard case .bundled(let bundledName, let url) = fileIcon(path) else {
        Issue.record("\(path) got no bundled icon")
        return
    }
    #expect(bundledName == name)
    #expect(FileManager.default.fileExists(atPath: url.path), "\(path): \(url.path)")
}

@Test(arguments: [("archive.xyz", AppIcon.file), ("noextension", .file), ("", .file)])
func anythingElseGetsTheSymbolOfItsCategory(path: String, symbol: AppIcon) {
    #expect(fileIcon(path) == .symbol(symbol))
}

@Test(arguments: [
    ("src/app.ts", "typescript"), ("src/View.tsx", "typescript-react"), ("package.json", "package-json"), ("pnpm-lock.yaml", "pnpm-lock"),
    ("README.md", "readme"), ("Dockerfile", "docker"), (".gitignore", "git"),
])
func theCatppuccinSetNamesItsOwnIcons(path: String, name: String) throws {
    guard case .bundled(let bundledName, let url) = fileIcon(path, in: .catppuccin) else {
        Issue.record("\(path) got no bundled icon")
        return
    }
    #expect(bundledName == name)
    #expect(url.deletingLastPathComponent().lastPathComponent == "CatppuccinIcons")
}

// A folder is a path that ends in `/`; one whose name a set does not know still looks like a folder.
@Test(arguments: [
    (FileIconSet.material, "folder-src", "folder"), (.catppuccin, "folder_src", "_folder"), (.symbols, "folder-orange-code", "folder"), (.charmed, "folder_source", "_folder"),
])
func aFolderGetsItsIconInEverySet(set: FileIconSet, source: String, unknown: String) {
    #expect(bundledIconName("macos/src/", in: set) == source)
    #expect(bundledIconName("zzz-unknown/", in: set) == unknown)
    guard case .bundled = fileIcon("zzz-unknown/", in: set) else {
        Issue.record("no folder icon in \(set)")
        return
    }
}

// Files a theme leaves to the editor's language detection have an icon too.
@Test(arguments: FileIconSet.allCases)
func everySetCoversTheCommonFiles(set: FileIconSet) {
    let files = [
        "a.ts", "a.tsx", "a.js", "a.mts", "a.json", "a.jsonc", "a.md", "a.yml", "a.toml", "a.ini", "a.html", "a.css", "a.vue", "a.svelte",
        "a.swift", "a.py", "a.rb", "a.go", "a.rs", "a.java", "a.c", "a.hpp", "a.php", "a.sh", "a.sql", "a.png", "a.svg", "a.pdf", "a.zip",
        "package.json", "Dockerfile", "Makefile", ".gitignore", ".zshrc",
    ]
    #expect(files.filter { bundledIconName($0, in: set) == nil } == [])
}

@Test func onlyACodeSpanThatIsAFolderAndNothingElseNamesOne() {
    #expect(fileMentions(in: "macos/Sources/", whole: true).map(\.path) == ["macos/Sources/"])
    #expect(fileMentions(in: "look in macos/Sources/ first").isEmpty)
    #expect(fileMentions(in: "//", whole: true).isEmpty)
    #expect(fileMentions(in: "~/", whole: true).isEmpty)
    #expect(fileMentions(in: "cd src/", whole: true).isEmpty)
}

@Test(arguments: [(FileIconSet.material, "Copyright (c) 2025 Material Extensions"), (.catppuccin, "Copyright (c) 2023 Catppuccin"), (.symbols, "Copyright (c) 2020-22 Miguel Solorio"), (.charmed, "Copyright 2024 Littensy")])
func everyIconTheTableOfASetNamesHasItsFileAndItsLicenceShips(set: FileIconSet, copyright: String) throws {
    let url = try #require(carrierResources.url(forResource: "icons", withExtension: "json", subdirectory: set.folder))
    let table = try JSONDecoder().decode(Table.self, from: Data(contentsOf: url))
    let names = Set([table.fileExtensions, table.fileNames, table.folderNames].flatMap(\.values) + [table.folder])
    #expect(names.count > 150)
    for name in names {
        #expect(carrierResources.url(forResource: name, withExtension: "svg", subdirectory: set.folder) != nil, Comment(rawValue: name))
    }
    #expect(try String(contentsOf: #require(set.licenceURL), encoding: .utf8).contains(copyright))
}

private struct Table: Decodable {
    var fileExtensions, fileNames, folderNames: [String: String]
    var folder: String
}
