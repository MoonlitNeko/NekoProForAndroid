# NekoPro for Windows 1.0.0

NekoPro 电脑版第一版。

## 这一版有什么

- 导入订阅链接，节点列表显示名称、协议标签、服务器；标签和安卓版一致，WS 显示 VLESS、XHTTP 显示 VLESS+XHTTP
- 选中节点启动 / 停止，系统代理开关，日志窗口
- 内核 sing-box-lx v1.15.0-lx.1-rc.9，和安卓版同一个内核
- 分流规则和安卓版一致：国内域名 / IP + 腾讯系域名直连，其余走代理
- 支持 VLESS（WS / XHTTP / gRPC / Reality）、VMess、Trojan、Hysteria2、TUIC、Shadowsocks 节点

## 还没有的

- 没有 TUN 模式，只有系统代理（127.0.0.1:2080）
- 没有节点测速、订阅自动更新、开机自启

## 用法

解压 zip，`NekoPro.exe` 和 `sing-box.exe` 放在同一目录，双击运行，填订阅链接导入，选中节点启动。停止或关窗口会自动关系统代理。
