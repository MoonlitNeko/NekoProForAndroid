<!-- 发版前更新本文件：写清本版改了什么，workflow 发布时自动用作 Release 正文。 -->
## NekoPro v1.1.0.6 更新说明

- 修复手动添加页串协议：点 MASQUE / OpenVPN / OpenConnect / IKEv2 进去，标题都显示 TrustTunnel、保存的类型也错成 TrustTunnel。原因是新建节点时协议名没写进去、被默认值填成 trusttunnel；这版每个入口进自己的表单、标题和保存类型都对。之前用错类型存下的节点删掉重新添加。
- 其余功能不变，旧节点数据兼容不用重导。

内核：sing-box-lx v1.15.0-lx.1-rc.8（XHTTP 已启用）。包名 com.nekomax.app，可覆盖升级。
