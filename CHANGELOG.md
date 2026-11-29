# Changelog

## v1.0 — 2026-11-29

首个版本。

### 功能

- 三级防护屏蔽系统更新：
  - `pm disable-user` + `am force-stop` 禁用组件
  - `iptables` / `ip6tables` 按 UID 封禁网络出站
  - 后台守护每 60 秒复查，被系统自恢复后自动压回
- 支持 vivo / iQOO 默认配置（`com.bbk.updater`、`com.vivo.cota`）
- `targets.conf` 可配置，内置小米 / 华为 / OPPO / realme / 三星 / AOSP 包名参考
- 安装时环境自检（root、iptables、目标包）
- 卸载时自动还原（杀守护、删规则、重新启用组件）
- 完整运行日志

### 已验证

- 设备：iQOO 15（vivo，Android 17）
- 结果：系统更新正常屏蔽
- 开发验证环境：红魔 11 Pro+（NX809J，Android 15，KernelSU）

### 修过的问题

- `pm list packages -U` 在 `while read` 循环内调用时因 stdin 被 conf 占用而返回空 → 改为先落盘 UID 表再循环查表
- UID 输出为 `1000,1001000` 逗号多值格式 → 按 `IFS=','` 逐个下发规则，主 UID 与隔离 UID 都封
- `appops set ... INTERNET` 在部分 ROM 报 `Unknown operation string` → 本版本已彻底移除 AppOps 层，只用 iptables
