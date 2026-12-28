# v0.5.0-alpha.5 方案：可调宽度的对话列表与对话页

版本：App `0.5.0-alpha.5`（`versionCode: 5000005`），配套 gateway 保持
`0.5.0-alpha.1`（协议和代码不变）。本次只调整 App 宽屏布局与本地偏好。

## 目标

宽屏下在对话列表（侧栏）和对话页之间提供可拖动的分隔条，拖动时分栏宽度即时联动，
侧栏宽度保存在本机并在重启后保持。不改变当前对话、工作区、模型、权限或网关协议；
窄屏抽屉布局保持原样。

## 分隔条与宽度约束

- 根 `Stack` 在宽屏 `Row` 上方叠加 `PaneResizer`，位置为
  `x = currentSidebarWidth() - 8`、高 100%；**不占用布局宽度**，默认画面几何与
  alpha.4 一致。仅在 `hasToken && isWide && showSidebar` 时渲染。
- 命中区宽 **16vp**、透明背景，中央有 **3 × 36vp** 的圆角握柄（`pal().border`）；
  拖动中变为 **4 × 48vp** 的 `pal().accent`。不增加说明文字、底板或背景色，
  浅深主题沿用语义 token。`id('pane-resizer')` 便于界面核对。
- 侧栏默认 **270vp**；有效范围 **220–440vp**。上限还会按当前视口收紧：
  `min(440, viewportWidth - 420 - 16)`，即至少为对话区留出 420vp 并预留 16vp
  分隔条命中区；下限仍为 220vp。窄屏（`viewportWidth < 840vp`）不渲染分隔条，
  抽屉侧栏固定 270vp。
- 根节点 `onAreaChange` 每次记录 `viewportWidth`，并沿用 840vp 判宽屏；窗口变窄时
  展示宽度重新夹紧，但不主动覆盖保存值。隐藏侧栏时只移除分隔条，再次显示仍使用
  已保存宽度。

## 拖动、保存与无障碍

- `PaneResizer` 使用横向 `PanGesture`（单指、`distance: 1`）：开始时记录当前显示
  宽度；每次更新用“起始宽度 + `event.offsetX`”经统一夹紧函数得到新宽度；结束时
  四舍五入并保存到 App 本机 `LocalStore` 的 `sidebarWidth` 字符串偏好；取消时回到
  起始宽度且不保存。状态 `resizingPane` 只驱动握柄的强调色与尺寸。
- `initialize()` 在 `store.init()` 后读取 `sidebarWidth`：空值、非数字、非有限值或
  非正数都忽略并沿用默认 270vp；显示时始终经 `currentSidebarWidth()` 夹紧。
  保存沿用 `savePreference()` 的静默失败策略，写盘失败不阻断本次拖动。
- 仅新增一个辅助功能标签 key：`Resize conversation list`
  （中文“调整对话列表宽度”），无可见界面文案。日/西/法/德/俄/葡六张附加语言表
  各补 1 条至 **296** 个 key，全部含该 key；中英文仍由 `t(zh, en)` 直接维护。

## 版本与验证

- App 版本升至 `0.5.0-alpha.5`，`versionCode` 为 `5000005`；`Index.ets` 版本
  常量同步，`ui/I18n.ets` 增加辅助功能标签。gateway 不改代码或版本。
- 验证：hvigor 签名构建并安装；真机拖动新分隔条核对默认、中间值、上下限、侧栏与
  对话页联动、重启持久化、浅深主题与最终恢复默认宽度，并核对版本行；运行未改动的
  35 项网关单测作为回归。结果见 [v0.5.0-alpha.5 验证记录](verification-v0.5.0-alpha.5.md)。
