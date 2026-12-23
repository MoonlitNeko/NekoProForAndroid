# NekoPro for Windows

NekoPro 电脑版（Windows），和安卓版 [NekoProForAndroid](https://github.com/MoonlitNeko/NekoProForAndroid) 同一个项目。内核是 [sing-box-lx](https://github.com/Leadaxe/sing-box-lx)（v1.15.0-lx.1-rc.9），界面是轻量 Python GUI。

Telegram 频道：[@Nekoboxmax](https://t.me/Nekoboxmax)

## 功能（1.0.0）

- 导入订阅链接（base64 / 明文链接列表 / sing-box JSON）
- 节点列表，协议标签和安卓版一致：WS 显示 `VLESS`，XHTTP 显示 `VLESS+XHTTP`
- 选中节点启动 / 停止
- 系统代理开关（127.0.0.1:2080，mixed 入站，HTTP + SOCKS5）
- 日志窗口
- 分流：国内域名 / IP（geosite-cn、geoip-cn）+ 腾讯系域名直连，其余走代理

支持的节点链接：VLESS（WS / XHTTP / gRPC / Reality）、VMess、Trojan、Hysteria2、TUIC、Shadowsocks。

## 还没有的

- **没有 TUN 模式**，第一版只有系统代理。不走系统代理的软件（部分游戏、命令行工具）不会被代理。
- 没有节点测速、没有订阅自动更新、没有开机自启。

## 用法

1. 下载 Release 里的 `NekoPro-1.0.0-windows-amd64.zip`，解压到任意目录（不要只把 exe 单独拿出来，`sing-box.exe` 内核要和 `NekoPro.exe` 在同一目录）。
2. 双击 `NekoPro.exe`，填订阅链接，点「导入订阅」。
3. 选中节点，点「启动」。系统代理默认开着，浏览器等走系统代理的软件直接就能用。
4. 不用了点「停止」，系统代理会自动关掉。直接关窗口也会关掉系统代理。

首次运行 Windows 可能弹 SmartScreen 提示（没有代码签名），点「更多信息 → 仍要运行」。

## 构建

GitHub Actions 在 windows runner 上自动构建：从源码编译 sing-box-lx 内核（带 xhttp 等 build tags），PyInstaller 打包 GUI，产物 zip 发到 Release。版本号见 `RELEASE_NOTES.md`，每版更新说明都写在那里。

## 许可

GPL-3.0。内核 sing-box-lx 同样是 GPL-3.0，源码见上游仓库。
