#!/bin/bash
# Gives every file under macos/ and apple/ an mtime that its content decides, so a restored build cache is still valid.
# SwiftPM's build system (swiftbuild) rebuilds a file when its mtime differs from the one it recorded, and a checkout stamps every file with the time of the checkout:
# without this, the `macos/.build` a push to main saved is thrown away by the next pull request, whatever it changed.
# The mtime is a function of the file's bytes (a date between 2020 and early 2024, with nanoseconds), so the same file has the same mtime in every checkout, and a file that changed has another one.
# It covers what git tracks under macos/ and apple/ (the package the app builds from source) and the libghostty-vt that fetch-vt.sh downloads (macos/terminal/Vendor, not in git): run it after fetch-vt.sh and before the build.
# Run twice in a row it changes nothing the second time.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
{
  git ls-files -z macos apple
  find macos/terminal/Vendor -type f -print0 2> /dev/null || true
} | perl -0ne '
  BEGIN { use Digest::SHA; use Time::HiRes qw(utime); $n = 0 }
  chomp;
  next if -l $_ || !-f _;
  open(my $fh, "<:raw", $_) or next;
  my $sum = Digest::SHA->new(1)->addfile($fh)->digest;
  close $fh;
  my $bits = unpack("Q>", "\0\0" . substr($sum, 0, 6));
  my $mtime = 1577836800 + ($bits >> 21) + (($bits & 0x1FFFFF) * 476) / 1e9;
  utime($mtime, $mtime, $_) or warn "stable-mtimes: $_: $!\n";
  $n++;
  END { print "stable-mtimes: $n files\n" }
'
