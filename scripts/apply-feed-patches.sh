#!/usr/bin/env bash
# Apply feed-patches/<feed>/*.patch, in order, to a checked-out feed.
# usage: scripts/apply-feed-patches.sh <feed-name> <feed-dir>
# Safe to re-run: patches that are already applied are skipped, and a conflict
# stops the run without touching anything further.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
feed="${1:?usage: $0 <feed-name> <feed-dir>}"
dir="$(cd "${2:?usage: $0 <feed-name> <feed-dir>}" && pwd -P)"

# git apply must be rooted at the feed itself, not at an enclosing repository
[ "$(git -C "$dir" rev-parse --show-toplevel)" = "$dir" ] ||
	{ echo "$dir is not the root of its own git checkout" >&2; exit 1; }

shopt -s nullglob
patches=("$root/feed-patches/$feed"/*.patch)
[ "${#patches[@]}" -gt 0 ] || { echo "no patches in feed-patches/$feed" >&2; exit 1; }

# Patches are applied one by one because later ones build on earlier ones.
apply() { git -C "$dir" apply --whitespace=error-all "$@"; }

# Only a prefix of the series can be applied, so if the last patch can be
# reversed the whole series is already in place.
last="${patches[${#patches[@]} - 1]}"
if apply --reverse --check "$last" 2>/dev/null; then
	echo "feed-patches/$feed already applied"
	exit 0
fi

for patch in "${patches[@]}"; do
	name="${patch##*/}"
	if apply --check "$patch" 2>/dev/null; then
		apply "$patch"
		echo "applied $name"
	elif apply --reverse --check "$patch" 2>/dev/null; then
		echo "already applied $name"
	else
		apply --check "$patch" >&2 || true
		echo "$name conflicts with $dir" >&2
		exit 1
	fi
done
