import Foundation

// The skill the second step of the sheet starts from, for the kind of a stage: the starting skills of docs/writing-a-skill.md ("Starting skills"), which is right where the two differ
// (`SkillTemplatesTests` reads the guide and fails when they do). They are English, and what a person writes in them is theirs: Carrier checks the result, not the words.

/// A starting point for the name, the description and the instructions of a new skill.
public struct SkillTemplate: Equatable, Sendable {
    public let name: String
    public let description: String
    public let instructions: String
}

extension SkillStage {
    /// The template for this stage's kind: ship, fix, review and post (the Lead reviewer's stages are a review and a post).
    public var template: SkillTemplate {
        switch self {
        case .ship:
            SkillTemplate(
                name: "my-ship", description: "Build an epic's slices in its own worktree and leave one final pull request open.",
                instructions: """
                You are given an epic issue number.

                1. Read the epic and its sub-issues with `gh issue view`.
                   [Add here where else your specs live: docs, ADRs, design files.]
                2. In your clone, create a linked git worktree on a branch named for the epic: `git worktree add <path> -b feat/<feature>/epic`.
                   Work only inside it: Carrier finds it with `git worktree list` and runs every later fix there.
                3. Build each slice in dependency order, running the repo's own tests and checks.
                   [Write here how you build: your conventions, how you split commits, what you check before pushing.]
                4. Push the branch and open one final pull request with `gh pr create`.
                   Its body must contain `Closes #<epic>`: without it the epic stops.
                5. Do not end your turn while a subagent or a background task of your own is still running.
                6. Leave the pull request open and never merge it. CI must not be failing.
                   Say the pull request number and its head commit (`gh pr view --json headRefOid`) in your last message.

                [Write here anything else this skill should do or never do.]
                """)
        case .fix:
            SkillTemplate(
                name: "my-fix", description: "Answer each finding of the last review on the pull request and fix what applies.",
                instructions: """
                You are given a pull request number and a list of findings.

                1. Work in the epic's worktree, on the pull request's branch.
                2. For each finding, decide and fix what applies.
                   [Write here how you decide: what you always fix, what you push back on.]
                3. Reply on the finding's thread with your decision, whether or not it changed the code.
                   Never resolve a thread: leave it open for the reviewer.
                   If two reviewers contradict each other, decide and say in your last message which one you did not follow and why.
                4. Run the repo's own checks, commit, and push to the pull request's branch, so the head you report is the head GitHub has.
                5. The pull request stays open and keeps closing the epic. CI must not be failing. Never merge it.
                   Say the head commit you pushed in your last message.

                [Write here anything else this skill should do or never do.]
                """)
        case .review:
            SkillTemplate(
                name: "my-review", description: "Review the epic's final pull request and sort what you find into blockers and observations.",
                instructions: """
                You are given a pull request number and its head commit.

                1. Confirm the pull request's head is that commit. If it is not, stop and say so.
                2. Read the epic's spec and tickets, and the pull request's diff.
                   [Write here what you review against: your standards, risks, what matters most.]
                3. Run the repo's own verifications on that head commit.
                4. Say which earlier findings are fixed and which persist.
                5. List every finding with a title, a link to the line or thread when there is one, and a short id.
                   Reuse an id while the finding persists and never give one id to two findings.
                6. Mark each finding as a blocker (it stops approval) or an observation (it does not).
                7. Conclude: blockers if there are any; otherwise the review is complete only if the verifications passed on that commit.
                   Say plainly if you could not verify something.

                [Write here anything else this skill should do or never do.]
                """)
        case .publish:
            SkillTemplate(
                name: "my-post", description: "Post the review's findings on the pull request.",
                instructions: """
                You are given a pull request number and the findings of a review.

                1. Post each finding on the pull request with `gh pr review` or `gh pr comment`, with its title, its link and its id.
                   [Write here how your findings should read: tone, format, what goes inline and what goes in a summary.]
                2. Do not approve, merge or resolve anything.
                3. Say plainly what you posted and what you could not post.

                [Write here anything else this skill should do or never do.]
                """)
        }
    }
}
