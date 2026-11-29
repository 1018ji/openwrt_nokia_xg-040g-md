# XG-040G-MD on OpenWrt

Nokia XG-040G-MD (UBI, plus the UBI-USB-SFP variant) with xPON support, carried
as a patch series on top of **upstream OpenWrt**, built and released by GitHub Actions.
The PON bits are ported from [PonWrt](https://github.com/pbs05/ponwrt).

| Path | What |
| --- | --- |
| `UPSTREAM_COMMIT` | Pinned upstream OpenWrt commit (bump by hand) |
| `patches/` | `git am` series: kernel xPON patches, DTS, board/image, feeds |
| `config/xg-040g-md.config` | Build seed (both MD UBI profiles + LuCI + PON UI) |
| `scripts/prepare.sh` | Fetch the pinned commit and apply `patches/` |
| `.github/workflows/build.yml` | Build; on manual run with a tag, publish a release |

## Build locally (Linux)

```sh
scripts/prepare.sh            # -> ./openwrt
cd openwrt
./scripts/feeds update -a && ./scripts/feeds install -a
cp ../config/xg-040g-md.config .config && make defconfig
make download -j$(nproc) && make -j$(nproc)
# images: bin/targets/airoha/an7581/*nokia_xg-040g-md-ubi*
```

## Release

Actions -> *Build Nokia XG-040G-MD* -> Run workflow, fill in a tag
(empty tag = build only, artifacts kept 7 days).

## Bumping the base

1. Change `UPSTREAM_COMMIT`.
2. `scripts/prepare.sh` — if a patch fails, fix it in `./openwrt` (`git am --3way`/edit),
   then re-export: `git -C openwrt format-patch -N -o patches "$(cat UPSTREAM_COMMIT)"..HEAD`.

## Notes

- The stock-layout `nokia_xg-040g-md` profile is removed (no PON calibration cells); only the UBI layout is supported.
- Not taken from PonWrt: `980-revert-fraglist-gro-by-default` and `999-mt7530-trap-frames-to-conduit` (not PON-specific), and PonWrt's removal of `linux,usable-memory-range`.
- Feeds `pon_drivers` / `pon_userspace` are pinned to commits in the feeds patch.
- Flashing can brick the device. Back up the stock flash first.
