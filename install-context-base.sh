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

releases=https://github.com/Conalog/tools/releases/download
release=$releases/context-base-v0.2.0
asset=context-base_${os}_${arch}
bin_dir=${HOME:?}/.local/bin
target=$bin_dir/context-base
mkdir -p "$bin_dir"
[ ! -L "$target" ] || fail "Refusing to replace a symlink: $target"
if [ -e "$target" ]; then
    [ -f "$target" ] || fail "Not a regular file: $target"
fi
tmp=$(mktemp -d "$bin_dir/.context-base.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

release_hash() {
    curl -q -fsSL --proto '=https' --proto-redir '=https' -o "$tmp/checksums.txt" "$1/checksums.txt" || exit 1
    awk -v asset="$asset" '
    $2 == asset {
        count++
        if (length($1) == 64 && $1 ~ /^[[:xdigit:]]+$/ && $0 == $1 "  " asset)
            hash = tolower($1)
    }
    END { if (count != 1 || hash == "") exit 1; print hash }
' "$tmp/checksums.txt"
}

file_hash() {
    if command -v sha256sum >/dev/null 2>&1; then
        actual=$(sha256sum < "$1") || exit 1
    else
        actual=$(shasum -a 256 < "$1") || exit 1
    fi
    printf '%s\n' "${actual%% *}"
}

expected=$(release_hash "$release") || fail "Invalid checksum entry for $asset"
if [ -f "$target" ]; then
    installed=$(file_hash "$target")
    if [ "$installed" != "$expected" ]; then
        previous=$(release_hash "$releases/context-base-v0.1.0") || fail "Cannot verify existing CLI"
        [ "$installed" = "$previous" ] || fail "Keeping unrecognized file: $target"
    fi
fi
curl -q -fsSL --proto '=https' --proto-redir '=https' -o "$tmp/$asset" "$release/$asset"
[ "$(file_hash "$tmp/$asset")" = "$expected" ] || fail "SHA-256 mismatch for $asset"

chmod 755 "$tmp/$asset"
mv -f "$tmp/$asset" "$target"
printf 'Installed %s\n' "$target"
}
