#!/system/bin/sh
# ============================================================
# ota_block / service.sh
# 屏蔽系统更新 —— 三重组合，不动开机流程、不影响其他功能
#
# 层级:
#   第1层 禁用组件 : pm disable-user 让更新入口失效
#   第2层 断网     : iptables/ip6tables 按 UID REJECT
#   第3层 守护     : 后台每 60 秒复查，防止系统自恢复
#
# 设计原则:
#   - 只处理 targets.conf 里列出的包，绝不碰其他应用
#   - 失败即跳过，不阻塞开机（所有耗时操作后台化）
#   - 全程写日志，出问题可追溯
#
# 日志: <模块目录>/run.log
# 手动: su -c "sh /data/adb/modules/iqoo_ota_block/service.sh"
# ============================================================

MODDIR=${0%/*}
[ -f "$MODDIR/module.prop" ] || MODDIR=/data/adb/modules/iqoo_ota_block
CONF="$MODDIR/targets.conf"
LOG="$MODDIR/run.log"

export PATH=/system/bin:/system/xbin:/system_ext/bin:$PATH

log() { echo "[$(date '+%m-%d %H:%M:%S')] $*" >> "$LOG"; }

: > "$LOG"
log "===== ota_block 启动 ====="

if [ ! -f "$CONF" ]; then
    log "!! 缺少 targets.conf"
    exit 1
fi

# ------------------------------------------------------------
# 核心处理函数: 对单个包做「禁用 + 断网」
# ------------------------------------------------------------
block_one() {
    PKG="$1"

    # ---- 检查是否安装 ----
    ULN=$(pm list packages -U 2>/dev/null </dev/null | grep -F "package:${PKG} " | head -1)
    if [ -z "$ULN" ]; then
        log "[跳过] $PKG : 未安装"
        return 1
    fi
    UID_N=$(echo "$ULN" | sed 's/.*uid://' | tr -d ' \r')
    log "[发现] $PKG (uid=$UID_N)"

    # ---- 第1层: 禁用组件 ----
    for USER_ID in 0 999; do
        pm disable-user --user "$USER_ID" "$PKG" >/dev/null 2>&1 </dev/null
    done
    # 部分 ROM 是 disable（不带 user）
    pm disable "$PKG" >/dev/null 2>&1 </dev/null
    # 立即 disable + 也尝试 stop 掉当前进程
    am force-stop "$PKG" >/dev/null 2>&1 </dev/null
    S1="禁用=ok"

    # ---- 第2层: iptables 断网 ----
    if [ -n "$UID_N" ]; then
        IP4=1; IP6=1
        OLDIFS=$IFS; IFS=','
        for U in $UID_N; do
            [ -z "$U" ] && continue
            while iptables  -D OUTPUT -m owner --uid-owner "$U" -j REJECT >/dev/null 2>&1 </dev/null; do :; done
            while ip6tables -D OUTPUT -m owner --uid-owner "$U" -j REJECT >/dev/null 2>&1 </dev/null; do :; done
            iptables  -I OUTPUT -m owner --uid-owner "$U" -j REJECT >/dev/null 2>&1 </dev/null && IP4=0
            ip6tables -I OUTPUT -m owner --uid-owner "$U" -j REJECT >/dev/null 2>&1 </dev/null && IP6=0
        done
        IFS=$OLDIFS
        S2="ipv4=$([ $IP4 -eq 0 ] && echo ok || echo fail) ipv6=$([ $IP6 -eq 0 ] && echo ok || echo fail)"
    else
        S2="ipv4=n/a ipv6=n/a"
    fi

    log "[处理] $PKG $S1 $S2"
    return 0
}

# ------------------------------------------------------------
# 等系统就绪
# ------------------------------------------------------------
i=0
while [ $i -lt 60 ]; do
    pm list packages >/dev/null 2>&1 </dev/null && break
    sleep 2
    i=$((i+2))
done
log "系统就绪，耗时 ${i}s"

# ------------------------------------------------------------
# 第一轮执行
# ------------------------------------------------------------
while IFS= read -r line; do
    PKG=$(echo "$line" | sed 's/#.*//' | tr -d ' \t\r')
    [ -z "$PKG" ] && continue
    block_one "$PKG"
done < "$CONF"

log "===== 首轮完成，进入守护模式 ====="

# ------------------------------------------------------------
# 第3层: 守护 —— 后台每 60 秒复查，防系统自恢复
# 只检查「是否被重新启用」，被改回就再压一次
# ------------------------------------------------------------
(
    while true; do
        sleep 60
        while IFS= read -r line; do
            PKG=$(echo "$line" | sed 's/#.*//' | tr -d ' \t\r')
            [ -z "$PKG" ] && continue
            ST=$(pm list packages -e 2>/dev/null </dev/null | grep -cF "package:${PKG}")
            if [ "$ST" -gt 0 ]; then
                # 被重新启用了，再压一次
                pm disable-user --user 0 "$PKG" >/dev/null 2>&1 </dev/null
                am force-stop "$PKG" >/dev/null 2>&1 </dev/null
                log "[守护] $PKG 被自恢复，已重新禁用"
            fi
        done < "$CONF"
    done
) &
WD_PID=$!
echo "$WD_PID" > "$MODDIR/.watchdog.pid"
log "守护进程 PID=$WD_PID"

exit 0