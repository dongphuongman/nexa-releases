#!/usr/bin/env bash
# Install the Nexa desktop app on macOS from the command line. Releases are not
# signed with an Apple Developer ID and not notarized, so a downloaded copy carries
# a quarantine flag Gatekeeper refuses, which is why the script clears it. This
# script downloads the DMG, checks it against the SHA-256 published in the
# release's own `SHA256SUMS`, copies the app to /Applications and clears the
# flag from that one app. `AGENTICOS_INSTALL_DIR` installs somewhere other than
# /Applications, for example `~/Applications`. Nothing else on the system is touched.
#
#   curl -fsSL https://raw.githubusercontent.com/dongphuongman/nexa-releases/main/install_macos.sh | bash
#   ... | bash -s -- v1.33.2     # a specific release
set -euo pipefail

repo="dongphuongman/nexa-releases"
pin_url="${AGENTICOS_SIGNING_IDENTITY_URL:-https://raw.githubusercontent.com/$repo/main/macos_signing_identity.txt}"
tag="${1:-}"
dest="${AGENTICOS_INSTALL_DIR:-/Applications}"

[ "$(uname -s)" = "Darwin" ] || { echo "This installer is for macOS." >&2; exit 1; }
case "$(uname -m)" in
  arm64) arch="aarch64" ;;
  x86_64) arch="x64" ;;
  *) echo "Unsupported CPU: $(uname -m)" >&2; exit 1 ;;
esac

if [ -z "$tag" ]; then
  tag="$(curl -fsSL "https://api.github.com/repos/$repo/releases/latest" | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1)"
fi
case "$tag" in
  v1.*) ;;
  *) echo "Unexpected release tag: '$tag'" >&2; exit 1 ;;
esac

base="https://github.com/$repo/releases/download/$tag"
work="$(mktemp -d)"
mount=""
cleanup() {
  [ -z "$mount" ] || hdiutil detach "$mount" -quiet || true
  rm -rf "$work"
}
trap cleanup EXIT

dmg="Nexa_${tag#v}_${arch}.dmg"
echo "Downloading $dmg ($tag)..."
curl -fL --progress-bar -o "$work/$dmg" "$base/$dmg"
curl -fsSL -o "$work/SHA256SUMS" "$base/SHA256SUMS"

# One line per package, as `shasum -a 256` writes it: the hash, two spaces, the name.
expected="$(sed -n "s/^\([0-9a-f]\{64\}\)  $dmg\$/\1/p" "$work/SHA256SUMS" | head -n 1)"
actual="$(shasum -a 256 "$work/$dmg" | cut -d ' ' -f 1)"
if [ -z "$expected" ] || [ "$expected" != "$actual" ]; then
  echo "Checksum mismatch for $dmg: expected '$expected', got '$actual'. Nothing was installed." >&2
  exit 1
fi
echo "Checksum verified."

mount="$(hdiutil attach "$work/$dmg" -nobrowse -readonly | sed -n 's|.*\(/Volumes/.*\)$|\1|p' | tail -n 1)"
[ -d "$mount/Nexa.app" ] || { echo "Nexa.app is not in the disk image." >&2; exit 1; }

if [ -d "$dest/Nexa.app" ] && pgrep -x agenticos-desktop >/dev/null; then
  echo "Quit Nexa first, then run this again." >&2
  exit 1
fi
# A checksum published beside the download proves the download is the one that was
# published, not who published it. Where the project has pinned the certificate its
# releases are signed with, the app must carry that signature or nothing is installed.
# Not being able to read the pin is not the same as the project not having one: an
# unreachable or garbled file would otherwise let a compromised release skip the
# check exactly when it is most needed, so only an empty pin file means "unpinned".
pin_file="$(curl -fsSL "$pin_url" 2>/dev/null)" \
  || { echo "Could not read the publisher pin at $pin_url. Nothing was installed." >&2; exit 1; }
pin_lines="$(printf '%s\n' "$pin_file" | grep -vE '^[[:space:]]*(#|$)' || true)"
pinned=""
if [ -n "$pin_lines" ]; then
  pinned="$(printf '%s\n' "$pin_lines" | grep -E '^[0-9a-fA-F]{40}$' | head -n 1 | tr 'A-F' 'a-f' || true)"
  [ -n "$pinned" ] && [ "$(printf '%s\n' "$pin_lines" | wc -l | tr -d ' ')" = "1" ] \
    || { echo "The publisher pin is malformed. Nothing was installed." >&2; exit 1; }
fi
if [ -n "$pinned" ]; then
  codesign --verify --deep --strict "$mount/Nexa.app" \
    || { echo "The app's signature does not verify. Nothing was installed." >&2; exit 1; }
  codesign -d --extract-certificates="$work/signer" "$mount/Nexa.app" \
    || { echo "Could not read the signing certificate. Nothing was installed." >&2; exit 1; }
  signer="$(shasum -a 1 "$work/signer0" | cut -d ' ' -f 1)"
  if [ "$signer" != "$pinned" ]; then
    echo "The app was not signed by the certificate this project pins. Nothing was installed." >&2
    exit 1
  fi
  echo "Signature verified against the pinned publisher certificate."
else
  echo "Note: no publisher certificate is pinned yet, so only the checksum published with" >&2
  echo "the release was checked - it proves the download is that release, not who made it." >&2
fi

mkdir -p "$dest"
rm -rf "$dest/Nexa.app"
ditto "$mount/Nexa.app" "$dest/Nexa.app"
xattr -dr com.apple.quarantine "$dest/Nexa.app"
echo "Installed $dest/Nexa.app. Open it from Launchpad or Spotlight."
