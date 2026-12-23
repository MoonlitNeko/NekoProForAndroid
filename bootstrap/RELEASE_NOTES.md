<!-- 发版前更新本文件：写清本版改了什么，workflow 发布时自动用作 Release 正文。 -->
## NekoPro v1.1.0.7 更新说明

- 内核升级 sing-box-lx rc.8 → **rc.9**：修复 WARP 的 WireGuard 节点在切换网络（Wi-Fi 和流量互切）后卡死、连停止内核都挂住的问题，切网后能自己恢复。
- MASQUE 改新写法：rc.9 删掉了旧的 masque 出站，只认 masque-client endpoint，客户端生成配置已同步改成新写法（profile / private_key / public_key / address），旧的 masque:// 链接和已保存的 MASQUE 节点不用重导。手头没有现成 MASQUE 节点，这一版 MASQUE 本地未实测，有节点的话帮忙测一下通不通。
- 其余功能不变，旧节点数据兼容不用重导。

内核：sing-box-lx v1.15.0-lx.1-rc.9（XHTTP 已启用）。包名 com.nekomax.app，可覆盖升级。
