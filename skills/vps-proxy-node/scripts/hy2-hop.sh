#!/bin/bash
# ============================================================
#  Hysteria2 端口跳跃(服务端):把一段 UDP 端口 REDIRECT 到 Hy2 实际端口
#  运营商对单个 UDP 端口做 QoS/封锁时,客户端在这段端口里随机跳,更难被掐。
#
#  用法(服务器上 root 运行):
#    HY2_PORT=8443 HOP_PORTS=20000-40000 bash hy2-hop.sh
#  装成 systemd 服务 hy2-hop.service,开机自动生效;卸载:
#    systemctl disable --now hy2-hop && rm /etc/systemd/system/hy2-hop.service
#  客户端:生成订阅时带上 HY2_HOP_PORTS=20000-40000(gen-clients.sh / sub-server.sh),
#    Clash 写 ports: 20000-40000,Surge 写 port-hopping="20000-40000"(需较新版本)。
#  面板有安全组的话,记得放行这段 UDP。
# ============================================================
set -euo pipefail
[ "$(id -u)" = "0" ] || { echo "必须 root 运行"; exit 1; }
HY2_PORT="${HY2_PORT:-8443}"
HOP_PORTS="${HOP_PORTS:-20000-40000}"
RANGE="${HOP_PORTS/-/:}"
command -v iptables >/dev/null || apt-get install -y iptables

# 重跑换端口时,先停旧服务让它的 ExecStop 删掉旧规则(RemainAfterExit 的 oneshot 不会因 --now 重跑)
systemctl stop hy2-hop 2>/dev/null || true
cat > /etc/systemd/system/hy2-hop.service <<UNIT
[Unit]
Description=Hysteria2 port hopping (UDP $HOP_PORTS -> $HY2_PORT)
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c 'iptables -t nat -C PREROUTING -p udp --dport $RANGE -j REDIRECT --to-ports $HY2_PORT 2>/dev/null || iptables -t nat -A PREROUTING -p udp --dport $RANGE -j REDIRECT --to-ports $HY2_PORT'
ExecStart=-/bin/sh -c 'ip6tables -t nat -C PREROUTING -p udp --dport $RANGE -j REDIRECT --to-ports $HY2_PORT 2>/dev/null || ip6tables -t nat -A PREROUTING -p udp --dport $RANGE -j REDIRECT --to-ports $HY2_PORT'
ExecStop=-/bin/sh -c 'iptables -t nat -D PREROUTING -p udp --dport $RANGE -j REDIRECT --to-ports $HY2_PORT; ip6tables -t nat -D PREROUTING -p udp --dport $RANGE -j REDIRECT --to-ports $HY2_PORT'

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable hy2-hop >/dev/null 2>&1
systemctl restart hy2-hop
iptables -t nat -S PREROUTING | grep -- "--to-ports $HY2_PORT" && echo "端口跳跃已生效:UDP $HOP_PORTS -> $HY2_PORT"
