import Foundation
import Testing
@testable import CarrierCore

// What a project takes on disk (docs/specs/projects.md, Scope 13): the words of a size, the Disk column and its sort, the bar and the model that asks the host again.

private let format = TimeFormat(style: .relative, hours: .h24, timeZone: TimeZone(identifier: "UTC")!)
private let now = Date(timeIntervalSince1970: 1_800_000_000)

@Test func theDiskColumnTakesTheHostsFigureByFolderAndAProjectNeverMeasuredOrNotFoundHasNone() {
    let rows = [
        ProjectRow(path: "/p/app", name: "app", repo: nil),
        ProjectRow(path: "/p/new", name: "new", repo: nil),
        ProjectRow(path: "/p/gone", name: "gone", repo: nil, status: .notFound),
        ProjectRow(path: "~/tilde", name: "tilde", repo: nil),
    ]
    let figures = [
        "/p/app": ProjectDiskFigure(folder: "/p/app", bytes: 5_000),
        "/p/gone": ProjectDiskFigure(folder: "/p/gone", bytes: 9_000),
        "/Users/ana/tilde": ProjectDiskFigure(folder: "tilde", bytes: 7_000),
    ]
    #expect(projectsWithDisk(rows, figures: figures, home: "/Users/ana").map(\.diskBytes) == [5_000, nil, nil, 7_000])
}

@Test func theListSortsByDiskBiggestFirstPinnedFirstAndNeverMeasuredLastEitherWay() {
    func row(_ name: String, _ bytes: Int?, pinned: Bool = false) -> ProjectRow {
        var row = ProjectRow(path: "/p/\(name)", name: name, repo: nil, pinned: pinned)
        row.diskBytes = bytes
        return row
    }
    let table = [row("beta", 50), row("alpha", nil), row("gamma", 900), row("delta", 10, pinned: true), row("eps", nil, pinned: true), row("zeta", 50)]
    func names(_ order: ProjectOrder) -> [String] { projectList(table, order: order).map(\.name) }
    // a tie on size falls back to the name
    #expect(names(ProjectOrder(key: .disk, ascending: false)) == ["delta", "eps", "gamma", "beta", "zeta", "alpha"])
    #expect(names(ProjectOrder(key: .disk, ascending: true)) == ["delta", "eps", "beta", "zeta", "gamma", "alpha"])
    // the Sort choice starts Size with the biggest first
    #expect(names(ProjectSortKey.disk.order) == ["delta", "eps", "gamma", "beta", "zeta", "alpha"])
}

@Test func theBarGivesEachFolderItsShareInTheOrderOfTheRowsAndLeavesOutWhatHasNoSize() {
    let reply = ProjectWorktrees(main: .init(path: "/p/app", branch: "main"), worktrees: [
        .init(path: "/w/a", branch: nil, session: nil, lastActiveAt: 0, integration: .pushed),
        .init(path: "/w/empty", branch: nil, session: nil, lastActiveAt: 0, integration: .pushed),
        .init(path: "/w/new", branch: nil, session: nil, lastActiveAt: 0, integration: .pushed),
    ])
    let shares = diskShares(worktreeRows(reply, sizes: ["/p/app": 750, "/w/a": 250, "/w/empty": 0], now: now, format: format, bundle: english.bundle, locale: english.locale))
    #expect(shares == [DiskShare(id: "/p/app", fraction: 0.75), DiskShare(id: "/w/a", fraction: 0.25)])
    #expect(diskShares(worktreeRows(reply, now: now, format: format, bundle: english.bundle, locale: english.locale)).isEmpty)
}

private func temporaryProjects(_ paths: [String]) throws -> (folder: String, file: ProjectsFile) {
    let folder = NSTemporaryDirectory() + "carrier-disk-\(UUID().uuidString)"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    let file = ProjectsFile(folder: folder)
    for path in paths { try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true) }
    for path in paths { try file.add(folder: path) }
    return (folder, file)
}

@MainActor @Test func theListAsksForTheStaleOnesOnceAndThenPollsOnlyWhatTheHostIsMeasuringUntilItHasTheFigure() async throws {
    let base = NSTemporaryDirectory() + "carrier-disk-projects-\(UUID().uuidString)"
    defer { try? FileManager.default.removeItem(atPath: base) }
    let (folder, file) = try temporaryProjects([base + "/app", base + "/notes"])
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let host = CloneHost(writing: folder)
    // a first answer says app is being measured and notes has a figure; later reads find app's
    host.diskAnswer = { folders, refresh in
        if refresh == .stale { return ProjectDiskReply(projects: [.init(folder: folders[0], bytes: nil), .init(folder: folders[1], bytes: 2_000, measuredAt: 5)], measuring: [folders[0]]) }
        return ProjectDiskReply(projects: folders.map { .init(folder: $0, bytes: 9_000_000, measuredAt: 6) })
    }
    let model = projectsModel(host, repo: { _ in nil })
    let following = Task { await model.follow(every: .milliseconds(10)) }
    defer { following.cancel() }
    for _ in 0..<3000 where model.disk[model.rows.first?.path ?? ""]?.bytes != 9_000_000 { try? await Task.sleep(for: .milliseconds(10)) }
    let paths = model.rows.map(\.path)
    #expect(paths.count == 2 && model.disk[paths[0]]?.bytes == 9_000_000 && model.disk[paths[1]]?.bytes == 2_000)
    #expect(model.measuring.isEmpty)
    // the stale ask went once, for every project; the reads that followed were for the one being measured and nothing else
    let asked = host.diskAsked
    #expect(asked.filter { $0.refresh == .stale }.count == 1 && asked[0].folders == paths)
    #expect(asked.dropFirst().allSatisfy { $0.refresh == .read && $0.folders == [paths[0]] })
}

