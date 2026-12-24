<!-- 发版前更新本文件：写清本版改了什么，workflow 发布时自动用作 Release 正文。 -->
## NekoPro v1.1.0.23 更新说明

- TUIC、AnyTLS 新增证书指纹：编辑页「证书」字段可填 SHA-256 指纹（或点「获取证书指纹」自动获取，TUIC 走 QUIC、AnyTLS 走 TCP），填了自动关掉「允许不安全的连接」，按指纹验证；填 PEM 证书仍按原方式。订阅链接带 pcs/pinSHA256 参数也会自动填入，订阅级指纹字段同样应用到 AnyTLS。
- ShadowTLS 新增「获取证书指纹」按钮（指纹 pinning 本来就支持，之前缺按钮）。
- Juicity 新增「获取证书指纹」按钮：自动获取证书链哈希填入 pinned_certchain_sha256 并关掉不安全连接。
- TrustTunnel、MASQUE 新增「证书指纹 (SHA-256)」字段和「获取证书指纹」按钮，订阅级指纹也会应用到这两个协议。
- NaiveProxy、Trojan-Go 走外置插件核心、不支持指纹 pinning，未加假字段；SSH 是主机公钥、Snell/Mieru/Shadowsocks 等非 TLS 协议不涉及证书指纹。
- 保留 1.1.0.22 的订阅级指纹字段、手动获取按钮与证书指纹 Pinning 开关。

内核：sing-box-lx v1.15.0-lx.1-rc.9（XHTTP 已启用）。包名 com.nekomax.app，可覆盖升级。
