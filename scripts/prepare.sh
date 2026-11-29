#!/usr/bin/env bash
# Build ./openwrt from the pins in versions.lock:
#   1. upstream OpenWrt at UPSTREAM_COMMIT
#   2. our patch series (patches/)
#   3. third-party fullcone patches at SONIC_FULLCONE_COMMIT
#   4. feeds (packages, luci, routing, telephony, video, PON drivers/userspace) at their pinned commits
# usage: scripts/prepare.sh [target-dir]   (default: ./openwrt)
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
dest="${1:-$root/openwrt}"
# shellcheck source=../versions.lock
. "$root/versions.lock"

# fetch_commit <repo-url> <commit> <dir>: shallow-fetch one exact commit
fetch_commit() {
	[ -d "$3/.git" ] || { git init -q "$3"; git -C "$3" remote add origin "$1"; }
	git -C "$3" fetch -q --depth 1 origin "$2"
	git -C "$3" checkout -q -f --detach "$2"
	git -C "$3" clean -fdxq
}

fetch_commit https://github.com/openwrt/openwrt.git "$UPSTREAM_COMMIT" "$dest"

git_dest() { git -C "$dest" -c user.name=ci -c user.email=ci@localhost "$@"; }
git_dest am --committer-date-is-author-date "$root"/patches/*.patch

# --- fullcone: copy the third-party patch files into the tree ---
sonic="$(mktemp -d)"
trap 'rm -rf "$sonic"' EXIT
fetch_commit https://github.com/mufeng05/openwrt-sonic-fullcone.git "$SONIC_FULLCONE_COMMIT" "$sonic"

install_patches() { # <src-glob...> -- <dest-dir>
	local dir="${!#}" n=$(($# - 1))
	mkdir -p "$dest/$dir"
	cp -f "${@:1:$n}" "$dest/$dir/"
}
install_patches "$sonic"/kernel/98[4-7]-*.patch                         target/linux/generic/hack-6.18
install_patches "$sonic"/patches/libnftnl/*.patch                       package/libs/libnftnl/patches
install_patches "$sonic"/patches/nftables/*.patch                       package/network/utils/nftables/patches
install_patches "$sonic"/firewall/firewall4/001-sonic-fullcone.patch    package/network/config/firewall4/patches
git_dest add -A
git_dest commit -q -m "fullcone: import openwrt-sonic-fullcone $SONIC_FULLCONE_COMMIT"

# --- feeds, all pinned (replaces the floating default list) ---
cat > "$dest/feeds.conf.default" <<FEEDS
src-git packages https://github.com/openwrt/packages.git^$PACKAGES_FEED_COMMIT
src-git luci https://github.com/openwrt/luci.git^$LUCI_FEED_COMMIT
src-git routing https://github.com/openwrt/routing.git^$ROUTING_FEED_COMMIT
src-git telephony https://github.com/openwrt/telephony.git^$TELEPHONY_FEED_COMMIT
src-git video https://github.com/openwrt/video.git^$VIDEO_FEED_COMMIT
src-git pon_drivers https://github.com/pbs05/openwrt-pon-drivers.git^$PON_DRIVERS_COMMIT
src-git pon_userspace https://github.com/pbs05/openwrt-pon-userspace.git^$PON_USERSPACE_COMMIT
FEEDS

echo "prepared $dest: openwrt $UPSTREAM_COMMIT + $(ls "$root"/patches/*.patch | wc -l) patches + fullcone $SONIC_FULLCONE_COMMIT"
