<!-- 发版前更新本文件：写清本版改了什么，workflow 发布时自动用作 Release 正文。 -->
## NekoPro v1.1.0.21 更新说明

- 修 YouTube 等国外站打不开：上一版 resolve 无条件走国内解析（dns-direct），国外域名被国内解析器解析出污染假 IP（如 s.youtube.com 解析到 185.45.5.35）。这一版 resolve 只对国内/腾讯域名（geosite:cn、geosite:tencent 与腾讯基础设施后缀）走国内解析，国外域名不 resolve、交代理远程解析；腾讯/国内直连判定保持不变。
- 新增证书 SHA 指纹 Pinning：订阅链接里带证书 SHA 指纹（pcs / pinSHA256 等）时，导入自动填入节点并关掉「禁用证书检查」，生成配置带 tls.certificate_sha256 按指纹验证；手动把 SHA 指纹填进节点编辑页的「证书」字段也一样。开关位置：设置 → 高级设置 → 安全 →「证书 SHA 指纹 Pinning」，默认开；关掉则不生成指纹 pinning（导入不填指纹、生成不带 certificate_sha256）。
- 保留 1.1.0.20 的更新检查修复（查 NekoPro 自己的 Release）。v1.1.0.20 的 Release 包被预览版构建覆盖、不要用那一版，直接装 1.1.0.21，可覆盖升级。

内核：sing-box-lx v1.15.0-lx.1-rc.9（XHTTP 已启用）。包名 com.nekomax.app，可覆盖升级。
