#!/system/bin/sh
# ============================================================
# ota_block / customize.sh
# 安装时执行的初始化脚本（KernelSU / Magisk 通用）
#
# 作用:
#   1. 显示安装提示
#   2. 确保脚本有执行权限（zip 打包会丢失 755）
#   3. 检查环境（root / iptables）
#   4. 记录安装日志
# ============================================================

SKIPUNZIP=0

ui_print "=========================================="
ui_print " iQOO15 system update disabled"
ui_print " 版本: v1.0   作者: LM"
ui_print "=========================================="
ui_print ""

# ---- 设置脚本权限 ----
ui_print "- 设置脚本执行权限"
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh"   0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/customize.sh" 0 0 0755

# ---- 检查 root 环境 ----
ui_print "- 检查 root 环境"
if [ "$(id -u)" != "0" ]; then
    ui_print "  !! 警告: 当前非 root 环境，模块可能无法正常工作"
else
    ui_print "  ✓ root 权限正常 (uid=0)"
fi

# ---- 检查 iptables ----
ui_print "- 检查 iptables"
if command -v iptables >/dev/null 2>&1; then
    ui_print "  ✓ iptables: $(command -v iptables)"
else
    ui_print "  !! 未找到 iptables，第2层断网将失效"
fi

if command -v ip6tables >/dev/null 2>&1; then
    ui_print "  ✓ ip6tables: $(command -v ip6tables)"
else
    ui_print "  !! 未找到 ip6tables，IPv6 断网将失效"
fi

# ---- 检查目标包 ----
ui_print "- 检查目标组件"
for PKG in com.bbk.updater com.vivo.cota; do
    if pm list packages 2>/dev/null | grep -qF "package:${PKG}"; then
        ui_print "  ✓ $PKG 存在"
    else
        ui_print "  - $PKG 未检测到（非 vivo/iQOO 设备可忽略）"
    fi
done

# ---- 清理旧版本残留 ----
ui_print "- 清理旧版本残留"
rm -f "$MODPATH/.lock" "$MODPATH/run.log" "$MODPATH/.watchdog.pid" 2>/dev/null

ui_print ""
ui_print "=========================================="
ui_print " 安装完成，重启后生效"
ui_print " 日志: /data/adb/modules/iqoo_ota_block/run.log"
ui_print "=========================================="
ui_print ""