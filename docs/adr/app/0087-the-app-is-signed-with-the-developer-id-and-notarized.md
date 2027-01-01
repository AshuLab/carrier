# 0087 - The app is signed with the Developer ID and notarized

- Status: accepted; supersedes the "not signed with a Developer ID" stance of [0017](../release/0017-carrier-is-installed-with-a-homebrew-tap-and-the-app-is-not-signed-with-a-developer-id.md) and carries out the signing plan of [0086](0086-the-app-ships-as-a-dmg-with-the-engine-inside-and-without-node.md)
- Date: 2026-12-10

## Context

[0017](../release/0017-carrier-is-installed-with-a-homebrew-tap-and-the-app-is-not-signed-with-a-developer-id.md) shipped the app signed ad hoc because the owner had no paid Developer Program, and kept a way out: the signing happens in a step of its own.
[0086](0086-the-app-ships-as-a-dmg-with-the-engine-inside-and-without-node.md) moved the app to a disk image that anyone can download, and said what the step would do "when the Developer ID arrives".
The owner has now joined the Developer Program.

What the ad hoc signature costs a person today:

- Gatekeeper stops the app the first time, because a downloaded disk image is quarantined and the app is not notarized.
  The person has to right-click and Open, or clear the attribute with `xattr`.
  The Homebrew cask clears it itself; the disk image has no such help.
- An ad hoc signature is tied to the exact build, so macOS forgets the Accessibility permission on every update.
  The global dictation pastes through Accessibility, so after each update it silently turns into a copy, and the app carries a "Reset permission" button for it (`FocusedField.resetPermission`).
