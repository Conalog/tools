#!/usr/bin/env bash
set -euo pipefail
installer="$(cd "$(dirname "$0")/.." && pwd)/install-context-base.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export HOME="$work/test home" PATH="$work:$PATH" fixtures="$work/release"
mkdir "$fixtures"
target="$HOME/.local/bin/context-base"
cat > "$work/uname" <<'MOCK'
#!/bin/sh
if [ "$1" = -s ]; then echo "$os_name"; else echo "$cpu"; fi
MOCK
cat > "$work/curl" <<'MOCK'
#!/bin/sh
set -eu
[ "$1 $2 $3 $4 $5 $6 $7" = "-q -fsSL --proto =https --proto-redir =https -o" ]
[ "$9" = "https://github.com/Conalog/tools/releases/download/context-base-v0.1.0/${9##*/}" ]
cp "$fixtures/${9##*/}" "$8"
[ "${fail_download:-}" != "${9##*/}" ]
MOCK
chmod +x "$work/curl" "$work/uname"

export os_name cpu
cd "$fixtures"
for asset in context-base_{linux,darwin}_{amd64,arm64} context-base_windows_amd64.exe; do
    echo "$asset" > "$asset"
done
if command -v sha256sum >/dev/null; then
    sha256sum context-base_* > checksums.txt
else
    shasum -a 256 context-base_* > checksums.txt
fi
for os_name in Linux Darwin; do
    for cpu in x86_64 aarch64 arm64; do
        arch=arm64
        if [[ $cpu == x86_64 ]]; then arch=amd64; fi
        asset=context-base_$(echo "$os_name" | tr '[:upper:]' '[:lower:]')_$arch
        sh < "$installer"
        test -x "$target"
        cmp "$target" "$asset"
    done
done

expect_failure() {
    if sh < "$installer"; then echo "Unexpected success: $1" >&2; exit 1; fi
    cmp "$target" preserved
    test "$(find "$HOME/.local/bin" -mindepth 1 | wc -l)" -eq 1
}
cp "$target" preserved
cp checksums.txt valid
grep -v "$asset" valid > checksums.txt
expect_failure missing
cat valid valid > checksums.txt
expect_failure duplicate
cp valid checksums.txt
cpu=i386 expect_failure unsupported
fail_download="$asset" expect_failure download
echo corrupt > "$asset"
expect_failure mismatch
printf '#!/bin/sh\n' > "$target"
cp "$target" preserved
cp valid checksums.txt
echo "$asset" > "$asset"
expect_failure launcher
