<!-- 发版前更新本文件：写清本版改了什么，workflow 发布时自动用作 Release 正文。 -->
## NekoPro v1.1.0.22 更新说明

- 新增手动「获取证书指纹」按钮（和 v2rayNG 一样）：节点编辑页 TLS 设置里点一下，客户端直连节点服务器取证书 SHA-256 指纹自动填入，并关掉「禁用证书检查」，之后按指纹验证。VLESS/VMess/Trojan 等走 TCP TLS 获取，Hysteria2 走 QUIC 获取。获取失败会显示原因。
- 保留 1.1.0.21 的 YouTube 解析修复与证书指纹 Pinning 开关（设置 → 高级设置 → 安全，默认开）。

内核：sing-box-lx v1.15.0-lx.1-rc.9（XHTTP 已启用）。包名 com.nekomax.app，可覆盖升级。