- Sparkle can vouch for an update only with the EdDSA key, never with the identity of the old app, so that key cannot be rotated ([releasing](../../releasing.md#4-the-update-key)).

## Decision

**The app and its disk image are signed with the Developer ID Application certificate, notarized by Apple and stapled, and the Sparkle signature is made last.**

What is signed, in this order, by `macos/sign-app.sh` (the one place that knows the order; `build-app.sh` and the release workflow both call it):

1. Every nested Mach-O that is not Sparkle's: today the engine's one native addon, `better-sqlite3`'s `darwin-<arch>.node`, and any dylib or helper another folder brings (found with `file`, not by name).
2. Sparkle 2, in the order its documentation gives for an app that is not sandboxed: `Installer.xpc`, `Downloader.xpc` (keeping the entitlements it ships with), `Autoupdate`, `Updater.app`, then `Sparkle.framework`.
   Sparkle ships these ad hoc; notarization needs each one signed with the same identity, the hardened runtime and a secure timestamp.
3. Any other framework, whole, after its own files.
   A nested bundle the script does not know how to order stops it: it does not guess.
4. The widget extension, `Contents/PlugIns/FleetActivity.appex`, whole, with `macos/FleetActivity.entitlements` (added on 2027-01-01).
   It gets them ad hoc too, because macOS draws nothing from an extension without the sandbox.
5. `Carrier.app`, last, with `macos/Carrier.entitlements`.

Every piece gets `--options runtime` (the hardened runtime) and `--timestamp` (Apple's secure timestamp, which is what keeps a signature valid after the certificate expires).
`--deep` is never used to sign, only to verify at the end.
The identity is `CARRIER_SIGN_IDENTITY`, a certificate name or a SHA-1; with none (or `-`) the script signs ad hoc as before, with no runtime, no timestamp and no entitlements (but the extension's), so a dev build, a fork and a dry run keep working.
An ad hoc app with the hardened runtime could not even load its own Sparkle (library validation), which is why the runtime comes with a real identity only.
The disk image is signed too (`make-dmg.sh`, same identity, with a timestamp), because notarization and the stapled ticket are on the image.

**The entitlements of the app are one: the microphone.**
`com.apple.security.device.audio-input`, for dictation (`MicrophoneCapture`).
Under the hardened runtime a process without it gets silence and no prompt.
Everything else the app does needs none, and each of these was checked in the code:

- Accessibility (the global dictation's paste: `AXIsProcessTrusted`, a Cmd+V posted with CGEvent) is a TCC permission the person grants, not an entitlement.
- Apple Events: the app sends none (no `NSAppleScript`, no `osascript`, no Scripting Bridge in `macos/Sources`), so no `automation.apple-events`.
- Starting processes (the person's Node, `zsh`, `brew`, `tccutil`): the hardened runtime restricts how a process loads code into itself, not which programs it starts.
- JIT and unsigned executable memory: the app compiles nothing at run time, and there is no Node binary inside it (0086), which was the reason 0017 gave for rejecting an embedded Node.
- Library validation stays on, with no `disable-library-validation`: the only library the app loads that is not Apple's is Sparkle, signed by us with the same Team ID.
  The engine's `.node` is not loaded by the app at all: the person's own Node loads it in its own process, under Node's own rules.
- The app is not sandboxed, so there is no network or file entitlement to ask for.

The workflow's check of the disk image fails when the app holds any `com.apple.security.cs.*` exception, so an exception cannot arrive without this record changing.

**Notarization uses an App Store Connect API key in CI and a keychain profile on a person's Mac** (`macos/notarize.sh`).
It runs `notarytool submit --wait` on the disk image, staples the ticket (`stapler staple`, then `stapler validate`), and on any verdict but Accepted prints the submission's log and fails.
The credentials never travel on a command line: a profile name, or the key's file path, id and issuer.

**The Sparkle signature is computed after stapling.**
Stapling rewrites the disk image, and Sparkle's signature and the appcast's length cover the file as it is published.
So the release order of the app job is: sign the app, make and sign the image, notarize and staple, checksum, check, Sparkle signature, appcast.

**CI holds five secrets, all or none:** `MACOS_CERTIFICATE_P12` and `MACOS_CERTIFICATE_PASSWORD` (the certificate with its private key, base64, and its password) and `NOTARY_API_KEY_P8`, `NOTARY_API_KEY_ID`, `NOTARY_API_ISSUER_ID` (the API key's file in base64, its id and the issuer).
The certificate goes into a keychain made for the job, with a random password, and the keychain is deleted by a step that runs even when the job fails.
With no `MACOS_CERTIFICATE_P12` the job signs ad hoc, notarizes nothing and says so as a warning, so a fork or a dry run signs ad hoc without the Apple secrets (the step that signs the disk image for Sparkle still needs `SPARKLE_PRIVATE_KEY`, so a clone with no Sparkle key stops there).
The certificate without the other secrets is a mistake of the setup and fails at once.

**What a person sees:** the disk image opens and the app runs with no Gatekeeper dialog and no `xattr`.
The Accessibility permission is tied to the Developer ID and the bundle id, which do not change between builds, so it survives updates.
Until the first notarized release, and once at it, macOS sees a different app than the ad hoc one and asks for Accessibility again; from then on it does not.

A person on a Mac can produce the same thing with `macos/release-local.sh <version>`, which refuses at once when the identity is ad hoc and notarization was asked.

## Alternatives considered

Notarize with an Apple ID and an app-specific password.
It is simpler to create and needs a person's Apple ID in CI; a key is revocable on its own and belongs to the team, not to a login.

Staple the app as well as the disk image, which notarizes twice per architecture.
A person who drags the app out of an image on a Mac that is offline the first time would then not need the network for Gatekeeper to find the ticket.
Not done: it doubles the queue of the release, and the first real release is where to see whether it is needed.

Sign only the app and leave the disk image unsigned.
The service accepts it, but a signed image is what `spctl -a -t open --context context:primary-signature` assesses, and the release checks that.

Give the app `disable-library-validation` to be safe.
It would also let any library of any signer load into the app, to cover a case that does not exist.

Make a missing certificate secret fail a real release.
It would stop an ad hoc release by accident, at the price of the forks and of the days before the secrets exist.
Left as a warning for now; the day the secrets are in place, making it an error is one line.

## Consequences

The Developer ID Application certificate has a lifetime Apple sets: the one made on 2026-12-11 is valid until 2028-01-10, about thirteen months, so read its `notAfter` date (`security find-certificate -c "Developer ID Application" -p | openssl x509 -noout -dates`) and do not assume years.
A signed and timestamped app keeps working after that, but the next release cannot be signed until a new certificate replaces `MACOS_CERTIFICATE_P12`.
The secrets are three things to rotate by hand (the certificate, the API key, and the update key of [0022](../release/0022-the-app-updates-itself-with-sparkle-and-the-engine-through-homebrew.md) that was already one), and the Developer Program is paid every year; if it lapses, new releases can no longer be notarized.

A release waits for Apple's notary queue, usually minutes, and the app job's limit grows for it.
The disk image is notarized once per architecture, in parallel.

An app dragged out of a stapled image has no ticket of its own; Gatekeeper looks it up online the first time.
Not tested here (there is no certificate yet), and the way out is the second stapling above.

Moving the app to a Developer ID makes a rotation of the update key possible, because Sparkle also accepts an update signed by the same code-signing identity as the installed app.
That is a decision of its own and is not taken here.

The cask's `postflight` that clears the quarantine attribute stays: it is harmless on a notarized app, and it goes in a change of its own once a notarized release is proven on a real Mac.
The "Reset permission" button stays too, for a dev build and for an ad hoc build.

What could not be proven before the certificate exists, and is listed for the first release in [releasing](../../releasing.md#5-the-first-real-release-what-only-a-real-tag-proves): that Apple accepts the submission, that dictation records and pastes under the hardened runtime, that Gatekeeper opens the image and the app, and that Accessibility survives the first Sparkle update.
What was proven: the signing order and the flags on a real copy of a release app with a development certificate, that the engine runs from it, that the signed app starts with library validation on, and the notarization script's paths against a stand-in for `notarytool`.
