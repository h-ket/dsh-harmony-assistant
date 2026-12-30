# v0.5.0-alpha.3 方案：空对话页的 DSHA-Image 太阳与鲸鱼

版本：App `0.5.0-alpha.3`（`versionCode: 5000003`），配套 gateway 保持
`0.5.0-alpha.1`（协议和代码不变）。本次只调整 App 空对话页的视觉。

## 目标与边界

把空对话页中央的蓝色方框标志和“想从哪里开始？”替换为 DSHA-Image 的太阳与鲸鱼，浅色和
深色分别使用对应的 Light / Dark 稿；图案保持透明，不添加圆角底板或额外背景，不把它
铺成整页壁纸。启动、配对页的 `BrandMark`，桌面应用图标，对话内容和输入区都不变。

## 最终设计

- 只保留空态分支（没有消息、未运行、没有实时正文或思考）里的一个 `Image`，
  移除该分支原来的 `BrandMark(56, 26)` 和引导标题；`BrandMark` 定义与其他使用位置
  继续保留。
- 插画居中、`ImageFit.Contain`，尺寸 **160 × 168vp**；使用透明 PNG，不设背景色、
  圆角底板、边框或阴影，不改变主题 `chatBg`，也不改变侧栏和输入区层级。
- 浅色用 `dsha_image_chat_light.png`、深色用 `dsha_image_chat_dark.png`，由 `dark()` 解析
  跟随系统/显式主题；不复制整页背景、不添加图块。为协调中性画布，按主题给插画加
  **0.55（深色）/ 0.82（浅色）** 不透明度，保留 DSHA-Image 原始颜色。
- 有消息、运行中或已有实时内容时仍走原列表，不显示插画；已有会话只保留原有功能和
  界面。

## 素材处理

源稿是外部 DSHA-Image 目录中的 Light `0.2.0-alpha.7`、Dark `0.3.0-alpha.5`。两份分别
删除 `<path id="tile".../>` 圆角底板，将 `viewBox` 收为 `166 132 800 840`，以 resvg
栅格化成 1280 × 1344 RGBA PNG；四角 alpha 为 0，不重新着色。仓库保存删除底板后的
SVG（`docs/assets/dsha-image-chat-{light,dark}.svg`）与运行 PNG
（`app/entry/src/main/resources/base/media/dsha_image_chat_{light,dark}.png`）。细节见
[对话空态插画](chat-artwork.md)。

## 反馈过程与取舍

1. 最初把透明插画叠在整页对话区上；用户指出“不是放到整个页面那么大”，要求的是替换
   空对话页的方框与“想从哪里开始？”。于是删除整页背景与 `Stack`，只改空态分支。
2. 只替换空态后，用户先觉得尺寸偏大；将 220 × 231vp 收缩到 160 × 168vp。
3. 用户仍觉得饱和蓝图案破坏整体色调。没有增加底板/背景或换掉 DSHA-Image 主题色，而是
   分别给 Light / Dark 设置透明度，让同一套品牌图案降低对比、自然融入画布。

## 版本与验证

- App 版本升至 `0.5.0-alpha.3`，`versionCode` 为 `5000003`；`Index.ets` 的版本
  常量同步。gateway 不改代码或版本。
- 没有新增可见文案或语言 key，六语言表不改。
- 验证：hvigor 签名构建并安装；真机确认 Light / Dark 空对话页仅显示替换插画、无旧方框
  与引导标题，已有对话不显示插画，并确认最终版本与外观；运行未改动的 gateway 测试作为
  回归。结果见 [v0.5.0-alpha.3 验证记录](verification-v0.5.0-alpha.3.md)。
