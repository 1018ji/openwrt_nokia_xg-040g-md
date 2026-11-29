#!/usr/bin/env bash
# Assemble ./openwrt from the pins in versions.lock:
#   1. upstream OpenWrt          (UPSTREAM_COMMIT)
#   2. our patch series          (patches/)
#   3. fullcone patch files      (SONIC_FULLCONE_COMMIT)
#   4. LuCI NPU/PPE status page  (NPU_UI_COMMIT)
#   5. feeds                     (*_FEED_COMMIT, PON_*_COMMIT)
# usage: scripts/prepare.sh [target-dir]   (default: ./openwrt)
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
dest="${1:-$root/openwrt}"
# shellcheck source=../versions.lock
. "$root/versions.lock"

# fetch <url> <commit> <dir>: shallow-fetch exactly one commit into <dir>
fetch() {
	[ -d "$3/.git" ] || { git init -q "$3"; git -C "$3" remote add origin "$1"; }
	git -C "$3" fetch -q --depth 1 origin "$2"
	git -C "$3" checkout -q -f --detach "$2"
	git -C "$3" clean -fdxq
}

# put <subdir> <file>...: copy files into <subdir> of the OpenWrt tree
put() {
	local to="$dest/$1"
	shift
	mkdir -p "$to"
	cp -f "$@" "$to/"
}

# git in the OpenWrt tree with a throwaway identity (for am and commit)
owrt_git() { git -C "$dest" -c user.name=ci -c user.email=ci@localhost "$@"; }

# 1 + 2: upstream and our patch series
fetch https://github.com/openwrt/openwrt.git "$UPSTREAM_COMMIT" "$dest"
patches=("$root"/patches/*.patch)
owrt_git am --committer-date-is-author-date "${patches[@]}"

# 3: fullcone patch files from openwrt-sonic-fullcone, committed as one change
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
sonic="$tmp/sonic"
fetch https://github.com/mufeng05/openwrt-sonic-fullcone.git "$SONIC_FULLCONE_COMMIT" "$sonic"

put target/linux/generic/hack-6.18            "$sonic"/kernel/98[4-7]-*.patch
put package/libs/libnftnl/patches             "$sonic"/patches/libnftnl/*.patch
put package/network/utils/nftables/patches    "$sonic"/patches/nftables/*.patch
put package/network/config/firewall4/patches  "$sonic"/firewall/firewall4/001-sonic-fullcone.patch
owrt_git add -A
owrt_git commit -q -m "fullcone: import openwrt-sonic-fullcone $SONIC_FULLCONE_COMMIT"

# 4: luci-app-airoha-npu. The repo root is the package itself, so it cannot be
# a feed; copy it into package/ instead.
ui="$tmp/ui"
fetch https://github.com/luanmuc/luci-app-airoha-npu.git "$NPU_UI_COMMIT" "$ui"
mkdir -p "$dest/package/luci-app-airoha-npu"
cp -r "$ui"/{LICENSE,Makefile,htdocs,po,root} "$dest/package/luci-app-airoha-npu/"
owrt_git add -A
owrt_git commit -q -m "luci-app-airoha-npu: import $NPU_UI_COMMIT"

# 5: feeds, all pinned (replaces the floating default list)
feed() { echo "src-git $1 $2^$3"; }
{
	feed packages       https://github.com/openwrt/packages.git             "$PACKAGES_FEED_COMMIT"
	feed luci           https://github.com/openwrt/luci.git                 "$LUCI_FEED_COMMIT"
	feed routing        https://github.com/openwrt/routing.git              "$ROUTING_FEED_COMMIT"
	feed telephony      https://github.com/openwrt/telephony.git            "$TELEPHONY_FEED_COMMIT"
	feed video          https://github.com/openwrt/video.git                "$VIDEO_FEED_COMMIT"
	feed pon_drivers    https://github.com/pbs05/openwrt-pon-drivers.git    "$PON_DRIVERS_COMMIT"
	feed pon_userspace  https://github.com/pbs05/openwrt-pon-userspace.git  "$PON_USERSPACE_COMMIT"
} > "$dest/feeds.conf.default"

echo "prepared $dest: openwrt ${UPSTREAM_COMMIT:0:10} + ${#patches[@]} patches + fullcone ${SONIC_FULLCONE_COMMIT:0:7}"
