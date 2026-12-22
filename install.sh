#!/usr/bin/env bash
# ============================================================================
#  RustDesk 自建中转 - secure-tcp 加密版 一键安装脚本
#  服务端: foxhank/hbbs-secure-tcp (基于官方 rustdesk-server, AGPL-3.0)
#  适用于: 全新或已清理的 Debian 10+/Ubuntu 18.04+ x86_64 VPS (root)
#
#  用法:
#    bash install.sh                 # 安装并启动 hbbs + hbbr
#    bash install.sh --uninstall     # 完全卸载
#    bash install.sh --upgrade       # 重新下载二进制并重启
#  环境变量:
#    RUSTDESK_HOST=1.2.3.4           # 服务器公网 IP/域名(默认自动探测)
#    MIRROR=https://ghproxy.net/     # GitHub 下载加速前缀(国内 VPS 建议)
# ============================================================================
set -euo pipefail

REPO="foxhank/hbbs-secure-tcp"
TAG="${RUSTDESK_TAG:-build-3}"
INSTALL_DIR="/opt/rustdesk-secure"
SERVICE_USER="rustdesk"
MIRROR="${MIRROR:-}"
BASE_URL="${MIRROR}https://github.com/${REPO}/releases/download/${TAG}"

log()  { printf '\033[32m[✓]\033[0m %s\n' "$*"; }
warn() { printf '\033[33m[!]\033[0m %s\n' "$*"; }
die()  { printf '\033[31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "请用 root 运行"
[ "$(uname -m)" = "x86_64" ] || die "本包二进制为 x86_64 构建；arm 机器请自行到 ${REPO} 编译"

# ---- 卸载 ----
if [ "${1:-}" = "--uninstall" ]; then
  systemctl disable --now hbbs.service hbbr.service 2>/dev/null || true
  rm -f /etc/systemd/system/hbbs.service /etc/systemd/system/hbbr.service
  userdel "$SERVICE_USER" 2>/dev/null || true
  rm -rf "$INSTALL_DIR"
  systemctl daemon-reload
  log "已完全卸载（防火墙端口需手动关闭）"
  exit 0
fi

# ---- 基本环境 ----
command -v systemctl >/dev/null || die "仅支持 systemd 系统"
command -v curl >/dev/null || command -v wget >/dev/null || die "需要 curl 或 wget"
free -m | awk 'NR==2{exit ($2<400)?1:0}' || die "内存不足 400MB"
df -m / | awk 'NR==2{exit ($4<300)?1:0}' || die "根分区可用空间不足 300MB"

HOST="${RUSTDESK_HOST:-}"
if [ -z "$HOST" ]; then
  HOST=$(curl -4 -s --max-time 8 https://api.ipify.org || wget -4 -qO- --timeout=8 https://api.ipify.org) \
    || die "无法探测公网 IP，请用 RUSTDESK_HOST=你的IP 手动指定"
fi
log "服务器地址: $HOST"

# ---- 下载 ----
fetch() { # $1=文件名
  local dest="$1" url="$BASE_URL/$1" i
  mkdir -p "$INSTALL_DIR/bin"
  for i in 1 2 3; do
    if command -v curl >/dev/null; then
      curl -fL --connect-timeout 15 --max-time 180 -o "$INSTALL_DIR/bin/$dest" "$url" && return 0
    else
      wget -qO "$INSTALL_DIR/bin/$dest" --timeout=180 "$url" && return 0
    fi
    # 失败则自动尝试加速前缀
    [ -z "$MIRROR" ] && MIRROR="https://ghproxy.net/" && BASE_URL="${MIRROR}https://github.com/${REPO}/releases/download/${TAG}" && url="$BASE_URL/$dest" \
      && warn "直连失败，改用加速: $MIRROR"
    sleep 2
  done
  die "下载 $dest 失败"
}
[ "${1:-}" = "--upgrade" ] && log "升级模式: 重新下载二进制"
fetch hbbs; fetch hbbr
chmod +x "$INSTALL_DIR/bin/hbbs" "$INSTALL_DIR/bin/hbbr"

# ---- 运行用户 ----
id "$SERVICE_USER" &>/dev/null || useradd --system --no-create-home --shell /usr/sbin/nologin "$SERVICE_USER"
chown -R "$SERVICE_USER:$SERVICE_USER" "$INSTALL_DIR"

# ---- 首次生成密钥 ----
if [ ! -f "$INSTALL_DIR/id_ed25519.pub" ]; then
  log "生成服务器密钥对..."
  ( cd "$INSTALL_DIR" && timeout 5 ./bin/hbbs >/dev/null 2>&1 || true )
  [ -f "$INSTALL_DIR/id_ed25519.pub" ] || die "密钥生成失败"
fi
PUBKEY=$(cat "$INSTALL_DIR/id_ed25519.pub")
chown "$SERVICE_USER:$SERVICE_USER" "$INSTALL_DIR"/id_ed25519*

# ---- systemd 服务 ----
unit() { # $1=名称 $2=端口说明
  cat > "/etc/systemd/system/$1.service" <<EOF
[Unit]
Description=RustDesk Server ($1, secure-tcp)
After=network-online.target
Wants=network-online.target

[Service]
User=$SERVICE_USER
Group=$SERVICE_USER
WorkingDirectory=$INSTALL_DIR
ExecStart=$INSTALL_DIR/bin/${1%.service}
Restart=always
RestartSec=5

# 加固
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
ReadWritePaths=$INSTALL_DIR

[Install]
WantedBy=multi-user.target
EOF
}
unit hbbs "ID/信令服务器  21115,21116/tcp 21116/udp 21118/tcp"
unit hbbr "中继服务器    21117/tcp 21119/tcp"
systemctl daemon-reload
systemctl enable --now hbbs.service hbbr.service
sleep 2
systemctl is-active --quiet hbbs && log "hbbs 运行中" || die "hbbs 启动失败: journalctl -u hbbs -n 20"
systemctl is-active --quiet hbbr && log "hbbr 运行中" || die "hbbr 启动失败: journalctl -u hbbr -n 20"

# ---- 防火墙 ----
if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
  for p in 21115/tcp 21116/tcp 21116/udp 21117/tcp 21118/tcp 21119/tcp; do ufw allow "$p" >/dev/null; done
  log "ufw 已放行端口"
elif command -v firewall-cmd >/dev/null && firewall-cmd --state >/dev/null 2>&1; then
  for p in 21115 21116 21117 21118 21119; do firewall-cmd --permanent --add-port="${p}/tcp" >/dev/null; done
  firewall-cmd --permanent --add-port=21116/udp >/dev/null
  firewall-cmd --reload >/dev/null
  log "firewalld 已放行端口"
else
  warn "未检测到启用中的防火墙；若云厂商有安全组，请手动放行:"
  warn "  TCP: 21115-21119   UDP: 21116"
fi

# ---- 输出客户端配置 ----
cat <<EOF

============================================================
  安装完成！在每台设备的 RustDesk 客户端 → 设置 → 网络 →
  ID/中继服务器 中填入：
------------------------------------------------------------
  ID 服务器:   $HOST
  中继服务器:  $HOST
  API 服务器:  (留空)
  Key:         $PUBKEY
============================================================
  说明: 使用 1.4.x+ 客户端并登录本服务器后，信令 TCP 将走
  secure-tcp 加密通道(本补丁特性)。UDP 21116 需放行以支持打洞。
============================================================
EOF
