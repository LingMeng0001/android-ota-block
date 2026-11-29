# Changelog

## v1.0 — 2026-11-29

首个版本。

### 功能

- 采用三级防护机制屏蔽系统更新：
  - 通过 `pm disable-user` 与 `am force-stop` 禁用组件
  - 通过 `iptables` / `ip6tables` 按 UID 阻断网络出站
  - 后台守护进程每 60 秒复查，组件被系统恢复后自动重新禁用
- 默认支持 vivo / iQOO 配置（`com.bbk.updater`、`com.vivo.cota`）
- `targets.conf` 可配置，内置小米、华为、OPPO、realme、三星及原生 AOSP 的包名参考
- 安装阶段执行环境自检（root 权限、iptables、目标组件）
- 卸载阶段自动还原（终止守护进程、删除网络规则、重新启用组件）
- 提供完整运行日志

### 已验证

- 设备：iQOO 15（vivo，Android 17）
- 结果：系统更新功能已正常屏蔽
- 开发验证环境：红魔 11 Pro+（NX809J，Android 15，KernelSU）

### 已修复问题

- `pm list packages -U` 在 `while read` 循环内调用时，标准输入被配置文件占用导致返回空结果。改为先导出 UID 表再循环查询
- UID 输出为 `1000,1001000` 的逗号多值格式。改为按 `IFS=','` 逐个下发规则，主 UID 与隔离 UID 均被屏蔽
- `appops set ... INTERNET` 在部分 ROM 返回 `Unknown operation string`。本版本已移除 AppOps 层，仅使用 iptables
