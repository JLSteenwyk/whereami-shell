#!/usr/bin/env bash
# Exercise make install-app in an isolated home. Replace only the GUI launcher.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
export HOME="$work/Test Home"
build="$work/Build Output"
dest="$HOME/Applications/WhereAmI.app"
cleanup() { chflags nouchg "$dest" 2>/dev/null || :; rm -rf "$work"; }
trap cleanup EXIT
mkdir -p "$HOME" "$work/bin"
cat > "$work/bin/open" <<'OPEN'
#!/bin/bash
[ "$#" -eq 1 ] && [ "$1" = "$HOME/Applications/WhereAmI.app" ] || exit 1
"$1/Contents/MacOS/WhereAmI" --sessions > /dev/null || exit 1
echo opened >> "$HOME/launches"
OPEN
chmod +x "$work/bin/open"
export PATH="$work/bin:$PATH"
install_app() { make -C "$root" install-app "BUILD=$build"; }
install_app
codesign --verify --strict "$dest"
binary="$dest/Contents/MacOS/WhereAmI"
minos=$(vtool -show-build "$binary" | awk '$1 == "minos" { print $2 }')
plist_min=$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$dest/Contents/Info.plist")
[ "$minos" = 13.0 ] && [ "$minos" = "$plist_min" ] || exit 1
old_inode=$(stat -f %i "$dest")
install_app
[ "$(stat -f %i "$dest")" != "$old_inode" ]
[ "$(wc -l < "$HOME/launches" | tr -d ' ')" = 2 ]

before=$(stat -f %i "$dest")
checksum=$(shasum "$binary")
# A verified candidate still has to survive a refused filesystem swap.
chflags uchg "$dest"
if install_app > "$work/error" 2>&1; then echo "replaced an immutable bundle" >&2; exit 1; fi
chflags nouchg "$dest"
[ "$before" = "$(stat -f %i "$dest")" ]
[ "$checksum" = "$(shasum "$binary")" ]
"$binary" --sessions > /dev/null

# Damage only the candidate. Its staged verification must fail before the swap.
printf '\ninvalid signature\n' >> "$build/WhereAmI.app/Contents/Info.plist"
if install_app > "$work/error" 2>&1; then echo "accepted an invalid bundle" >&2; exit 1; fi
grep -q 'Staged signature check failed' "$work/error"
[ "$before" = "$(stat -f %i "$dest")" ]
[ "$checksum" = "$(shasum "$binary")" ]
codesign --verify --strict "$dest"
"$binary" --sessions > /dev/null
printf 'macOS build, deployment target, install, replacement and failure checks passed\n'
