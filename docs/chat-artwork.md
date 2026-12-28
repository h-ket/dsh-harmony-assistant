# 对话空态插画

v0.5.0-alpha.3 起，空对话页中央显示 HDSHA 的太阳与鲸鱼，替代旧版的蓝色方框标志和
“想从哪里开始？ / Where would you like to begin?”标题。它是**空对话页的状态插画**，
不是铺满对话区的壁纸：画布仍是主题的 `chatBg`，不添加底色、圆角底板、卡片、阴影或
蒙层。启动、配对页的 `BrandMark` 与桌面应用图标不受影响。

## 素材

| 主题 | HDSHA 源稿 | 仓库矢量稿 | 运行 PNG |
|---|---|---|---|
| 浅色 | `projects/HDSHA/HDSHA.light.svg`（`0.2.0-alpha.7`） | [hdsha-chat-light.svg](assets/hdsha-chat-light.svg) | `app/entry/src/main/resources/base/media/hdsha_chat_light.png` |
| 深色 | `projects/HDSHA/HDSHA.dark.svg`（`0.3.0-alpha.5`） | [hdsha-chat-dark.svg](assets/hdsha-chat-dark.svg) | `app/entry/src/main/resources/base/media/hdsha_chat_dark.png` |

生成步骤（对两份源稿分别执行）：

1. 删除 `<path id="tile" .../>` 圆角底板；保留太阳渐变圆、鲸鱼和眼睛，颜色不变。
2. 将根 `<svg>` 定为 `width="800" height="840" viewBox="166 132 800 840"`，只裁取
   太阳与鲸鱼的紧凑构图。
3. 以 1280 × 1344（800 × 840 的 1.6 倍）栅格化为 RGBA PNG；背景透明，四角
   alpha 为 0，不嵌入其他位图或圆角底板。

`docs/assets/` 保留上述可审查矢量稿；`app/` 只打包 PNG。应用图标另有资源与切换路径，
见 [应用图标](app-icon.md)。

## 运行时

- 条件沿用空态：没有消息、未在运行、没有实时正文和实时思考。已有消息或流式生成时
  走正常列表，不渲染该插画。
- 单一 `Image`（`id('chat-empty-art')`）居中显示，`ImageFit.Contain`，宽高
  **160 × 168vp**，可访问性文本为 `HDSHA`，只是静态画面，不参与任何业务状态。
- v0.5.0-alpha.4 起，新对话草稿（`activeSessionId` 为空）在插画下方 8vp 显示工作区与
  预设模式入口；插画和入口由空态 `Column` 作为一组居中，入口行不再出现在输入卡片
  上方。已有对话不显示这两个草稿入口。
- `dark()` 按当前解析后的主题选图：系统深色/显式深色用 `hdsha_chat_dark.png`，
  否则用 `hdsha_chat_light.png`。不通过运行时着色把同一张图变成另一主题。
- 为融入中性界面，保留 HDSHA 原始色稿并降低显示强度：**浅色 0.82、深色 0.55**
  （`emptyChatArtworkOpacity()`）。不增加额外背景或混合层，浅深变化只影响这张图。

旧 `BrandMark` Builder 仍由启动和配对页使用，未因空态替换而删除。
