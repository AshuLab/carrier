import Foundation

/// What the Pieces gallery (`PiecesGalleryView`, only under `--fixture`) draws the pieces with that is not words: code, paths, numbers and names of
/// tools, made up. Its words (the sentences the pieces show, the names of their states) are copy keys read through `Copy` (`pieceSample`,
/// `pieceState`, `piecesKind`), so the gallery reads in the language of the app like any other page.
public enum PiecesGalleryData {
    public static let path = "/Users/dev/carrier/macos/Sources"
    public static let branch = "feat/the-pieces-gallery"
    public static let file = "Parser.swift"
    public static let initials = "CA"
    public static let symbol = "star.fill"
    public static let count = "3"
    public static let number = 12
    public static let pullRequest = 1189
    public static let link = URL(string: "https://github.com/AshuLab/carrier/pull/1189")!
    /// Names of hosts, the second one longer than a pill has room for.
    public static let hostName = "Mac Studio"
    public static let longHostName = "build-box-linux-runner-eu-west-3"
    public static let tools = ["claude", "codex", "antigravity"]
    /// A tool the app has no mark for: its first letter is drawn.
    public static let unknownTool = "unknown"
    public static let chips = ["claude", "codex", "main", "v1.2.3", "pnpm", "feat/login", "macos"]
    /// A command's output: the first line red when it failed.
    public static let lines = ["error: expected 3 but got 4", "  at src/parser.ts:12:5", "  at src/main.ts:40:1"]

    public static let icons: [AppIcon] = [.search, .copy, .check, .archive, .clock, .code]

    public static let code = """
        // reads a value
        func read(_ text: String) -> Int {
            let value = Int(text) ?? 0
            return value + 42
        }
        """

    public static let diff = """
        --- a/Parser.swift
        +++ b/Parser.swift
        @@ -1,4 +1,4 @@
         func read(_ text: String) -> Int {
        -    let value = Int(text)
        +    let value = Int(text) ?? 0
             return value
         }
        """

    public static let diagram = """
        flowchart TD
          A[Epic ready] --> B[Engine claims it]
          B --> C[Author: ship]
          C --> D{Reviewer approves?}
          D -- no --> C
          D -- yes --> E[ready-for-test]
          C -- stuck --> F[needs-human]
        """

    public static let brokenDiagram = "flowchart TD\n  A[Epic ready --> B[Engine"

    /// Longer than a block shows before it folds.
    public static let longCode = (1...40).map { "let value\($0) = \($0)" }.joined(separator: "\n")

    /// A made-up catalog for the theme gallery: the real themes over and over, each cell numbered so the names differ.
    public static func themeCells(count: Int) -> [ThemeCell] {
        let themes = Theme.allCases
        return (0..<count).map { ThemeCell(id: "cell\($0)", title: "\(themes[$0 % themes.count].title()) \($0 + 1)", theme: themes[$0 % themes.count]) }
    }

    /// The stage the skill picker is drawn for: a publish stage that runs a skill of the person's, with Solve's `code-post` as its default.
    public static let pickerStage = ResolvedStage(stage: RoleSlot.reviewer.stages()[1], skill: StageSkill(name: "team-lint", origin: .role))

    /// A tree of the file explorer: an open folder, a closed one, an ignored file, a link, a name too long for its width, a folder on its way and a cut one.
    public static let fileTree: [FileTreeRow] = [
        FileTreeRow(path: "src", depth: 0, kind: .folder(open: true), holdsChanges: true),
        FileTreeRow(path: "src/sessions", depth: 1, kind: .folder(open: false), holdsChanges: true),
        FileTreeRow(path: "src/index.ts", depth: 1, kind: .file, mark: .modified),
        FileTreeRow(path: ".env.local", depth: 0, kind: .file, ignored: true),
        FileTreeRow(path: "escape", depth: 0, kind: .link),
        FileTreeRow(path: "a-very-long-file-name-that-does-not-fit-in-the-panel.test.ts", depth: 0, kind: .file),
    ]
    /// The flat list of the changed files, one of each mark, cut.
    public static let fileTreeChanged: [FileTreeRow] = changedFileRows(SessionChanges(files: [
        SessionChange(path: "README.md", status: .modified), SessionChange(path: "src/sessions/explorer.ts", status: .added),
        SessionChange(path: "notes.txt", status: .untracked), SessionChange(path: "docs/old-notes.md", status: .deleted),
    ], total: 2431, truncated: true))
    /// The files a search by name found, best first, one of them changed, cut at the end.
    public static let fileTreeFound: [FileTreeRow] = fileSearchRows(
        ["src/sessions/explorer.ts", "src/sessions/explorer.test.ts", "docs/specs/file-explorer.md", "explorer.config"], cut: true, changes: [SessionChange(path: "src/sessions/explorer.ts", status: .modified)])
    public static let fileTreeLoading: [FileTreeRow] = [FileTreeRow(path: "src", depth: 0, kind: .folder(open: true)), FileTreeRow(path: "src", depth: 1, kind: .loading)]
    public static let fileTreeCut: [FileTreeRow] = [FileTreeRow(path: "part-2000.json", depth: 0, kind: .file), FileTreeRow(path: "", depth: 0, kind: .cut(shown: 2000))]

