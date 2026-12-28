/**
 * Whether a shell command of the agent is one of the `gh` commands that change an epic's slices (take, open, merge, close).
 * Only a signal to look: the data still comes from GitHub, so a missed or false match costs one query or one timer period.
 */
export const changesSlices = (command: string) =>
  /(^|[\s;&|(])gh\s+(?:issue\s+(?:edit|close)|pr\s+(?:create|merge|ready|close))(?=\s|$)/.test(command);

/** The same signal for the final pull request: a push, what `gh pr` writes, and the answers and closed threads of a review, which `gh api` sends. */
export const changesPullRequest = (command: string) =>
  /(^|[\s;&|(])(?:git\s+(?:-C\s+\S+\s+)?push|gh\s+pr\s+(?:create|merge|ready|close|reopen|edit|comment|review))(?=\s|$)/.test(command) || /\bgh\s+api\b[\s\S]*(?:resolveReviewThread|\/replies\b)/.test(command);
