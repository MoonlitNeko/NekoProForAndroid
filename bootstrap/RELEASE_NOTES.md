<!-- 发版前更新本文件：写清本版改了什么，workflow 发布时自动用作 Release 正文。 -->
## NekoPro v1.1.0.2 更新说明

- 删除「排序与外观」里的「调整节点顺序」入口，只保留长按节点拖动排序
- 节点卡片右侧新增编辑、分享、删除三个图标
- 长按拖动松手自动保存，取消右上角 ✓ 和「保存顺序」确认按钮
- 新增默认规则：屏蔽 UDP 3478 端口（STUN），防止 WebRTC 泄露真实 IP
- 新增默认跟踪器/广告屏蔽规则（appcenter.ms、firebase.io、crashlytics.com 等，可在路由设置里关闭）
- OwnBox 上游已是最新版（26.12.12），本版无上游同步更新

内核：sing-box-lx v1.15.0-lx.1-rc.8（XHTTP 已启用）。包名 com.nekomax.app，可覆盖升级。
