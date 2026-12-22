# RustDesk 自建中转完整教程（secure-tcp 加密版）

> 预计耗时 20–30 分钟。需要的只是一台 VPS 和 SSH 客户端。

## 0. 你将得到什么

| 组件 | 作用 | 端口 |
|---|---|---|
| hbbs | ID/信令服务器（ rendezvous + 打洞信令，secure-tcp 加密） | TCP 21115, 21116, 21118；UDP 21116 |
| hbbr | 中继服务器（打洞失败时的流量转发） | TCP 21117, 21119 |

- 21118/21119 是 WebSocket 端口（网页客户端用，可不放行）
- 中继会产生流量：VPS 流量请按自己套餐评估（远程办公场景一般每月几 GB～几十 GB）

## 1. 准备 VPS

任意 x86_64 的 Debian/Ubuntu VPS 即可（阿里云/腾讯云/搬瓦工/DMIT 等均可）。最低配置：

- 1 核 / 512MB 内存 / 5GB 磁盘
- **安全组/防火墙放行**：TCP `21115-21119`、UDP `21116`（云厂商控制台里操作，这步最容易被漏掉）

SSH 登录后确认系统：

```bash
uname -m        # 应输出 x86_64
free -m         # 内存 ≥ 400MB
```

## 2. 一键安装

```bash
# 下载脚本后运行（国内 VPS 加 MIRROR 前缀，海外直连可去掉）
MIRROR=https://ghproxy.net/ bash install.sh
```

脚本会自动：下载 `hbbs`/`hbbr`（来自 [foxhank/hbbs-secure-tcp](https://github.com/foxhank/hbbs-secure-tcp) 的 build-3 构建）→ 创建低权限系统用户 → 生成密钥对 → 写入 systemd 服务（带 `ProtectSystem=strict` 等沙箱加固）→ 放行防火墙 → 打印客户端配置。

成功的标志是最后输出一个方框，包含：

```
ID 服务器:   你的IP
中继服务器:  你的IP
Key:         一串Base64
```

**把这三行截图保存**，后面每台客户端都要用。

## 3. 配置客户端（每台设备）

RustDesk 客户端 → 设置 → 网络 → ID/中继服务器 → 解锁网络设置：

| 字段 | 填写 |
|---|---|
| ID 服务器 | `你的IP`（端口默认 21116，不用填） |
| 中继服务器 | `你的IP`（端口默认 21117） |
| API 服务器 | 留空 |
| Key | 安装完成时输出的那串 Base64 |

保存后重启 RustDesk，主界面左下角应显示 **"就绪"**（绿色），并且 ID 旁有一个对勾表示 Key 验证通过。

要启用 secure-tcp 加密信令：客户端 ≥ 1.4.x 并注册/登录本服务器的账号（自建账号在客户端"ID 服务器"上方入口注册）。

## 4. 验证

```bash
# 服务器上：看两个服务状态
systemctl status hbbs hbbr

# 看实时日志（客户端连接时会有输出）
journalctl -u hbbs -f

# 本机连通性自检
ss -tlnp | grep -E '2111[5-9]'
```

两台设备互连测试：A 控制 B。首次会请求对方确认；底部状态栏若显示"中继连接"说明走了 hbbr（打洞失败），显示直连/P2P 则更快。**同一局域网内不会经过服务器**，属正常。

## 5. 排错速查

| 症状 | 原因与处理 |
|---|---|
| 客户端一直"未就绪" | 安全组没放行 21116/tcp+udp；`curl 你的IP:21115` 不通即此问题 |
| Key 填了但客户端显示红色叉 | Key 复制不完整（末尾常有 `=`）；或换机器后 Key 变了 |
| 能连但频繁掉线 | 运营商对 UDP 干扰 → 正常会回退中继；若仍不稳，检查 VPS 是否被限速 |
| `journalctl -u hbbs` 显示 bind 失败 | 21115/21116 被占用：`ss -tlnp | grep 2111`，停掉冲突进程 |
| 想换端口 | 编辑 `/etc/systemd/system/hbbs.service` 加 `-p 端口`，客户端同步修改 |

## 6. 迁移 / 升级 / 卸载

```bash
bash install.sh --upgrade      # 升级二进制，密钥不变
bash install.sh --uninstall    # 完全卸载
# 迁移到新机器：拷贝 /opt/rustdesk-secure/ 下的 id_ed25519 和 id_ed25519.pub
```

## 7. 安全建议

- 脚本已把服务跑在无登录权限的独立用户下 + systemd 沙箱内，最小化风险
- 建议在 RustDesk 客户端设置**永久密码**（弱密码 = 别人能看你的屏幕）
- 不需要网页客户端时，安全组可不放行 21118/21119
