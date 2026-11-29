#!/usr/bin/env bash
# Fetch the pinned upstream OpenWrt commit into ./openwrt and apply patches/.
# usage: scripts/prepare.sh [target-dir]   (default: ./openwrt)
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
dest="${1:-$root/openwrt}"
commit="$(tr -d '[:space:]' < "$root/UPSTREAM_COMMIT")"

if [ ! -d "$dest/.git" ]; then
	git init -q "$dest"
	git -C "$dest" remote add origin https://github.com/openwrt/openwrt.git
fi
git -C "$dest" fetch -q --depth 1 origin "$commit"
git -C "$dest" checkout -q -f --detach "$commit"
git -C "$dest" clean -fdxq

git -C "$dest" -c user.name=ci -c user.email=ci@localhost \
	am --committer-date-is-author-date "$root"/patches/*.patch
echo "prepared $dest at $commit + $(ls "$root"/patches/*.patch | wc -l) patches"
