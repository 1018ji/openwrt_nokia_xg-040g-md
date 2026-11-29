#!/usr/bin/env bash
# Apply feed-patches/<feed>/*.patch to a checked-out feed.
# usage: scripts/apply-feed-patches.sh <feed-name> <feed-dir>
# Safe to re-run: an already applied series is reported and left alone.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
feed="${1:?usage: $0 <feed-name> <feed-dir>}"
dir="$(cd "${2:?usage: $0 <feed-name> <feed-dir>}" && pwd -P)"
patches=("$root/feed-patches/$feed"/*.patch)

[ -f "${patches[0]}" ] || { echo "no patches in feed-patches/$feed" >&2; exit 1; }
# git apply must be rooted at the feed itself, not at an enclosing repository
[ "$(git -C "$dir" rev-parse --show-toplevel)" = "$dir" ] ||
	{ echo "$dir is not the root of its own git checkout" >&2; exit 1; }

apply() { git -C "$dir" apply --whitespace=error-all "$@" "${patches[@]}"; }

if apply --check 2>/dev/null; then
	apply
	echo "feed-patches/$feed applied to $dir"
elif apply --reverse --check 2>/dev/null; then
	echo "feed-patches/$feed already applied to $dir"
else
	apply --check >&2 || true
	echo "feed-patches/$feed conflicts with $dir; nothing was changed" >&2
	exit 1
fi