    /// The rows of a file for the explorer's code view, and of one with a line too long for its width.
    public static let codeLines = CarrierCore.codeLines(code, path: "read.swift")
    /// Where "value" is in `codeLines`: three places, for the code view's find.
    public static let codeMatches = findMatches("value", in: codeLines)
    public static let codeLinesLong = CarrierCore.codeLines(code + "\n// " + String(repeating: "a long line ", count: 12), path: "read.swift", width: 80)

    /// The path of an open file, and a deep one that does not fit its width: the crumbs of both.
    public static let crumbs = breadcrumbs(path: "src/sessions/explorer.ts", root: "carrier")
    public static let crumbsDeep = breadcrumbs(path: "docs/guides/getting-started/a-long-chapter-name-about-setting-up-the-panel.md", root: "carrier")

    /// A folder's entries: a folder, a link to one, an ignored file, a name too long for its width and an empty file.
    public static let folderEntries = [
        SessionEntry(name: "sessions", kind: .folder, size: 96, modifiedAt: 1_765_540_800_000),
        SessionEntry(name: "linked-docs", kind: .link, size: 4, modifiedAt: 1_765_540_800_000, folder: true),
        SessionEntry(name: ".env.local", kind: .file, size: 210, modifiedAt: 1_765_540_800_000, ignored: true),
        SessionEntry(name: "a-very-long-file-name-that-does-not-fit-in-the-panel-at-its-width.test.ts", kind: .file, size: 12_400, modifiedAt: 1_765_540_800_000),
        SessionEntry(name: "empty.txt", kind: .file, size: 0, modifiedAt: 1_765_540_800_000),
    ]

    /// A picture of four coloured blocks, 64 by 40 pixels, as the host would send a PNG.
    public static let image: FileImage? = fileImage(SessionFile(
        state: .image, size: 157, mime: "image/png",
        data: "iVBORw0KGgoAAAANSUhEUgAAAEAAAAAoCAYAAABOzvzpAAAAZElEQVR42u3RMRXAIABDQYR1ZkYEIqqJGTmIwAEVkamPG76AXMpqz0naM6uNHlXfFVUAAAAAAAAAAAAAAAAAAAAAAAAAALgM4O8D0gMBAAAAAAAAAAAAAAAAAAAAAAAAALgM4ANF7Jd4Oq0QaQAAAABJRU5ErkJggg=="
    ))

    /// The rows of a file's diff for the explorer: a hunk with removed and added lines, context, a second hunk and a line too long for its width.
    public static let diffRows: [DiffRow] = [
        DiffRow(sign: .hunk, text: "@@ -1,5 +1,6 @@"),
        DiffRow(sign: .context, text: "func read(_ text: String) -> Int {"),
        DiffRow(sign: .removed, text: "    let value = Int(text)"),
        DiffRow(sign: .added, text: "    let value = Int(text) ?? 0"),
        DiffRow(sign: .added, text: "    log(value)"),
        DiffRow(sign: .context, text: "    return value"),
        DiffRow(sign: .context, text: "}"),
        DiffRow(sign: .hunk, text: "@@ -20,3 +21,3 @@"),
        DiffRow(sign: .removed, text: "    // " + String(repeating: "an old comment that goes on ", count: 6)),
        DiffRow(sign: .added, text: "    // a short one"),
    ]

    /// The skills of an account, made up: Solve's, the person's own (one that is off), a plugin's and claude.ai's; or forty of them with names and descriptions as long as they come; `approximate` is the list read from folders because the harness did not answer.
    public static func pickerList(long: Bool = false, approximate: Bool = false) -> SkillListState {
        func skill(_ name: String, _ origin: ListedSkill.Origin, _ description: String, on: Bool = true) -> ListedSkill { ListedSkill(name: name, description: description, origin: origin, on: on) }
        var skills = [
            skill("solve:code-review", .solve, "Adversarially review a PR, a branch or a diff."),
            skill("solve:code-post", .solve, "Publish a review report on the PR."),
            skill("team-lint", .own, "The team's own lint routine."),
            skill("old-notes", .own, "Turned off in this account.", on: false),
            skill("superpowers:brainstorming", .plugin, "Explore the intent before building anything."),
            skill("weekly-report", .claudeAI, "Draft the weekly report from the docs synced from claude.ai."),
        ]
        if long {
            skills += (1...30).map { skill("team-routine-\($0)", .own, "The team's routine number \($0), as it was written down once and kept.") }
            skills.append(skill("write-the-weekly-engineering-update-for-the-whole-company-ok", .own, "Collect what every team shipped this week, group it by product and write the update the whole company reads on Friday, with the numbers that moved and the ones that did not, in plain words."))
        }
        return .read(SkillListReply(harness: "claude", account: "work", skills: skills, approximate: approximate, at: 1_764_750_000_000))
    }
}
