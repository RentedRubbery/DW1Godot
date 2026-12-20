#!/usr/bin/env bash
# Fetch the pinned third-party sources the extension builds against. Run from anywhere.
# Munt (libmt32emu) is LGPL-2.1+, godot-cpp is MIT. Neither is committed to this repository.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p third_party && cd third_party
MUNT_TAG="libmt32emu_2_8_6"       MUNT_SHA="91d2205eb8f2591d177b257b92e2c75f830508de"
GDCPP_TAG="godot-4.5-stable"      GDCPP_SHA="e83fd0904c13356ed1d4c3d09f8bb9132bdc6b77"
fetch() { # dir url tag sha
  if [ ! -d "$1/.git" ]; then git clone -q --depth 1 --branch "$3" "$2" "$1"; fi
  got=$(git -C "$1" rev-parse HEAD)
  if [ "$got" != "$4" ]; then echo "ERROR: $1 is at $got, expected $4" >&2; exit 1; fi
  echo "$1 @ $3 ($got)"
}
fetch munt     https://github.com/munt/munt                  "$MUNT_TAG" "$MUNT_SHA"
fetch godot-cpp https://github.com/godotengine/godot-cpp     "$GDCPP_TAG" "$GDCPP_SHA"

# Recomp Achievements (the launcher's C library, github.com/elripalda/RecompAchievements): a pinned commit, fetched by hash.
RA_SHA="3b95f14d195a56e24cc12608d52b408398bd561a"
if [ ! -d recomp-achievements/.git ]; then
  git init -q recomp-achievements
  git -C recomp-achievements fetch -q --depth 1 https://github.com/elripalda/RecompAchievements "$RA_SHA"
  git -C recomp-achievements checkout -q FETCH_HEAD
fi
got=$(git -C recomp-achievements rev-parse HEAD)
if [ "$got" != "$RA_SHA" ]; then echo "ERROR: recomp-achievements is at $got, expected $RA_SHA" >&2; exit 1; fi
echo "recomp-achievements @ $got"
