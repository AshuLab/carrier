---
name: testflight
description: Build the iPhone app from this checkout and upload it to TestFlight. Use only when asked to upload, publish or send an iOS build to TestFlight or to the phone from outside the home network.
---

# testflight - send an iPhone build to TestFlight

`ios/scripts/testflight.sh` does the whole build and upload.
What the app declares and how the API key is made are in [docs/ios/testflight.md](../../../docs/ios/testflight.md).

1. Say what is going up: the branch, the commit and whether there are uncommitted changes (`git status --short --branch`, `git log -1 --oneline`).
   It builds this checkout as it is, not `main`.
2. Check the three variables without printing them: `for v in CARRIER_IOS_TEAM_ID CARRIER_IOS_ASC_KEY_ID CARRIER_IOS_ASC_ISSUER_ID; do printenv $v >/dev/null || echo "missing $v"; done`.
   With one missing, stop and tell the person which, and point them to the doc above.
   Never ask them to paste the `.p8` key, and never read or print it.
3. From the repository root run `ios/scripts/testflight.sh`, in the background (a Release archive can pass the foreground timeout).
   The version comes from `package.json`; `CARRIER_IOS_VERSION=X.Y.Z` overrides it.
4. Report the version and build number the script printed, and that Apple still has to process it before TestFlight shows it.
   When it fails, give the error as it is.
5. After a successful upload, delete `ios/.build`.
