#!/usr/bin/env bash
# Check that every feed patch applies to its feed at the pinned commit, without
# a full `feeds update`. The commits come from the feeds.conf.default that
# scripts/prepare.sh wrote.
# usage: scripts/check-feed-patches.sh [openwrt-dir]   (default: ./openwrt)
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
conf="${1:-$root/openwrt}/feeds.conf.default"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

shopt -s nullglob
for patch_dir in "$root"/feed-patches/*/; do
	feed="$(basename "$patch_dir")"
	# "src-git <feed> <url>^<commit>"
	spec="$(awk -v f="$feed" '$1 == "src-git" && $2 == f { print $3 }' "$conf")"
	[ -n "$spec" ] || { echo "feed $feed is not in $conf" >&2; exit 1; }
	git init -q "$work/$feed"
	git -C "$work/$feed" fetch -q --depth 1 "${spec%^*}" "${spec#*^}"
	git -C "$work/$feed" checkout -q FETCH_HEAD
done
"$root/scripts/apply-feed-patches.sh" "$work"
