![Voice Bridge](assets/header.png)

# Voice Bridge

[Türkçe](../README.md) · [English](EN.md) · [Русский](RU.md) · **简体中文**

Voice Bridge 让搭载 Apple 芯片的 Mac 为 PS5 处理 DNS 查询，并转发部分 Discord TCP 连接。路由器仍是默认网关，游戏流量和语音 UDP 数据直接通过路由器传输。

> [!TIP]
> **Mac 关机后，PS5 仍有可能正常上网。** 路由器仍是默认网关。当 Mac 无响应时，PS5 可能会自动使用备用 DNS，继续访问在线游戏、PlayStation Store 和 YouTube。**要通过 Voice Bridge 连接 Discord，Mac 必须保持开机，且转发服务必须正在运行。**
>
> 在一个家庭网络中，使用 Google DNS（`8.8.8.8`）一周期间观察到了自动切换。不同网络的表现可能有所不同。如遇连接问题，请在 PS5 上将 DNS 设为“自动”或恢复原来的设置。

**[下载测试版 · macOS ARM64](https://github.com/EkinIs/voice-bridge/releases/tag/v0.8.0-beta.1)**

> **0.8.0-beta.1 测试版，适用于 macOS 13 及以上版本。** 0.7.3 版曾在土耳其的一个家庭网络中成功发现 PS5 并连接 Discord。其他地区及网络环境的可用性尚未验证。本项目独立开发，与索尼及 Discord 无隶属关系。

![使用示例数据的 10 秒安装演示](assets/preview.gif)

| 选择主机 | PS5 流量 |
| --- | --- |
| ![局域网设备](assets/zh-Hans-setup.png) | ![流量示例](assets/zh-Hans-active.png) |

首次启动时，应用会根据 macOS 的语言偏好选择界面语言。可在设置向导的第一步或**连接详情 → 语言**中切换土耳其语、英语、俄语和简体中文。截图中的地址仅供演示。

## 安装准备

- 请通过 Wi-Fi 或以太网将 Mac 与 PS5 连接到同一可信的私有 IPv4 子网。访客网络、客户端隔离或更改默认路由的 VPN 可能影响连接。
- 0.5 版使用相同的端口。启动新版之前，请先停止旧版转发服务。
- 首次安装时，打开可信来源的 Voice-Bridge-0.8.0-beta.1-arm64.pkg 并查看安装说明。安装包不会覆盖已有版本。此测试版未经 Developer ID 签名或 Apple 公证。如遇 macOS 拦截，请保留系统安全防护。

## 从源代码构建

需要 Xcode Command Line Tools、Go 1.26.3 和 Python 3。Go 可能会下载工具链。在项目根目录中以普通用户身份运行以下命令。

```sh
bash scripts/test.sh
bash scripts/build.sh
bash scripts/install.sh --plan
```

如需生成安装包，请运行 `bash scripts/package.sh`。如需从源代码安装，请先检查脚本和安装计划。下列命令会请求管理员授权，安装应用、两个可执行文件和一项系统服务。服务不会自动启动，路由器及 Mac 的 DNS 设置保持不变。

```sh
sudo bash scripts/install.sh
open "/Applications/Voice Bridge.app"
```

## 连接 PS5

1. 在 PS5 上打开**设定 → 网络 → 连接状态 → 查看连接状态**。核对 IPv4 地址后，在应用中选择对应设备或手动输入地址。Mac 的 ARP 缓存中可能有过期的索尼设备记录。如果找不到候选设备，应用会在支持的私有网络中通过 UDP 9302 端口发送一次 PlayStation 发现请求。macOS 可能会提示允许访问局域网。
2. 选择**继续 → 启动**，通过管理员授权保存地址，等待转发服务启动。[确认连接设置](assets/zh-Hans-review.png)
3. 在 PS5 上打开**设定 → 网络 → 设定 → 设定互联网连接**，选中当前网络，按选项键并打开高级设定。记下原来的 DNS 设置。将 DNS 设为手动，把应用显示的 Mac 局域网地址填入首选 DNS，再把所选的 Google 或 Cloudflare 地址填入备用 DNS。保留其他设置。[查看 DNS 设置](assets/zh-Hans-dns.png)
4. 测试互联网连接，打开商店，然后使用已关联的 Discord 账户加入语音频道，确认双方都能听到声音。流量指示器只显示过去 30 秒内是否收到来自所设 PS5 地址的流量，无法确认通话状态。
5. 如需免密启停，可在最后一步或[连接详情](assets/zh-Hans-details.png)中选择**快速控制 → 允许**。管理员授权后会安装常驻辅助程序，仅适用于当前用户和应用版本。更改 IP 地址或更新应用后可能需要重新授权。

## 常见问题

检查 Mac 和 PS5 的 IP 地址是否已更改。PS5 切换到备用 DNS 后，可能仍能上网，但无法通过 Mac 连接 Discord。如无法上网，请将 PS5 的 DNS 改回自动或恢复原来的设置。关闭窗口后，应用仍在菜单栏中运行。退出应用后，转发服务仍会运行。

## 卸载

先恢复 PS5 的 DNS 设置，点按**停止**并退出应用。查看卸载计划后再执行卸载命令。

```sh
bash scripts/uninstall.sh --plan
sudo bash scripts/uninstall.sh
```

如只需移除快速控制，请改用 `sudo bash scripts/uninstall.sh --control-only`。

[安全说明](../SECURITY.md) · [GPL-3.0 许可证](../LICENSE) · [第三方组件](NOTICES.md)
