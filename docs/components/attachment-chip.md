# AttachmentChip

## Purpose

A file that goes with a message, or went.

## Parts

- `AttachmentChip(file:open:retry:remove:)`: a tile by kind (the picture itself for an image), the name over its size or why it does not go, a retry and a ×, each only when the caller gives its action.
  It draws the files of the Mac's box, and of a sent message on the Mac and the iPhone.
- `AttachmentThumbnail(file:remove:retry:)`: the same file as a tile of the iPhone's box.

`apple/Sources/CarrierUI/Composer/AttachmentChip.swift` and `AttachmentThumbnail.swift` draw them.
Both load their own picture (`imageThumbnail(at:maxPixel:)`).
The preview and Show in Finder are the Mac's, given as `open:`.

## Measures

- Chip: 42 tall, tile 32 with radius `Tokens.Radius.tile`, 10 gap, name 12.5 pt, detail 11 pt, radius `Tokens.Radius.card`.
- A name over 28 characters is cut in its middle, which keeps the extension.
- On the iPhone a chip is no wider than what it is offered, so a sent message at the accessibility sizes cuts the name further, in its middle; in a row that scrolls sideways, and on the Mac, it keeps its own width.
- Thumbnail: 64 tall, 64 wide for a picture and 104 for any other file, the × with a 44 pt target.

## Behaviour

- Uploading: a spinner over the tile and "Uploading · 40%" under the name.
- Failed: red, with the reason; retry shows when the original is still there to read.
  A picture dropped as data is written to a temporary file, which is removed once it has gone up and stays after a failure, so it can be sent again (the system clears it later).
- Warning (Carrier's own file): orange.
- The × shows under the pointer or with the keyboard on it, and always on a problem.
- A file with nothing to say under its name (sent to another host, whose disk is not read) is the name alone.

## Keys

The chip with `open:`, the retry and the × are buttons: Tab and Space.
