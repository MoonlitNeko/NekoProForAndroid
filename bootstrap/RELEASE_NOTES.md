<!-- 发版前更新本文件：写清本版改了什么，workflow 发布时自动用作 Release 正文。 -->
## NekoPro v1.1.0.20 更新说明

- 修复关于页检查更新指向 OwnBox 上游的问题：此前会弹出 OwnBox v26.12.12 的链接。这一版更新检查改为查 NekoPro 自己的 GitHub Release，正式版查正式版、预览版查 Pre-release，版本号按 1.1.0.x 比较；关于页的版本与源码链接也指向 NekoPro 仓库。
- 其余功能与 1.1.0.19 一致（含腾讯分流与 DoH 阻断修复），可覆盖升级。

内核：sing-box-lx v1.15.0-lx.1-rc.9（XHTTP 已启用）。包名 com.nekomax.app，可覆盖升级。
