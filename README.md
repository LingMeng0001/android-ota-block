# android-ota-block

> System OTA update blocker for vivo / iQOO devices.  
> 适用于 vivo / iQOO 设备的系统更新屏蔽模块（KernelSU / Magisk）。

本模块仅实现单一功能：阻断系统更新流程。

不卸载应用，不禁用其他组件，不介入开机引导流程，不写入系统分区。安装并重启后系统更新功能失效；如需恢复，于模块管理器中卸载即可。

---

## 适用机型

| 品牌 | 状态 |
|---|---|
| **vivo / iQOO（含 iQOO 15）** | 已测试，系统更新可正常屏蔽 |
| 小米 / 红米 | 需在 `targets.conf` 中启用 `com.android.updater` |
| 华为 / 荣耀 | 需在 `targets.conf` 中启用 `com.huawei.android.hwouc` |
| OPPO / 一加 / realme | 需在 `targets.conf` 中启用对应包名 |
| 三星 | 需在 `targets.conf` 中启用 `com.wssyncmldm` |

默认配置仅启用 vivo / iQOO 的两个组件，其他品牌需自行取消注释。

---

## 工作原理

采用三级防护机制，逐级兜底：

| 层级 | 动作 | 效果 |
|---|---|---|
| **一、禁用组件** | `pm disable-user` + `am force-stop` | 系统更新入口失效，无法进入 |
| **二、阻断网络** | `iptables` / `ip6tables` 按 UID 插入 REJECT 规则 | 组件即使被唤起，也无法连接 OTA 服务器 |
| **三、后台守护** | 每 60 秒复查组件启用状态 | 组件被系统恢复后，于 60 秒内重新禁用 |

第三级为关键环节。vivo 系统具备完整性自检机制，可能恢复被禁用的系统组件；守护进程用于持续维持屏蔽状态。

### 默认目标组件

`targets.conf` 默认内容：

```conf
com.bbk.updater    # 系统更新主应用（设置内的更新入口）
com.vivo.cota      # 后台 OTA 服务（静默下载与推送）
```

---

## 安装

1. 下载 `iqoo_ota_block.zip`
2. 于 **KernelSU** 或 **Magisk** 管理器中选择「从本地安装」
3. 重启设备

安装过程将执行环境自检并输出以下信息：

```
==========================================
 iQOO15 system update disabled
 版本: v1.0   作者: LM
==========================================

- 设置脚本执行权限
- 检查 root 环境
  ✓ root 权限正常 (uid=0)
- 检查 iptables
  ✓ iptables: /system/bin/iptables
  ✓ ip6tables: /system/bin/ip6tables
- 检查目标组件
  ✓ com.bbk.updater 存在
  ✓ com.vivo.cota 存在
- 清理旧版本残留

==========================================
 安装完成，重启后生效
 日志: /data/adb/modules/iqoo_ota_block/run.log
==========================================
```

---

## 验证

```sh
# 查看运行日志
su -c "cat /data/adb/modules/iqoo_ota_block/run.log"

# 查看目标组件是否处于禁用状态
su -c "pm list packages -d | grep -E 'bbk.updater|vivo.cota'"

# 查看网络规则
su -c "iptables-save | grep '^-A OUTPUT.*uid-owner'"
```

正常运行日志示例如下：

```
[11-29 16:44:04] ===== ota_block 启动 =====
[11-29 16:44:04] 系统就绪，耗时 0s
[11-29 16:44:04] [发现] com.android.egg (uid=10294,1010294)
[11-29 16:44:04] [处理] com.android.egg 禁用=ok ipv4=ok ipv6=ok
[11-29 16:44:04] ===== 首轮完成，进入守护模式 =====
[11-29 16:45:05] [守护] com.android.egg 被自恢复，已重新禁用
```

---

## 卸载

于 KernelSU / Magisk 管理器中执行「卸载」，将触发 `uninstall.sh` 自动还原：

1. 终止守护进程
2. 删除全部 iptables / ip6tables 规则
3. 重新启用被禁用的组件

> 注意：不应仅删除 zip 文件或模块目录。此方式不会触发还原脚本，网络规则将保留至下一次重启。

---

## 配置

编辑 `/data/adb/modules/iqoo_ota_block/targets.conf`，每行填写一个包名，`#` 起始行为注释。修改后需重启设备，或手动执行：

```sh
su -c "sh /data/adb/modules/iqoo_ota_block/service.sh"
```

其他品牌包名参考：

| 品牌 | 包名 |
|---|---|
| 小米 / 红米 | `com.android.updater` |
| 华为 / 荣耀 | `com.huawei.android.hwouc` |
| OPPO | `com.oplus.ota` / `com.coloros.ota` |
| realme | `com.realme.ota` |
| 三星 | `com.wssyncmldm` |
| 原生 AOSP | `com.android.updater` |

---

## 设计说明

| 决策 | 理由 |
|---|---|
| 未采用 AppOps 撤销 INTERNET 权限 | AppOps 会使系统将该应用标记为「无网络权限」，部分 ROM 会因此弹出提示或导致应用自身报错。纯 iptables 方案不产生此类副作用 |
| 先导出 UID 表再循环处理 | `pm list packages -U` 在 `while read` 循环内调用时，标准输入会被配置文件占用，导致无法获取数据。改为先落盘再查表，兼顾正确性与执行效率 |
| 支持逗号分隔的多 UID | `pm list packages -U` 输出格式为 `uid:1000,1001000`（主 UID 与隔离 UID），二者均需下发规则 |
| 守护周期为 60 秒 | 在响应速度与能耗之间取平衡。系统自恢复通常在数分钟内发生，60 秒间隔足以覆盖 |

---

## 已知限制

- 需具备 root 权限（KernelSU / Magisk）
- 部分 ROM 因完整性自检会反复尝试恢复组件，守护进程将持续对抗，并产生少量额外功耗
- 网络规则采用 `REJECT` 而非 `DROP`，便于排查；应用侧将立即收到错误而靝딙等待超时
- 不支持无 root 环境

---

## 许可证

MIT
