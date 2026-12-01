#!/usr/bin/env bash
# Print the notes of a release: what changed since the release before it.
# usage: VERSION=<tag> scripts/release-notes.sh > notes.md
# needs: gh (GH_TOKEN, GH_REPO), the full history and the tags, GITHUB_SHA, GITHUB_REPOSITORY
set -euo pipefail

cd "$(dirname "$0")/.."
. ./versions.lock

max=40   # most commits to list

# The release before this one. This version itself is skipped: running the same
# commit again on the same day replaces its release.
prev_tag="$(gh release list --limit 100 --json tagName,createdAt \
	--jq 'map(select(.tagName != env.VERSION)) | sort_by(.createdAt) | reverse | .[0].tagName // empty')"
prev=""
[ -n "$prev_tag" ] && prev="$(git rev-parse -q --verify "$prev_tag^{commit}" || true)"
# After a rewritten history the previous release is no longer part of it
[ -n "$prev" ] && ! git merge-base --is-ancestor "$prev" "$GITHUB_SHA" && prev=""

echo "Nokia XG-040G-MD（UBI），带 xPON 支持，基于 OpenWrt ${UPSTREAM_COMMIT:0:10} + patches/ + openwrt-sonic-fullcone ${SONIC_FULLCONE_COMMIT:0:7}。"
echo

if [ -n "$prev" ]; then
	range="$prev..$GITHUB_SHA"
	echo "## 更新内容（自上一个版本 ${prev_tag}）"
else
	range="$GITHUB_SHA"
	echo "## 更新内容"
	echo "这是第一个版本，或上一个版本已不在当前历史中，下面只列最近的提交。"
fi
echo

total="$(git rev-list --count --no-merges "$range")"
if [ "$total" -eq 0 ]; then
	echo "- 没有新的提交（只是重新构建）"
else
	# each commit links to its page on GitHub
	git log --no-merges -n "$max" --format="- %s ([\`%h\`](https://github.com/${GITHUB_REPOSITORY}/commit/%H))" "$range"
	[ "$total" -gt "$max" ] && echo "- … 另有 $((total - max)) 个提交"
fi

if [ -n "$prev" ] && [ "$total" -gt 0 ]; then
	echo
	echo "完整对比：https://github.com/${GITHUB_REPOSITORY}/compare/${prev:0:7}...${GITHUB_SHA:0:7}"
fi

echo
echo "刷机有变砖的风险，请先备份原厂闪存。"
