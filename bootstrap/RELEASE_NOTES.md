<!-- 发版前更新本文件：写清本版改了什么，workflow 发布时自动用作 Release 正文。 -->
## NekoPro v1.1.0.12 更新说明

- VPN 设置里的「TUN 实现」选项补齐了：Sing-Tun（官方最新原生协议栈，默认，推荐）/ gVisor / System（系统协议栈）/ Mixed（混合协议栈），四个都能选。上一版只有 Sing-Tun 和 System，这一版内核带上了 gVisor 协议栈，选 gVisor 或 Mixed 是真实生效的，不是假选项。切换后重启 VPN 生效；不改的话还是 Sing-Tun，行为和以前完全一致。
- 「腾讯直连」规则扩到 94 个域名（补上 tencent-cloud.net 等 64 个，和面板对齐），老用户升级后会自动合并进已有规则，不用手动加。
- 其余功能不变，旧节点数据兼容不用重导。

内核：sing-box-lx v1.15.0-lx.1-rc.9（XHTTP 已启用）。包名 com.nekomax.app，可覆盖升级。
