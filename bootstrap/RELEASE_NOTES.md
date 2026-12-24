<!-- 发版前更新本文件：写清本版改了什么，workflow 发布时自动用作 Release 正文。 -->
## NekoPro v1.1.0.24 更新说明

- 各 TLS 协议编辑页新增「禁用 SNI」开关（在 SNI 输入框下面）：VLESS、VMess、Trojan、HTTP、Hysteria/Hysteria2、AnyTLS、ShadowTLS、Juicity、TrustTunnel、MASQUE。之前只有 TUIC 有这个开关，TUIC 保持不变。
- 开启后握手不发送 SNI，但证书仍按 SNI 域名验证，不用开「允许不安全的连接」；靠 SNI 分流的服务器开启后可能连不上，默认关闭。
- Reality 不支持禁用 SNI（内核会报错），节点带 Reality 公钥时开关不生效；NaiveProxy 内核明确不支持、Trojan-Go 走外置插件核心，未加假开关。
- 订阅链接带 disable_sni=1、Clash 订阅带 disable-sni、sing-box JSON 带 tls.disable_sni 时，导入会自动打开对应节点的开关；分享链接也会带上。
- 保留 1.1.0.23 的证书指纹字段、手动获取按钮、订阅级指纹与证书指纹 Pinning 开关。

内核：sing-box-lx v1.15.0-lx.1-rc.9（XHTTP 已启用）。包名 com.nekomax.app，可覆盖升级。
