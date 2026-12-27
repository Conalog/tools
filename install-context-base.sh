#!/bin/sh
# Keep the whole installer in one block for curl | sh.
{
set -eu

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

case "$(uname -s)" in
    Darwin) os=darwin ;;
    Linux) os=linux ;;
    *) fail "Unsupported OS. Use macOS or Linux." ;;
esac
case "$(uname -m)" in
    x86_64|amd64) arch=amd64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) fail "Unsupported CPU. Use amd64 or arm64." ;;
esac

release=https://github.com/Conalog/tools/releases/download/context-base-v0.1.0
asset=context-base_${os}_${arch}
bin_dir=${HOME:?}/.local/bin
target=$bin_dir/context-base
mkdir -p "$bin_dir"
[ ! -L "$target" ] || fail "Refusing to replace a symlink: $target"
if [ -e "$target" ]; then
    [ -f "$target" ] || fail "Not a regular file: $target"
    [ "$(head -c 2 "$target" | od -An -tx1 | tr -d '[:space:]')" != 2321 ] || fail "Keeping existing launcher: $target"
fi
tmp=$(mktemp -d "$bin_dir/.context-base.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

curl -q -fsSL --proto '=https' --proto-redir '=https' -o "$tmp/checksums.txt" "$release/checksums.txt"
curl -q -fsSL --proto '=https' --proto-redir '=https' -o "$tmp/$asset" "$release/$asset"

expected=$(awk -v asset="$asset" '
    $2 == asset {
        count++
        if (length($1) == 64 && $1 ~ /^[[:xdigit:]]+$/ && $0 == $1 "  " asset)
            hash = tolower($1)
    }
    END { if (count != 1 || hash == "") exit 1; print hash }
' "$tmp/checksums.txt") || fail "Invalid checksum entry for $asset"

if command -v sha256sum >/dev/null 2>&1; then
    actual=$(sha256sum < "$tmp/$asset")
else
    actual=$(shasum -a 256 < "$tmp/$asset")
fi
[ "${actual%% *}" = "$expected" ] || fail "SHA-256 mismatch for $asset"

chmod 755 "$tmp/$asset"
mv -f "$tmp/$asset" "$target"
printf 'Installed %s\n' "$target"
}
