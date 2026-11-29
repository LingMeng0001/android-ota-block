#!/system/bin/sh
# ============================================================
# ota_block / uninstall.sh
# 卸下模块时恢复一切：
#   1. 杀掉守护进程
#   2. 删除 iptables / ip6tables 规则
#   3. 重新启用被禁用的组件
# ============================================================

MODDIR=${0%/*}
[ -f "$MODDIR/module.prop" ] || MODDIR=/data/adb/modules/iqoo_ota_block
CONF="$MODDIR/targets.conf"
ULOG=/data/local/tmp/ota_block_uninstall.log

export PATH=/system/bin:/system/xbin:/system_ext/bin:$PATH

: > "$ULOG"

# ---- 1. 杀守护 ----
if [ -f "$MODDIR/.watchdog.pid" ]; then
    PID=$(cat "$MODDIR/.watchdog.pid" 2>/dev/null)
    if [ -n "$PID" ]; then
        kill -9 "$PID" 2>/dev/null
        echo "[守护] 已终止 PID=$PID" >> "$ULOG"
    fi
    rm -f "$MODDIR/.watchdog.pid"
fi
# 兜底：杀掉所有匹配的守护 shell
for p in $(ps -A 2>/dev/null | grep -F 'ota_block/service.sh' | awk '{print $2}'); do
    [ "$p" = "$$" ] && continue
    kill -9 "$p" 2>/dev/null
done

[ -f "$CONF" ] || exit 0

# ---- 2/3. 恢复 ----
while IFS= read -r line; do
    PKG=$(echo "$line" | sed 's/#.*//' | tr -d ' \t\r')
    [ -z "$PKG" ] && continue

    # 恢复启用
    for USER_ID in 0 999; do
        pm enable --user "$USER_ID" "$PKG" >/dev/null 2>&1 </dev/null
    done
    pm enable "$PKG" >/dev/null 2>&1 </dev/null

    # 删 iptables 规则
    ULN=$(pm list packages -U 2>/dev/null </dev/null | grep -F "package:${PKG} " | head -1)
    if [ -n "$ULN" ]; then
        UID_N=$(echo "$ULN" | sed 's/.*uid://' | tr -d ' \r')
        OLDIFS=$IFS; IFS=','
        for U in $UID_N; do
            [ -z "$U" ] && continue
            while iptables  -D OUTPUT -m owner --uid-owner "$U" -j REJECT >/dev/null 2>&1 </dev/null; do :; done
            while ip6tables -D OUTPUT -m owner --uid-owner "$U" -j REJECT >/dev/null 2>&1 </dev/null; do :; done
        done
        IFS=$OLDIFS
    fi

    echo "[恢复] $PKG 已启用，网络规则已清" >> "$ULOG"
done < "$CONF"

rm -f "$MODDIR/run.log"
exit 0