<div align="center">
  <img src="docs/logo.png" alt="NekoPro logo" width="120" />
  <h1>适用于安卓系统的 NekoPro</h1>
  <p><strong>把连接、路由与诊断，收进一个简洁的 Android 客户端。</strong></p>
  <p>基于 OwnBox，换装 sing-box-lx 内核；管理节点与订阅，按应用和规则分流，测试直连与代理网络。</p>
  <p>
    <a href="https://github.com/MoonlitNeko/NekoProForAndroid/releases"><img src="https://img.shields.io/github/v/release/MoonlitNeko/NekoProForAndroid?display_name=tag&style=flat-square&color=20BFD0" alt="GitHub Release" /></a>
    <a href="https://github.com/MoonlitNeko/NekoProForAndroid/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-64748B?style=flat-square" alt="GPL-3.0 License" /></a>
    <a href="https://github.com/MoonlitNeko/NekoProForAndroid/stargazers"><img src="https://img.shields.io/github/stars/MoonlitNeko/NekoProForAndroid?style=flat-square&color=526D9A" alt="GitHub Stars" /></a>
    <a href="https://github.com/MoonlitNeko/NekoProForAndroid/releases"><img src="https://img.shields.io/github/downloads/MoonlitNeko/NekoProForAndroid/total?style=flat-square" alt="GitHub Downloads" /></a>
  </p>
  <p>
    <a href="https://github.com/MoonlitNeko/NekoProForAndroid">GitHub 仓库</a> ·
    <a href="https://t.me/Nekoboxmax">Telegram 频道</a> ·
    <a href="https://github.com/MoonlitNeko/NekoProForAndroid/releases/latest">下载正式版</a>
  </p>
</div>

---

## 项目简介

