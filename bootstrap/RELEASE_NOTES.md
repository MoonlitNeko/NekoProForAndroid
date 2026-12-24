<!-- 发版前更新本文件：写清本版改了什么，workflow 发布时自动用作 Release 正文。 -->
## NekoPro v1.1.0.20-preview.43 预览版说明

- 同步 OwnBox beta1-1.15 预览分支 v26.12.12.43-preview 的新功能与修复（自定义远程规则集、订阅静默自动更新、关于页更新检查等预览特性），正式版基线不动。
- 预览包名 com.nekomax.app.preview、应用名 NekoPro Preview，与正式版共存安装，数据互不影响；固定签名，后续预览版可覆盖升级。
- 保留 sing-box-lx rc.9 内核与 1.1.0.19 的分流修复（腾讯直连、resolve、阻断应用自带 DoH/DoT）。
- 更新检查指向 NekoPro 自己的 Release：预览版查 Pre-release，正式版查正式版，版本号按 1.1.0.x 比较。
- 预览版可能有 bug，遇到问题请发截图或日志；重要使用请继续用正式版。

内核：sing-box-lx v1.15.0-lx.1-rc.9（XHTTP 已启用）。包名 com.nekomax.app.preview，与正式版共存。
