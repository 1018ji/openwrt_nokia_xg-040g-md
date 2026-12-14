# PPE 流表汇总（手动调用）

首页原来有一行「PPE 流表」，现在已移除（见 `feed-patches/luci/0002`）。这里记录取数据的方法，方便需要时在设备上手动运行。

## 数据源

内核 debugfs：`/sys/kernel/debug/ppe/entries`，每行一条 PPE 流表项：

```
<十六进制索引> <状态> <类型> <子类型> orig=... new=... eth=... ib1=... ib2=... packets=... bytes=...
0001c UNB IPv4 5T orig=192.168.100.2:50000->216.152.149.244:62608 new=... packets=0 bytes=0
```

- 状态：`BND` 已绑定（已被硬件卸载），`UNB` 未绑定。
- 类型：只统计 `IPv4` 和 `IPv6`。
- 索引分段：小于 `0x2000`（8192）属于 PPE0，小于 `0x4000`（16384）属于 PPE1，其余属于共享的 DRAM 表。

需要 debugfs 已挂载（`mount | grep debugfs`），没有 PPE 或没挂载时文件不存在。

## 脚本

保存为 `/usr/libexec/luci-ppe-summary`（`chmod +x`），或者直接粘到 shell 里运行：

```sh
#!/bin/sh
# Summarise the Airoha PPE flow table as "PPE0: bound/total, PPE1: ..., DRAM: ...".
# Prints nothing when the table is not available (no PPE, debugfs not mounted).
entries=/sys/kernel/debug/ppe/entries

[ -r "$entries" ] || exit 0

awk '
	function hex(s,   i, n) {
		n = 0
		s = tolower(s)
		for (i = 1; i <= length(s); i++)
			n = n * 16 + index("0123456789abcdef", substr(s, i, 1)) - 1
		return n
	}
	function seg(name, e) {
		return sprintf("%s: %d/%d", name, b[e], t[e])
	}
	# Lines are "<hex index> <state> <type> ..."; indexes below 8192 belong to
	# PPE0, below 16384 to PPE1 and the rest to the shared DRAM table.
	/^[0-9a-fA-F]+ / && ($3 == "IPv4" || $3 == "IPv6") {
		i = hex($1)
		e = (i < 8192) ? 0 : (i < 16384) ? 1 : 2
		t[e]++
		if ($2 == "BND") b[e]++
	}
	END {
		printf("%s, %s", seg("PPE0", 0), seg("PPE1", 1))
		if (t[2]) printf(", %s", seg("DRAM", 2))
	}
' "$entries" 2>/dev/null
```

## 手动调用

```sh
ssh root@192.168.100.1 /usr/libexec/luci-ppe-summary
# PPE0: 3/36, PPE1: 3/37
```

输出格式是 `已绑定数/总数`，有 DRAM 表项时末尾多一段 `, DRAM: b/t`。

只想看原始数据或快速数一下：

```sh
cat /sys/kernel/debug/ppe/entries | head            # 原始表项
grep -c ' BND ' /sys/kernel/debug/ppe/entries       # 已绑定总数（不分 PPE0/PPE1）
```

## 开销

在设备上实测：单独 `cat` 这个文件要 150–230ms，整个脚本约 170–190ms。时间主要花在内核遍历流表上，awk 解析只占 20–40ms，所以换成别的实现也省不了多少。

这段内核时间会被计进 `/proc/stat`，不要在测 CPU 使用率的同时频繁调用。

## 以后想放回 LuCI

1. 把脚本放到 `/usr/libexec/luci-ppe-summary`（luci-mod-status 的 `root/usr/libexec/`），`chmod +x`。
2. rpcd 权限（`luci-mod-status-index.json` 的 `read.file`）加上：

   ```json
   "/usr/libexec/luci-ppe-summary": [ "exec" ]
   ```

   同时 `read.ubus` 里要有 `"cgi-io": [ "exec" ]`（现在因为 ponctl 温度已经保留）。
3. `10_system.js` 里读取：

   ```js
   function readPpeSummary() {
   	return L.resolveDefault(fs.exec_direct('/usr/libexec/luci-ppe-summary'), '').then(function(text) {
   		return String(text || '').trim();
   	});
   }
   ```

   取到非空文本后，在 `fields` 里加一行 `_('PPE flow table')`，并在 `ids` 里加 `'ppe'`，让首页「设置」能隐藏它；`index.js` 的设置列表里也要有对应项。
4. 为了不拖慢首次加载，建议页面渲染后再异步取，不要放进 `load()` 的 `Promise.all`；并且排在 CPU 采样之后。
