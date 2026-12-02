/// A repository's state, from one `git status --porcelain=v2 --branch`.
public struct GitStatus: Equatable, Sendable {
    /// The branch, or the first 7 characters of the commit when detached.
    public var branch: String
    public var isDetached: Bool
    /// Files changed, staged or untracked.
    public var changes: Int
    /// Commits ahead of and behind the upstream; nil without one.
    public var ahead: Int?
    public var behind: Int?

    public init(branch: String, isDetached: Bool = false, changes: Int = 0, ahead: Int? = nil, behind: Int? = nil) {
        self.branch = branch; self.isDetached = isDetached; self.changes = changes; self.ahead = ahead; self.behind = behind
    }

    /// Parses the porcelain v2 output; nil when it is not a repository's.
    static func parse(_ output: String) -> GitStatus? {
        var head: String?, oid: String?, ahead: Int?, behind: Int?
        var changes = 0
        for line in output.split(separator: "\n", omittingEmptySubsequences: true) {
            guard line.hasPrefix("# ") else { changes += 1; continue }
            let fields = line.dropFirst(2).split(separator: " ")
            guard let key = fields.first else { continue }
            switch key {
            case "branch.head": head = fields.dropFirst().joined(separator: " ")
            case "branch.oid": oid = fields.count > 1 ? String(fields[1]) : nil
            case "branch.ab" where fields.count == 3:
                ahead = Int(fields[1].dropFirst())
                behind = Int(fields[2].dropFirst())
            default: break
            }
        }
        guard let head else { return nil }
        if head == "(detached)" {
            let short = oid.map { String($0.prefix(7)) } ?? "detached"
            return GitStatus(branch: short, isDetached: true, changes: changes, ahead: ahead, behind: behind)
        }
        return GitStatus(branch: head, changes: changes, ahead: ahead, behind: behind)
    }
}
