#!/usr/bin/env bash
# make_release.sh - builds the player-ready Linux tar.gz for DW1Godot.
#
#   ./make_release.sh /path/to/Godot_v4.7.2-stable_linux.x86_64
#   (or set GODOT=/path/to/godot)
#
# Needs: the Linux export templates for the same Godot version, and the MT-32 library
# addons/tinsel_mt32/bin/libtinsel_mt32.linux.template_release.x86_64.so (build it, or download it
# from the "Build MT-32 extension" GitHub Actions run). Everything is written inside build/.
set -euo pipefail
cd "$(dirname "$0")"
GODOT="${1:-${GODOT:-}}"
[ -n "$GODOT" ] && [ -x "$GODOT" ] || { echo "Godot not found. Pass its path as the first argument (or set GODOT)." >&2; exit 1; }

VER="$(sed -n 's/^const VERSION := "\(.*\)"/\1/p' engine/core/build_info.gd)"
[ -n "$VER" ] || { echo "Could not read VERSION from engine/core/build_info.gd" >&2; exit 1; }
NAME=DW1Godot
OUT=build
STAGE="$OUT/$NAME"
TARBALL="$OUT/$NAME-v$VER-linux-x86_64.tar.gz"
SO=addons/tinsel_mt32/bin/libtinsel_mt32.linux.template_release.x86_64.so
[ -f "$SO" ] || { echo "Missing $SO (the MT-32 extension must be built first)." >&2; exit 1; }
echo "Building $NAME v$VER for Linux"

rm -rf "$STAGE"; mkdir -p "$STAGE"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --export-release "Linux" "$PWD/$STAGE/$NAME.x86_64"
[ -f "$STAGE/$NAME.x86_64" ] || { echo "Export did not produce $STAGE/$NAME.x86_64 (are the export templates installed?)" >&2; exit 1; }
chmod 755 "$STAGE/$NAME.x86_64"

# The MT-32 library must sit next to the program. Godot normally copies it; make sure.
[ -f "$STAGE/$(basename "$SO")" ] || { echo "Godot did not copy the MT-32 library; copying it next to the program."; cp "$SO" "$STAGE/"; }

mkdir -p "$STAGE/data"
cat > "$STAGE/data/PUT YOUR DISCWLD FOLDER HERE.txt" <<'EOT'
Put your own copy of the Discworld 1 files in this folder.
You need the DISCWLD folder (it contains INDEX and the .SCN files).
See README.txt for details. No game files are included with DW1Godot.
EOT
cp README.md "$STAGE/README.txt"
cp LICENSE NOTICE "$STAGE/"
cp -r licenses "$STAGE/"
# RecompLauncher reads this from the top of the package, next to the program.
cp recomplauncher.json "$STAGE/"

# Safety check: no game data, ROMs or soundfonts may ever be in the release.
if find "$STAGE" -type f \( -iname '*.scn' -o -iname '*.gra' -o -iname '*.rom' -o -iname '*.sf2' -o -name INDEX -o -iname 'DISCWLD.CD' \) | grep -q . || find "$STAGE" -type d -iname DISCWLD | grep -q .; then
  echo "Release contains game data - stopping." >&2; exit 1
fi

# tar keeps the "run me" permission, which a zip would lose.
tar -C "$OUT" --owner=0 --group=0 -czf "$TARBALL" "$NAME"
echo; echo "Done: $TARBALL"; du -h "$TARBALL" | cut -f1 | sed 's/^/Size: /'; sha256sum "$TARBALL"
echo "Files:"; tar -tzf "$TARBALL" | sed 's/^/  /'
