#!/usr/bin/env bash
# Apply feed-patches/<feed>/*.patch, in order, to <feeds-dir>/<feed> for every
# feed that has patches.
# usage: scripts/apply-feed-patches.sh <feeds-dir>      (e.g. openwrt/feeds)
# Safe to re-run: patches that are already applied are skipped, and a conflict
# stops the run without touching anything further.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
feeds="$(cd "${1:?usage: $0 <feeds-dir>}" && pwd -P)"

# Patches of one feed are applied one by one because later ones build on earlier ones.
apply_feed() { # <feed> <feed-dir>
	local feed="$1" dir="$2" patches patch name last
	apply() { git -C "$dir" apply --whitespace=error-all "$@"; }

	# git apply must be rooted at the feed itself, not at an enclosing repository
	[ "$(git -C "$dir" rev-parse --show-toplevel)" = "$dir" ] ||
		{ echo "$dir is not the root of its own git checkout" >&2; return 1; }

	patches=("$root/feed-patches/$feed"/*.patch)

	# Only a prefix of the series can be applied, so if the last patch can be
	# reversed the whole series is already in place.
	last="${patches[${#patches[@]} - 1]}"
	if apply --reverse --check "$last" 2>/dev/null; then
		echo "$feed: already applied"
		return 0
	fi

	for patch in "${patches[@]}"; do
		name="${patch##*/}"
		if apply --check "$patch" 2>/dev/null; then
			apply "$patch"
			echo "$feed: applied $name"
		elif apply --reverse --check "$patch" 2>/dev/null; then
			echo "$feed: already applied $name"
		else
			apply --check "$patch" >&2 || true
			echo "$feed: $name conflicts with $dir" >&2
			return 1
		fi
	done
}

shopt -s nullglob
for patch_dir in "$root"/feed-patches/*/; do
	feed="$(basename "$patch_dir")"
	[ -d "$feeds/$feed" ] || { echo "feed $feed is missing in $feeds" >&2; exit 1; }
	apply_feed "$feed" "$(cd "$feeds/$feed" && pwd -P)"
done
