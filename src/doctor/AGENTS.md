# src/doctor

- `doctor.ts`: the checks.
- `fixes.ts`: the remedy for each failure.
- The one write on GitHub is the claim check: it creates and deletes the claim of issue 0 in each repo it could read, as the orchestrator, because only a write proves the access.
- `detect.ts`: the detector.
  Per harness, the binary found through `resolveBinary` with its version; per account, whether it is signed in; and the local servers that answer.
  It takes its machine as a port and creates no account.
- Skills: the doctor asks the `Skills` port (`src/harnesses/skills.ts`, fake in `fake-skills.ts`) whether the list of skills of the harness and account of each role holds each skill it invokes (never looking in a repo), one check per skill and repo, which carries `repo`, `role` (`author`, `reviewer`, an extra reviewer's key or `lead`) and `skill` as fields, so no reader has to parse the sentence.
  `absent` means the list of the harness holds no such name and is not approximate; a list read from folders (the harness did not answer, or is not asked yet) answers `cannot-tell` for a name it does not hold.

`carrier doctor --json` prints them as one JSON array of `{ name, status, detail?, detailCode?, detailParams?, fix?, fixCode?, fixParams?, repo?, profiles?, role?, skill? }` and nothing else, with the same exit code.
Each `detail` and each `fix` is built with its code and params (`fixes.ts` returns them with the words), and the pair is there exactly when its words are.
The words stay as they were.
