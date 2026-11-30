#!/usr/bin/env bash
# Fetch Rust's prebuilt LLVM at the start of the workflow and fail right here if it
# is gone. Rust's CI deletes old LLVM builds, so this must not surface hours later.
#
# The Rust bootstrap looks for
#   $DL/rustc/llvm-<sha>-false/rust-dev-<version>-x86_64-unknown-linux-gnu.tar.xz
# and only downloads it when it is missing. <sha>, <version> and the server come
# from the Rust source tarball itself (git-commit-info, src/version, src/stage0),
# the same files the bootstrap reads, so the file lands exactly where it is used.
#
# usage: scripts/fetch-rust-llvm.sh [openwrt-dir]   (default: ./openwrt)
#        run it after `make download`, so the source tarball is in dl/
set -euo pipefail

owrt="${1:-openwrt}"
dl="$owrt/dl"
triple=x86_64-unknown-linux-gnu

# Only needed while the packages feed uses the prebuilt LLVM
grep -q 'download-ci-llvm=true' "$owrt/feeds/packages/lang/rust/Makefile" || {
	echo "rust builds its own LLVM here; nothing to fetch"
	exit 0
}

shopt -s nullglob
tarballs=("$dl"/rustc-*-src.tar.xz)
[ "${#tarballs[@]}" -eq 1 ] || { echo "expected one rustc source tarball in $dl, found ${#tarballs[@]}" >&2; exit 1; }
src="${tarballs[0]}"

# One pass over the tarball for the few small files we need
member() { tar -xJOf "$src" --wildcards "*/$1" 2>/dev/null; }
sha="$(member git-commit-info | head -n 1)"
version="$(member src/version)"
channel="$(member src/ci/channel)"
server="$(member src/stage0 | sed -n 's/^artifacts_server=//p')"
[ -n "$sha" ] && [ -n "$version" ] && [ -n "$server" ] || {
	echo "cannot read git-commit-info, src/version or src/stage0 from $src" >&2
	exit 1
}
# the bootstrap names the artifact after the version for stable and after the channel otherwise
[ "$channel" = stable ] || version="$channel"

name="rust-dev-$version-$triple.tar.xz"
url="$server/$sha/$name"
dest="$dl/rustc/llvm-$sha-false"

if [ -s "$dest/$name" ] && xz -t "$dest/$name" 2>/dev/null; then
	echo "Rust LLVM already in place: $dest/$name"
	exit 0
fi

echo "Fetching $url"
mkdir -p "$dest"
if ! curl -fsSL --retry 3 --connect-timeout 20 -o "$dest/$name.part" "$url"; then
	rm -f "$dest/$name.part"
	cat >&2 <<EOF

ERROR: Rust's prebuilt LLVM is not available at
  $url
Rust's CI deletes old builds after a while. Either the file is gone (build LLVM from
source again by dropping feed-patches/packages and this script), or the network failed.
EOF
	exit 1
fi
xz -t "$dest/$name.part" || { rm -f "$dest/$name.part"; echo "downloaded Rust LLVM is corrupt" >&2; exit 1; }
mv "$dest/$name.part" "$dest/$name"
echo "Rust LLVM ready: $dest/$name ($(du -h "$dest/$name" | cut -f1))"
