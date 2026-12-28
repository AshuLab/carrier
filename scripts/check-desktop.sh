#!/bin/bash
# Tries the installers of scripts/build-desktop.sh on this Linux machine: the real app of each one, with the Carrier inside it, over a throwaway Carrier folder.
# Usage: scripts/check-desktop.sh   (Ubuntu or Debian, with sudo; it installs the .deb and removes it at the end)
# It opens no window on a real screen (xvfb) and plays no sound.
set -euo pipefail
cd "$(dirname "$0")/.."
[ "$(uname)" = Linux ] || { echo "error: this runs on Linux" >&2; exit 1; }
shopt -s nullglob
DEB=(desktop/release/*.deb)
IMAGE=(desktop/release/*.AppImage)
[ "${#DEB[@]}" = 1 ] && [ "${#IMAGE[@]}" = 1 ] || { echo "error: desktop/release has not one .deb and one .AppImage: run scripts/build-desktop.sh first" >&2; exit 1; }
if dpkg -s carrier-desktop >/dev/null 2>&1; then echo "error: carrier-desktop is already installed here, and this would replace it" >&2; exit 1; fi
try() {
  echo "== $1"
  CARRIER_IT_DESKTOP=1 CARRIER_IT_DESKTOP_APP="$1" xvfb-run -a pnpm exec vitest run --config vitest.integration.config.ts desktop
}

trap 'sudo apt-get remove -y carrier-desktop >/dev/null' EXIT
sudo apt-get install -y xvfb fuse3 "./${DEB[0]}"
[ "$(cat /opt/Carrier/resources/package-type)" = deb ] || { echo "error: the installed app does not know it came from a .deb, so it would not update" >&2; exit 1; }
try /opt/Carrier/carrier-desktop

# Ubuntu 24.04 and later keep a program with no AppArmor profile out of the sandbox Chromium needs. The .deb brings a profile and an AppImage cannot.
LOCK=/proc/sys/kernel/apparmor_restrict_unprivileged_userns
if [ -r "$LOCK" ] && [ "$(cat "$LOCK")" = 1 ]; then
  echo "== the AppImage does not open on this system as it is (AppArmor): not tried. A machine for tests can allow it with: sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0"
  exit 0
fi
try "$PWD/${IMAGE[0]}"
