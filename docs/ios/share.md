# The share sheet on the iPhone

Carrier shows in the system's share sheet for pictures, videos and files (up to 10 of each), so a screenshot goes to a session with Carrier closed.
It is an extension, `ios/Share/` (`Share.appex`, `dev.ashulab.carrier.ios.share`): a process of its own that shares no memory, preferences or files with the app.

- The sheet (`ShareSheet`) lists the sessions of every host shown in Sessions, the most recent first, with a search by title, project or host; a host that does not answer is named under them.
- A tap chooses the session, the message box takes words that are optional, and Send uploads the files to that host and sends the message as the chat does: it joins the turn that runs, or opens one, and a closed session is opened first.
- A picture is scaled as the message box does, anything else goes as it is, and a file over the limit says so and has to be taken out.
- What was half written in that session's chat stays: the host clears the draft of a session a message is sent to, so the sheet puts it back.
- When it cannot be sent, the sheet stays open with the reason and Send tries again.
- Text and links are not taken.

## What it may reach

The app leaves the hosts, their tokens and whether its lock is on in one Keychain item (`ShareAccess`, `ShareKeeper`), in the Keychain group `dev.ashulab.carrier.ios.shared` that both are in (`Carrier.entitlements`, `Share.entitlements`; `CarrierSharedKeychain` in each `Info.plist` is its name with the team's prefix).
The app's own group stays first in its entitlements, because its other items go to the first one.
It is never a file, it does not leave the device, and it is written again when a host or the lock changes; the app's own Keychain items are as they were.
With the lock on, the sheet asks for Face ID or the passcode each time, before it reads or draws a session.
After an update the app has to be opened once, or the sheet says there is no host.

## What it adds to the app

The app and the extension link one dynamic framework, `CarrierKit` (`apple/Package.swift`: `CarrierCore` and `CarrierUI`), which the app carries, so the extension is under 200 KB.
Xcode copies the package's resources in the extension too: its last build phase takes that copy out, and `carrierResources` reads the app's from an extension.
Linking the packages on their own again, in either target, brings back a second copy of the code (an archive of 76 MB against 47).

## Checks

`CarrierCoreTests/Share` runs the list and the sending against the fixture hosts.
`CarrierUITests/ShareTests.swift` goes through the system's share sheet, from the picture of fixture mode's showcase, with `--fixture-share`, which tells the sheet of the fixture hosts.
That test needs a signed build, so run it without `CODE_SIGNING_ALLOWED=NO` (an unsigned one has no Keychain group).
