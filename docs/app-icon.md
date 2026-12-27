# 应用图标

当前图标来自 HDSHA 矢量稿 `0.2.0-alpha.3`（柔和增强版）的 `HDSHA.svg`，源文件保存在
[assets/hdsha-app-icon.svg](assets/hdsha-app-icon.svg)。矢量稿是 1024 × 1024 视口：
透明圆角底板、浅蓝鲸鱼和背景圆；高明度粉蓝配色，鲸鱼渐变 `#7EC4E7 → #68AFDA`、
背景圆 `#A9D9F0 → #CDEBF9`、浅色区 `#F6FBFE`。
没有嵌入位图、文字、脚本、滤镜或外链。

应用使用如下透明 PNG（RGBA）：

| 资源 | 尺寸 | 用途 |
|---|---|---|
| `app/AppScope/resources/base/media/app_icon.png` | 432 × 432 | 桌面/应用列表图标 |
| `app/entry/src/main/resources/base/media/icon.png` | 216 × 216 | Ability 图标 |
| `app/entry/src/main/resources/base/media/startIcon.png` | 216 × 216 | 启动窗口图标 |

三个文件由上述 SVG 直接栅格化，透明背景、四角 alpha 为 0；均不包含参考原图的 AIGC
元数据。对外发布时仍需按适用平台和地区要求保留 AI 生成内容的来源说明。

真机验证：安装 `0.2.0-alpha.2` 后桌面显示新的浅蓝鲸鱼图标，标签为 `DSH`；启动窗口与
应用列表使用同一资源。`0.3.0-alpha.1` 更新为 HDSHA `0.2.0-alpha.3` 柔和增强版，
按上述 SVG 重新栅格化三个 PNG。
