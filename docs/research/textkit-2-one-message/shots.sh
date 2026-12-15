#!/bin/sh
# The pictures of ../textkit-2-one-message.md, into this folder. Needs a logged-in desktop; each run opens a window for a second.
cd "$(dirname "$0")" && swift build -c release -q || exit 1
B=.build/release/SpikeTextKit2
$B shot light.png
$B shot dark.png --dark
$B shot select-dark.png --dark --select
$B shot hover-dark.png --dark --hover
