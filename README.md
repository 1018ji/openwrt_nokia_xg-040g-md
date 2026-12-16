# OpenWrt for XG-040G-MD

Nokia XG-040G-MD（UBI 分区布局），带 xPON 支持，以补丁系列的形式叠在**上游 OpenWrt** 之上，由 GitHub Actions 构建并发布。PON 相关部分移植自 [PonWrt](https://github.com/pbs05/ponwrt)。

| 路径 | 说明 |
| --- | --- |
| `versions.lock` | **所有**固定的外部提交（OpenWrt、fullcone、feeds），升级时只改这个文件 |
| `patches/` | 打到 OpenWrt 上的 `git am` 补丁系列：xPON 内核补丁、设备（DTS + 板级）、libnftnl 编译修复、连接数上限、procd 看门狗超时、启动日志清理（overlayfs xino、gpio-button-hotplug 内核污染提示）、去掉 airoha_fan 脚本、`/etc/openwrt_release` 新增 `DISTRIB_BUILD`，最后是首次启动默认值 |
| `feed-patches/<feed>/` | 打到各 feed 上的补丁，在 `feeds update` 之后应用：luci（状态页及其显示设置、去掉 iwinfo、精简菜单、防火墙页的 fullcone 选项）、packages（Rust 使用预编译 LLVM）、pon_userspace（ip-tiny） |
| `config/xg-040g-md.config` | `make defconfig` 的种子配置，按主题分组 |
| `scripts/prepare.sh` | 按固定版本组装 `./openwrt`：上游、补丁、fullcone 文件、feeds 列表 |
| `scripts/apply-feed-patches.sh` | 把每个 `feed-patches/<feed>` 应用到 `<feeds-dir>/<feed>`，可重复运行 |
| `scripts/fetch-rust-llvm.sh` | 在工作流最开始下载 Rust 的预编译 LLVM，文件没了就在这里立即失败 |
| `scripts/release-notes.sh` | 生成 release 说明：列出自上一个 release 以来的提交，并附完整对比链接 |
| `.github/workflows/build.yml` | 手动构建，可选发布 |

## 本地构建（Linux）

```sh
scripts/prepare.sh                           # -> ./openwrt
cd openwrt
./scripts/feeds update -a
../scripts/apply-feed-patches.sh feeds       # luci、packages、pon_userspace 三个 feed 的补丁
./scripts/feeds install -a
cp ../config/xg-040g-md.config .config && make defconfig
make download -j$(nproc) && make -j$(nproc)
# 镜像：bin/targets/airoha/an7581/*nokia_xg-040g-md-ubi*.itb
```

## 在 GitHub 上构建

工作流只能手动运行：*Actions → Build Nokia XG-040G-MD → Run workflow*。

- **release**：开启时发布一个 release，标签为 `r<运行序号>-<提交日期>-<短提交号>`（如 `r24-20261202-26763f9`，运行序号就是 Actions 列表里的 `#24`，提交日期按北京时间）（保留最近 5 个），说明里列出自上一个 release 以来的提交；关闭时只构建，镜像在这次运行的 *Artifacts* 里（保留 14 天）。
- **cache**（默认开启）：分层缓存，所以只有第一次运行慢。

  | 层 | 内容 | key 取决于 |
  | --- | --- | --- |
  | dl | 源码包、Rust 预编译 LLVM | `versions.lock`、packages feed 补丁、`fetch-rust-llvm.sh` |
  | toolchain | 主机工具、gcc/libc | `UPSTREAM_COMMIT` |

  改动 `patches/` 或 `config/` 不会让这两层失效。key 完全匹配不到时，回退到该层最新的旧缓存。固件本身编译出来的东西不缓存（没有 ccache）：内核、软件包和 Rust 每次都重新构建。每一层一生成就立即保存，所以构建失败时 toolchain 仍然保留。

只发布 `.itb` 镜像（sysupgrade 和 recovery），命名为 `xg-040g-md-<version>-sysupgrade.itb` 和 `xg-040g-md-<version>-recovery.itb`，每个附带一个 `<名称>.itb.sha256`。

## 升级基础版本

1. 修改 `versions.lock` 里的提交。
2. 运行 `scripts/prepare.sh`。如果某个补丁应用失败，在 `./openwrt` 里修好后重新导出：`. versions.lock && git -C openwrt format-patch -N -o patches "$UPSTREAM_COMMIT"..HEAD`（最上面的导入提交由脚本重新生成，导出时不要带上）。feed 补丁由 `scripts/apply-feed-patches.sh` 在 `feeds update` 之后应用并检查。

## 与官方 OpenWrt 的差异

- **xPON**：移植自 PonWrt 的内核补丁，加上 `pon_drivers` / `pon_userspace` 两个 feed。`airoha-pond` 依赖 `ip-tiny` 而不是 `ip-full`（它只执行 `ip link set up/down`）。
- **Rust 工具链**（`airoha-ponctl` 和 `airoha-pond` 需要）使用 Rust CI 的预编译 LLVM，不自己编译 LLVM，因为那是最耗时的部分（`feed-patches/packages`）。Rust 的 CI 会删除旧的 LLVM 构建，这也是 OpenWrt 关掉它的原因；`scripts/fetch-rust-llvm.sh` 在源码下载完之后立即获取这个文件，文件没了就在几分钟内失败。到那时去掉这个 feed 补丁和这个脚本，改回从源码编译 LLVM。
- **全锥形 NAT**（Fullcone）来自 [openwrt-sonic-fullcone](https://github.com/mufeng05/openwrt-sonic-fullcone)，对每个开启了 masquerade 的区域生效（`defaults.fullcone`、区域的 `fullcone`、可选的 `fullcone_proto`）。它会修改 `nf_nat_core`，请在设备上连同 PPE 卸载一起验证。防火墙页面也有对应的选项（全局开关、按区域开关、协议；含中文），来自 `feed-patches/luci/0003`。
- **连接数上限** `nf_conntrack_max=65536`（512 MB 内存下自动大小约为 16k）。
- **看门狗超时** procd 使用 24 秒（默认 30 秒）。Airoha 看门狗最大只到 28 秒，所以 30 秒会被拒绝（`WDT failed to set timeout 30s`），procd 再回退到驱动的 24 秒；现在直接请求 24 秒。
- **启动日志清理**：overlayfs 不再自动使用 xino（下层 squashfs 没有 UUID，每次开机都会提示 `null uuid detected`，实际行为不变）；`gpio-button-hotplug` 声明为树内模块（不再打 `loading out-of-tree module taints kernel`）。
- **首页显示设置**（`feed-patches/luci/0004`）：页面标题「状态」右侧有一个绿色的「设置」按钮（不放在页头，因为手机上页头的小标签太小又会竖着叠起来），点开选择首页显示什么：系统、内存、存储的每一行，端口状态整个面板，网络面板的「网络信息」（IPv4/IPv6 上游两张卡片）和「活动连接」「在线用户」「总上传带宽」「总下载带宽」各自独立，DHCP 租约的 DHCPv4 标题、DHCPv4 表格、DHCPv6 标题、DHCPv6 表格、自生成 IPv6 地址（RFC 9686）的标题和表格各自独立（旧版本里的 `network`、`dhcp.dhcp4`、`dhcp.dhcp6` 隐藏项不再生效）。面板的组头勾选框按细项状态显示全选、半选或空。在弹窗里点「保存」后，先暂存为“未保存的配置”，再“保存并应用”才永久生效；点「关闭」或按 Esc 则放弃这次修改。设置保存在 `/etc/config/overview`（刷机升级时保留），只记录被隐藏的项，所以以后新增的行默认显示。
- **状态页**（`feed-patches/luci`）：
  - 每条 DHCPv4 租约的主机名旁有一个可编辑的名称（铅笔图标），按 MAC 保存在 `/etc/config/device_aliases`，刷机升级时保留。只改变页面显示，DNS 和 DHCP 地址分配不受影响，DHCPv6 保持上游行为。保存只会让页头的“未保存的配置”提示亮起，由常规的“保存并应用”生效。
  - 系统面板：*温度*（`CPU: x °C, PON: y °C`）和带核数的*架构*（`ARMv8 Processor rev 4 x 4`），和 *PPE 流表*（`PPE0: 已绑定/总数, PPE1: 已绑定/总数[, DRAM: ...]`，由 `/usr/libexec/luci-ppe-summary` 读 `/sys/kernel/debug/ppe/entries`，内核遍历流表要约 0.2 秒，所以最多每 15 秒读一次，其间的轮询沿用上次的值），来自 `feed-patches/luci/0004`。读不到的值不显示。
  - 系统面板的*编译版本*（`r24-20261202-26763f9`，与 release 标签一致），排在 *PPE 流表* 下面。它来自 `/etc/openwrt_release` 的 `DISTRIB_BUILD`（`patches/0011`，工作流在构建时通过 `CONFIG_VERSION_BUILD` 写入，`DISTRIB_RELEASE` 和“固件版本”不受影响）。本地构建默认没有这个值，这一行就不显示。和其他行一样可以在首页「设置」里隐藏。
  - DHCPv4 租约表去掉了 DUID 和 IAID 两列（`feed-patches/luci/0004`）；DHCPv6 租约表保持不变。“预留 IP”按租约数据匹配，不受影响。
  - 网络面板的表格在「活动连接」下面多了三行（`feed-patches/luci/0004`，来自 zWRT）：*在线用户*（`br-lan` 上已解析的 ARP 条目数，新增的 rpcd 方法 `luci.getOnlineUsers`）、*总上传带宽* 和 *总下载带宽*（WAN 物理设备的实时速率：顺着 PPPoE 和 VLAN 往下找，`pppoe-wan` 在 `pon0.10` 上就统计 `pon0`；进度条的容量取链路速度，设备不上报时按 10 Gbps 算）。速率读 `/sys/class/net/<设备>/statistics` 的两次采样，上一次轮询是第一个样本，首次加载没有速率（显示 `?`），约 0.6 秒后自动再取一次，间隔不足 0.5 秒时沿用上一次的值，计数器回退时这一轮显示 `?`。三行可以在首页「设置」里分别隐藏。
  - 加载速度（`feed-patches/luci/0004`）：页面不再等所有面板都取完数据才显示，每个面板各自取数、各自填入，数据到之前，系统、内存、存储、网络四个面板先显示各行的 `?`（进度条行显示空进度条），页面高度基本固定，不会因为面板陆续出现而跳动，慢的（如执行 `ponctl` 读 PON 温度）不会拖住其他面板；首页「设置」里隐藏的项不再请求数据——主机名、型号、内核版本、架构、LuCI 版本、核数、编译版本、连接数上限这些页面打开期间不会变的值只读一次，系统、内存、存储三个面板每次轮询共用一次 `system info` 请求；整个面板隐藏就完全不加载，隐藏的行（温度、PPE 流表、核数、编译版本、本地时间、网络信息、活动连接、在线用户、两个带宽行、存储各行）跳过各自的请求，重新打开时立即加载（DHCP 面板只能整体跳过）。
  - 翻译缓存（`feed-patches/luci/0004`）：`admin/translations` 是 `<head>` 里阻塞渲染的脚本，在这台设备上生成一次要约 235 毫秒，LuCI 默认回 `Cache-Control: no-cache`，每次打开页面都要重新生成。现在改为 `max-age=86400`，bootstrap 主题的页头请求 `translations/<语言>?v=<LuCI 版本>-<软件包数据库修改时间>`（和 `luci.js` 的后缀一样），所以刷新固件或安装任何软件包（包括语言包）后 URL 会变，缓存不会拿到旧的翻译。
  - 首页去掉了 DSL 和无线两个面板（`feed-patches/luci/0004` 删除 `50_dsl.js`、`60_wifi.js` 及它们的权限组）：这台设备两者都没有，它们每次轮询还要多发请求。要启用无线时，把 `feed-patches/luci/0001` 去掉的依赖和这两个文件一起加回来。
  - 去掉了“系统 > 插件”和“网络 > 网络诊断”两个菜单。
- **首次启动默认值**（`99-custom-defaults`，一个脚本；改里面的值就能调整；恢复出厂设置后会再次运行，保留配置的 sysupgrade 不会）：
  - WAN：PON 口上的 VLAN 10 PPPoE 拨号（`pon0.10`），没有 `wan6`；PPPoE 账号密码到设备上自己填（LuCI → 网络 → 接口 → wan）
  - LAN `192.168.100.1/24`，IPv6 前缀分配长度 64，不使用 ULA 前缀
  - DHCPv4 地址池起始 100，数量 150（100 到 249），租约 30 分钟
  - LAN 上关闭 DHCPv6、路由器通告和 NDP 代理（所以在重新开启路由器通告之前，LAN 客户端拿不到 IPv6 地址）
  - 时区 `Asia/Shanghai`，24 小时制，NTP 只用 `ntp.aliyun.com` 和 `ntp1.aliyun.com`（不用运营商通过 DHCP 下发的服务器）
  - LuCI 使用简体中文和 Bootstrap 主题
  - Dropbear 只监听 LAN
  - 开启流量卸载（含硬件 PPE 卸载），全局开启全锥形 NAT，并对每个开启 masquerade 的区域开启

## 未包含的内容

- 原厂分区布局的 `nokia_xg-040g-md` 配置（没有 PON 校准单元），以及 PonWrt 的 `md-ubi-usb-sfp` 变体（把 USB 3.0 SerDes 用作第 5 个 2.5G 口）。
- 来自 PonWrt 的：`980-revert-fraglist-gro-by-default`、`999-mt7530-trap-frames-to-conduit`（与 PON 无关）以及去掉 `linux,usable-memory-range`。
- 来自 openwrt-sonic-fullcone 的：fw3 和 iptables 补丁（它的 LuCI 补丁有使用，见 `feed-patches/luci/0003`）。
- **无线相关依赖**（`libiwinfo`、`rpcd-mod-iwinfo`，以及只用于生成 Wi-Fi 二维码的 `luci-lib-uqr`）：这台设备没有无线，所以 luci 的状态页和网络页不再依赖它们。要启用无线时，在 `feed-patches/luci/0001` 里把依赖加回去。
- **USB 驱动**（usb-core、xhci、usb3、存储、文件系统、端口指示灯）。这个口只供电：`kmod-regulator-userspace-consumer` 保留，因为它让 5 V 电源保持开启；没有它，内核会在开机后不久把没人使用的稳压器关掉。
- **内核**：符号表（`KALLSYMS`，解压后约 1 MB，所以 oops 回溯里只有原始地址；要调试崩溃时再打开）、`KERNEL_WERROR`、MPTCP、SRv6、io_uring、AIO、swap、core dump、fanotify、cgroups、net/user/time 命名空间、mqueue 以及组播路由（没有 IPTV）。`procd-ujail` 保留，它只需要 base、UTS、IPC 和 PID 命名空间。
- **`airoha_fan` 开机脚本**：它只设置 Gemtek W1700K / XR1710G 上 nct7802 风扇控制器的转速曲线，这台设备没有风扇，脚本什么也不做（`patches/0010`）。
- **用户空间**：Dropbear 的客户端、agent、远程转发和 FIDO 密钥，以及少数 busybox 小程序（brctl、swap、loop 和 cifs 挂载、netmsg）。

刷机有变砖的风险，请先备份原厂闪存。
