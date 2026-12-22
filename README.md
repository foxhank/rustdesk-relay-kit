# RustDesk 自建中转 · secure-tcp 加密版部署包

一键脚本 + 完整教程，30 分钟在你的 VPS 上跑起一套**带 secure-tcp 加密信令**的 RustDesk 自建服务器。

## 这是什么

[RustDesk](https://rustdesk.com) 是开源远程桌面。自建服务器后：不再依赖公共中转，速度可控、隐私可控。但官方开源版服务端有一个短板——**信令 TCP 是明文协议**，在部分网络环境（尤其是国内家宽/跨境链路）容易被干扰或重置，表现为客户端频繁"连接失败/掉线"。

[RustDesk Pro](https://rustdesk.com/pricing.html) 用 `secure-tcp`（KeyExchange 握手 + 加密 TCP 帧）解决了这个问题，但 Pro 要按月付费。

本包的服务端来自 **[foxhank/hbbs-secure-tcp](https://github.com/foxhank/hbbs-secure-tcp)**——把 Pro 版的 secure-tcp 服务端逻辑移植到了开源版 rustdesk-server 上（保留 UDP 打洞信令），配合本包脚本即可白嫖该特性：

| | 官方开源版 | RustDesk Pro | **本部署包** |
|---|---|---|---|
| 信令 TCP 加密 | ✗ | ✓ | ✓ |
| UDP 打洞 | ✓ | ✓ | ✓ |
| 费用 | 免费 | $9.9+/月 | 一次性 ¥9.9（脚本+教程） |

> 本仓库的脚本与文档为原创内容；服务端程序基于 AGPL-3.0 开源项目 rustdesk-server 的修改版，同样以 AGPL-3.0 提供。

## 快速开始

准备：一台 **x86_64** VPS（Debian 10+/Ubuntu 18.04+，512MB 内存即可），root 权限。

```bash
# 国内 VPS 建议带加速前缀
MIRROR=https://ghproxy.net/ bash install.sh
```

脚本自动完成：环境检查 → 下载服务端 → 创建低权限用户 → 生成密钥 → systemd 服务(含沙箱加固) → 防火墙放行 → 打印客户端配置。

装完后把脚本输出的 `ID 服务器 / 中继服务器 / Key` 填进每台设备的 RustDesk 客户端（设置→网络→ID/中继服务器）即可。

详细步骤、排错、端口清单见 **[docs/tutorial.md](docs/tutorial.md)**。

## 客户端要求

- RustDesk 客户端 ≥ 1.4.x；登录自建服务器账号后，信令走 secure-tcp 加密通道
- 未登录时退化为普通明文信令，功能不受影响

## 常见问题

**Q: 和 docker 方式比有什么区别？** 原生 systemd 部署，无 docker 依赖，内存占用更低（合计 < 30MB），带 systemd 沙箱加固。

**Q: 想换机器/重装？** `install.sh --uninstall` 干净卸载；新机器重跑脚本即可，客户端配置不变（Key 不变前提是迁移 `id_ed25519*` 两个文件）。

**Q: 端口?** TCP 21115-21119 + UDP 21116。云厂商安全组也要放行。

## 售后与支持

- 脚本问题请提 [issue](https://github.com/foxhank/rustdesk-relay-kit/issues)
- 需要代搭建/迁移服务：见页面底部联系方式
