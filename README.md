# android-ota-block

> System OTA update blocker for vivo / iQOO devices.  
> 适用于 vivo / iQOO 的系统更新屏蔽模块（KernelSU / Magisk）。

一个只做一件事的模块：**让系统更新用不了**。

不卸载、不禁用其他功能、不影响开机、不动系统分区。装完重启，系统更新就废了；想恢复，在管理器里卸载即可。

---

## 适用机型

| 品牌 | 状态 |
|---|---|
| **vivo / iQOO（含 iQOO 15）** | ✅ 已测试，正常屏蔽 |
| 小米 / 红米 | ⚠️ 需在 `targets.conf` 启用 `com.android.updater` |
| 华为 / 荣耀 | ⚠️ 需在 `targets.conf` 启用 `com.huawei.android.hwouc` |
| OPPO / 一加 / realme | ⚠️ 需在 `targets.conf` 启用对应包名 |
| 三星 | ⚠️ 需在 `targets.conf` 启用 `com.wssyncmldm` |

**默认只启用 vivo / iQOO 的两个组件**，其他品牌需自行取消注释。

---

## 工作原理

三层防护，逐级兜底：

| 层级 | 动作 | 效果 |
|---|---|---|
| **① 禁用组件** | `pm disable-user` + `am force-stop` | 系统更新入口失效，点不进去 |
| **② 断网** | `iptables` / `ip6tables` 按 UID 插入 REJECT | 即使被拉活，也连不上 OTA 服务器 |
| **③ 守护** | 后台每 60 秒复查 | 被系统自恢复后，60 秒内自动压回 |

第 ③ 层是关键。vivo 有完整性自检，会尝试恢复被禁用的系统组件；守护进程会持续维持状态。

### 处理的目标

默认 `targets.conf`：

```conf
com.bbk.updater    # 系统更新主应用（设置里的更新入口）
com.vivo.cota      # 后台 OTA 服务（静默下载/推送）
```

---

## 安装

1. 下载 `iqoo_ota_block.zip`
2. 在 **KernelSU** 或 **Magisk** 管理器里选择「从本地安装」
3. 重启

安装时会有环境自检提示：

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
# 看运行日志
su -c "cat /data/adb/modules/iqoo_ota_block/run.log"

# 看目标是否被禁用
su -c "pm list packages -d | grep -E 'bbk.updater|vivo.cota'"

# 看网络规则
su -c "iptables-save | grep '^-A OUTPUT.*uid-owner'"
```

正常日志长这样：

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

**在 KernelSU / Magisk 管理器里点「卸载」**，会触发 `uninstall.sh` 自动还原：

1. 终止守护进程
2. 删除全部 iptables / ip6tables 规则
3. 重新启用被禁用的组件

> ⚠️ 不要只删 zip 文件或模块目录，那样不会触发还原脚本，规则会残留到下次重启。

---

## 配置

编辑 `/data/adb/modules/iqoo_ota_block/targets.conf`，一行一个包名，`#` 开头为注释。改完重启，或手动执行：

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

## 设计取舍

| 决定 | 原因 |
|---|---|
| **不用 AppOps 撤销 INTERNET** | AppOps 会让系统标记该应用「无网络权限」，部分 ROM 会弹提示或让应用自身报错。纯 iptables 更干净 |
| **先 dump UID 表再循环** | `pm list packages -U` 在 `while read` 循环内调用会因 stdin 被 conf 占用而拿不到数据。落盘后查表又快又稳 |
| **支持逗号多 UID** | `pm list packages -U` 输出形如 `uid:1000,1001000`（主 UID + 隔离 UID），两个都要封 |
| **守护周期 60 秒** | 兼顾响应速度与耗电。系统自恢复通常在几分钟内发生，60 秒足够 |

---

## 已知限制

- **需要 root**（KernelSU / Magisk）
- 某些 ROM 可能因完整性自检而反复尝试恢复，守护会持续对抗，但会带来少量电量消耗
- `REJECT` 比 `DROP` 更好排查（会立刻返回错误，应用不会卡在等待超时）
- 不支持无 root 环境

---

## 许可证

MIT