**NekoPro for Android** 是一款面向 Android 的网络工具客户端，在 [OwnBox](https://github.com/Own716/OwnBoxForAndroid) 的基础上打造，并将内核替换为 [sing-box-lx](https://github.com/Leadaxe/sing-box-lx)（在官方 sing-box 之上扩展 XHTTP、AmneziaWG 3.x、MASQUE 等能力）。

围绕代理配置、连接管理、流量路由和网络诊断提供图形化界面，帮助用户管理自己的节点与订阅、调整分流策略，并检查常见网络服务的连通状态。

NekoPro 是客户端软件，**不内置或销售第三方代理订阅，也不提供代理节点**。用户需要自行准备合法、可信的服务配置。

| 项目 | 说明 |
|:--|:--|
| 上游基线 | OwnBox 26.12.12（`1afa21c`） |
| 内核 | sing-box-lx `v1.15.0-lx.1-rc.9`（sing-box 1.15 基线，已启用 XHTTP） |
| 额外协议 | TrustTunnel、MASQUE（WARP）、OpenVPN、OpenConnect、IKEv2 等（在 OwnBox 能力之上扩展） |
| 包名 | `com.nekomax.app`（与 OwnBox 的 `com.ownbox.app` 独立，可并存安装） |
| 版本号 | 自有 **V1.x** 体系（V1.0、V1.1.0.1、V1.1.0.2…），`versionCode` 自 640 起递增，与 OwnBox 版本号无关 |
| 许可 | GPL-3.0，与 OwnBox 相同；保留上游版权声明 |

### [v1.1.0.2 正式版](https://github.com/MoonlitNeko/NekoProForAndroid/releases/tag/v1.1.0.2)

首个正式发布：OwnBox 基线 + sing-box-lx 内核（含 XHTTP）。请从 Releases 下载与设备架构匹配的安装包。

[下载最新正式版](https://github.com/MoonlitNeko/NekoProForAndroid/releases/latest) · [查看全部版本](https://github.com/MoonlitNeko/NekoProForAndroid/releases)

### 项目入口

| 资源 | 地址 |
|:--|:--|
| GitHub 仓库 | [MoonlitNeko/NekoProForAndroid](https://github.com/MoonlitNeko/NekoProForAndroid) |
| Releases 下载 | [GitHub Releases](https://github.com/MoonlitNeko/NekoProForAndroid/releases) |
| Telegram 频道 | [@Nekoboxmax](https://t.me/Nekoboxmax) |
| 问题反馈 | [GitHub Issues](https://github.com/MoonlitNeko/NekoProForAndroid/issues) |
| 上游 OwnBox | [Own716/OwnBoxForAndroid](https://github.com/Own716/OwnBoxForAndroid) |
| 内核 sing-box-lx | [Leadaxe/sing-box-lx](https://github.com/Leadaxe/sing-box-lx) |

## 核心功能展示

<table>
  <tr>
    <td width="50%" valign="top">
      <strong>连接与速度测试</strong><br />
      <sub>支持 URL 测试、TCP Ping、网速测试等。可查看延迟、抖动及历史结果，便于筛选可用节点。</sub>
    </td>
    <td width="50%" valign="top">
      <strong>网络诊断中心</strong><br />
      <sub>检查常用服务连通性，查询节点入口与落地 IP，使用 DNS、路由追踪等手段定位问题。</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <strong>智能分流与路由</strong><br />
      <sub>支持应用、域名与 IP 维度的分流配置，提供规则编辑、规则集与分应用代理入口。</sub>
    </td>
    <td width="50%" valign="top">
      <strong>配置备份与恢复</strong><br />
      <sub>支持配置导入导出及 WebDAV 等备份能力，便于迁移与保存配置。</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <strong>策略组与连接管理</strong><br />
      <sub>支持自动选择、故障转移和手动锁定，可查看代理链路与策略组实时状态。</sub>
    </td>
    <td width="50%" valign="top">
      <strong>内核与协议扩展</strong><br />
      <sub>sing-box-lx + XHTTP；并扩展 TrustTunnel、MASQUE、OpenVPN、OpenConnect、IKEv2 等入口。</sub>
    </td>
  </tr>
</table>

## 下载与安装

请优先通过 **[GitHub Releases 官方发布页](https://github.com/MoonlitNeko/NekoProForAndroid/releases/latest)** 下载。发布页会列出当前版本说明、安装包和可用的校验信息。

当前正式 Release 通常提供以下架构的安装包（以发布页实际附件为准）：

| 架构 | 适用设备 | 建议 |
|:--|:--|:--|
| `arm64-v8a` | 大多数现代 Android 手机和平板 | 一般手机优先选择 |
| `armeabi-v7a` | 部分较旧的 32 位 ARM 设备 | 确认设备 ABI 后选择 |
| `x86_64` / `x86` | 模拟器或 x86 设备 | 按模拟器架构选择 |

### 安装步骤

1. 打开 [Releases 最新发布页](https://github.com/MoonlitNeko/NekoProForAndroid/releases/latest)。
2. 阅读当前版本说明，下载与设备 CPU 架构匹配的 APK。
3. 按 Android 系统提示完成安装；如系统要求，允许当前安装来源安装应用。
4. 首次启动并导入自己的节点或订阅配置。建立 VPN 连接时，按系统弹窗授予 VPN 连接权限。
5. 如遇到连接问题，先运行节点测试或网络诊断，再按下方说明提交反馈。

> 从旧版本升级前，建议先备份配置。请核对发布页提供的校验信息后再安装。

## 使用与问题反馈

### 提交问题前建议准备

如遇到可复现的异常或功能问题，请通过 [GitHub Issues](https://github.com/MoonlitNeko/NekoProForAndroid/issues) 提交。建议尽量附上以下信息，便于定位问题：

- NekoPro 版本号，以及安装包来源（正式版 / 预览版）。
- Android 版本、设备型号与 CPU 架构。
- 当前网络类型（Wi-Fi / 移动网络）、代理模式和相关路由设置。
- 具体复现步骤、预期结果、实际结果及必要的脱敏日志。

**请勿在公开 Issue 或群聊中粘贴完整订阅链接、节点密码、UUID、访问令牌、私钥、账号密码、WebDAV 凭据或其他敏感信息。**

问题反馈：[GitHub Issues](https://github.com/MoonlitNeko/NekoProForAndroid/issues) · 频道交流：[Telegram @Nekoboxmax](https://t.me/Nekoboxmax)

## 安全与免责声明

1. **下载来源：** 请优先从本仓库的 [GitHub Releases](https://github.com/MoonlitNeko/NekoProForAndroid/releases) 获取安装包，并核对发布页提供的校验信息。不要安装来源不明的二次打包版本。
2. **第三方服务：** NekoPro 不内置、不销售、不担保任何第三方代理订阅、节点或账号。若用户自行选用第三方服务，其真实性、质量、价格与售后均由该服务独立负责。
3. **网络与账号风险：** 代理连接、访问速度与服务可用性会受到设备、网络、服务端策略和地区规则影响。诊断结果仅供参考，不保证账号访问或内容可达。
4. **合规使用：** 用户应遵守所在地区适用法律法规、目标网站或平台服务条款及第三方服务规则，并自行承担配置与连接行为所产生的责任。
5. **开源许可与上游关系：** 本项目采用 [GNU General Public License v3.0](https://github.com/MoonlitNeko/NekoProForAndroid/blob/main/LICENSE)。NekoPro **不隶属于** OwnBox 或 sing-box-lx 原作者；使用、修改或再分发前，请阅读本许可证及上游组件的许可要求。

---

<div align="center">
  <strong>NekoPro · Connect clearly. Diagnose confidently.</strong><br />
  <sub>如果 NekoPro 对你有帮助，欢迎点亮 Star、提交反馈或加入 Telegram 频道。</sub>
</div>

<details>
  <summary><strong>English — Show the English overview</strong></summary>

  ## NekoPro for Android

  NekoPro is an Android networking utility and proxy client based on [OwnBox](https://github.com/Own716/OwnBoxForAndroid), with the core replaced by [sing-box-lx](https://github.com/Leadaxe/sing-box-lx) (XHTTP, AmneziaWG 3.x, MASQUE, and more).

  ### Highlights

  - Upstream base: OwnBox 26.12.12
  - Core: sing-box-lx `v1.15.0-lx.1-rc.9` with XHTTP enabled
  - Extra protocol entries: TrustTunnel, MASQUE (WARP), OpenVPN, OpenConnect, IKEv2
  - Package `com.nekomax.app` — installs side by side with OwnBox
  - Versioning: independent **V1.x** scheme (1.1.0.x increments) (not OwnBox numbers)

  ### Download

  Get the current official build from [GitHub Releases](https://github.com/MoonlitNeko/NekoProForAndroid/releases/latest). Choose the APK matching your device ABI.

  ### Important notes

  NekoPro is a client application. It does not bundle or sell third-party proxy subscriptions or nodes. Network performance depends on the device, network, remote server and service-side policies.

  Licensed under [GPL-3.0](https://github.com/MoonlitNeko/NekoProForAndroid/blob/main/LICENSE). Not affiliated with the OwnBox or sing-box-lx authors.

  ### Links

  - [Repository](https://github.com/MoonlitNeko/NekoProForAndroid)
  - [Releases](https://github.com/MoonlitNeko/NekoProForAndroid/releases)
  - [Telegram](https://t.me/Nekoboxmax)
  - [Issues](https://github.com/MoonlitNeko/NekoProForAndroid/issues)

</details>

## 电脑版（Windows）

NekoPro 电脑版代码在 [`windows/`](windows/) 目录，与安卓版同一个仓库维护。sing-box-lx 内核，支持订阅导入、节点列表、系统代理和国内/腾讯直连分流；第一版没有 TUN，只有系统代理。

- 下载：[Releases](https://github.com/MoonlitNeko/NekoProForAndroid/releases) 里找 `win-v*` 标签的版本
- 说明：见 [`windows/README.md`](windows/README.md)
