<!-- 发版前更新本文件：写清本版改了什么，workflow 发布时自动用作 Release 正文。 -->
## NekoPro v1.1.0.25 更新说明

- 修复 TUIC「禁用 SNI」和证书指纹同时开连不上（TLS 证书校验失败 / no IP SANs）：禁用 SNI 时内核会拿 IP 验证书、指纹校验没接管。现生成 insecure+pinning，指纹校验仍生效，只跳过域名/CA 校验。VLESS/VMess/Trojan/AnyTLS/TrustTunnel/MASQUE 同样处理。
- 保留 1.1.0.24 的各协议禁用 SNI 开关与 1.1.0.23 的证书指纹字段、手动获取按钮、订阅级指纹。

内核：sing-box-lx v1.15.0-lx.1-rc.9（XHTTP 已启用）。包名 com.nekomax.app，可覆盖升级。
