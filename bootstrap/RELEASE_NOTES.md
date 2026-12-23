<!-- 发版前更新本文件：写清本版改了什么，workflow 发布时自动用作 Release 正文。 -->
## NekoPro v1.1.0.11 更新说明

- VPN 设置里的「TUN 实现」可以调节了：以前是灰的、写死 Sing-Tun。这一版点开可选 Sing-Tun（官方最新原生协议栈，默认，和以前一样）或 System（系统协议栈）。切换后重启 VPN 生效；不改的话行为和上一版完全一致。
- 说明：gVisor / Mixed 两种协议栈当前内核没有编入（选了也会被内核退回 Sing-Tun），所以没有放进选项，避免选了没效果。
- 其余功能不变，旧节点数据兼容不用重导。

内核：sing-box-lx v1.15.0-lx.1-rc.9（XHTTP 已启用）。包名 com.nekomax.app，可覆盖升级。
