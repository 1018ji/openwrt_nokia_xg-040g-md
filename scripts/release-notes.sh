#!/usr/bin/env bash
# Print the notes of a release: what changed since the release before it.
# usage: VERSION=<tag> scripts/release-notes.sh > notes.md
# needs: gh (GH_TOKEN, GH_REPO), the full history and the tags, GITHUB_SHA, GITHUB_REPOSITORY
set -euo pipefail

cd "$(dirname "$0")/.."

max=40   # most commits to list (5 when there is no release to compare with)

# The release before this one. This version itself is skipped: running the same
# run again replaces its release.
prev_tag="$(gh release list --limit 100 --json tagName,createdAt \
	--jq 'map(select(.tagName != env.VERSION)) | sort_by(.createdAt) | reverse | .[0].tagName // empty')"
prev=""
[ -n "$prev_tag" ] && prev="$(git rev-parse -q --verify "$prev_tag^{commit}" || true)"
# After a rewritten history the previous release is no longer part of it
[ -n "$prev" ] && ! git merge-base --is-ancestor "$prev" "$GITHUB_SHA" && prev=""

if [ -n "$prev" ]; then
	range="$prev..$GITHUB_SHA"
else
	# no release before this one (or it is no longer in the history): the latest five commits
	range="$GITHUB_SHA"
	max=5
fi

total="$(git rev-list --count --no-merges "$range")"
if [ "$total" -eq 0 ]; then
	echo "- 没有新的提交（只是重新构建）"
else
	# each commit links to its page on GitHub
	git log --no-merges -n "$max" --format="- %s ([\`%h\`](https://github.com/${GITHUB_REPOSITORY}/commit/%H))" "$range"
	[ -n "$prev" ] && [ "$total" -gt "$max" ] && echo "- … 另有 $((total - max)) 个提交"
fi

if [ -n "$prev" ] && [ "$total" -gt 0 ]; then
	echo
	echo "完整对比：https://github.com/${GITHUB_REPOSITORY}/compare/${prev:0:7}...${GITHUB_SHA:0:7}"
fi

# What this firmware is built from: every pin of versions.lock, with its branch and a link to the commit
# shellcheck source=../versions.lock
. ./versions.lock
echo
echo "| 组件 | 分支 | Commit |"
echo "| --- | --- | --- |"
row() { echo "| [$1](https://github.com/$2) | $3 | [\`${4:0:7}\`](https://github.com/$2/commit/$4) |"; }
row "OpenWrt"                    openwrt/openwrt                    main   "$UPSTREAM_COMMIT"
row "feed: packages"             openwrt/packages                   master "$PACKAGES_FEED_COMMIT"
row "feed: luci"                 openwrt/luci                       master "$LUCI_FEED_COMMIT"
row "feed: routing"              openwrt/routing                    master "$ROUTING_FEED_COMMIT"
row "feed: telephony"            openwrt/telephony                  master "$TELEPHONY_FEED_COMMIT"
row "feed: video"                openwrt/video                      master "$VIDEO_FEED_COMMIT"
row "openwrt-pon-drivers"        pbs05/openwrt-pon-drivers          main   "$PON_DRIVERS_COMMIT"
row "openwrt-pon-userspace"      pbs05/openwrt-pon-userspace        main   "$PON_USERSPACE_COMMIT"
row "openwrt-sonic-fullcone"     mufeng05/openwrt-sonic-fullcone    master "$SONIC_FULLCONE_COMMIT"

echo
echo "刷机有变砖的风险，请先备份原厂闪存。"
