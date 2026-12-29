# v0.6.0-alpha.7 方案：弹窗重复弹出、行样式、拖动边框与编辑工作区弹窗

版本：App `0.6.0-alpha.7`（`versionCode: 6000007`）；配套 gateway 保持 `0.6.0-alpha.3`。
仅改 App 交互与样式，不新增文案或语言 key。

## 1. 再次点击入口不再重新弹出

`bindPopup` 的 `autoCancel` 会在点击入口时先隐藏弹窗并触发 `onStateChange`，而入口自身
的 `onClick` 随后又打开弹窗，形成“消失后立刻再弹”。现在入口在 `onTouch(Down)` 记录
按下瞬间弹窗是否已打开（`chatOptionAnchorTapKind`），`onClick` 据此判断：若按下时已打开，
仅关闭不重开；否则正常打开。设置“外观”行用 `appearanceAnchorTapWhileOpen` 同样处理。
跨入口点击不受影响，仍可直接切换到另一入口的弹窗。

## 2. 统一对话行与工作区行文字

`SidebarGroupRow` 的工作区标题改为 `fs(15)`、`FontWeight.Regular`、`pal().text`，
与 `SidebarSessionRow` 的对话标题完全一致，行高也随之统一。

## 3. 编辑模式拖动去掉蓝色边缘线

移除 `SidebarSessionRow` 中被拖行（`draggingRowKey === row.key`）的 1vp accent 边框，
保留 1.025 缩放与柔和投影作为拖动反馈。

## 4. 编辑工作区弹窗

- 删除“工作区名称 / Workspace name”独立标签，名称输入框直接跟在标题下。
- 名称输入框、文件夹条目、添加路径输入框改为透明底 + 1vp `borderSoft` 淡边缘线，
  取代原来的 `surfaceSoft` 胶囊底色，圆角与间距不变。

## 5. 验证

hvigor 重建并安装到 API 26 平板，真机核对四项：入口重复点击、侧栏行文字高度与颜色、
拖动样式代码路径、编辑工作区弹窗外观。详见
[验证记录](verification-v0.6.0-alpha.7.md)。
