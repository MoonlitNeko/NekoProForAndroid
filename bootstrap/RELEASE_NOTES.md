<!-- 发版前更新本文件：写清本版改了什么，workflow 发布时自动用作 Release 正文。 -->
## NekoPro v1.1.0.19 更新说明

- 继续修腾讯分流显示新加坡：.18 实测腾讯显示 43.152.128.150，明明在腾讯整段内。查日志确认根因不在地址段：Chrome 用自带 DoH（dns.google）解析，入站目标是真实 IP 而非 FakeIP，resolve 动作对 IP 目标不起作用，国内 DNS 调度永远用不上；腾讯探针域名被 Google 调度到新加坡 EdgeOne 边缘，直连拨到新加坡边缘、回显的是边缘 IP，所以既不是直连出口、也不是代理出口，段内仍显示新加坡。
- 这一版在顶层规则嗅探之后阻断已知 DoH 域名（dns.google、cloudflare-dns.com、dns.alidns.com、doh.pub 等）与 853 DoT，迫使浏览器回落系统 DNS，经内置 DNS 规则走国内调度，腾讯/国内判定才真正生效。内核自身的远程/直连 DNS 不受影响。
- 副作用：应用自带 DoH/DoT 会被拒绝并回落系统 DNS；个别强制 DoH 且不回落的应用可能解析失败。其余功能不变，可覆盖升级。

内核：sing-box-lx v1.15.0-lx.1-rc.9（XHTTP 已启用）。包名 com.nekomax.app，可覆盖升级。
