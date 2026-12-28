# v0.5.0-alpha.5 验证记录

验证日期：2026-12-28

版本：App `0.5.0-alpha.5`（`versionCode: 5000005`）；配套 gateway 保持
`0.5.0-alpha.1`，协议和代码未变。

环境：DSH `0.4.0-rc.1`；HarmonyOS API 26 平板（2800 × 1840，1vp = 2.5px，已解锁）。
文档不记录设备序列号、LAN IP 或本机路径。

## 构建与自动检查

- 版本：`app/AppScope/app.json5` 为 `0.5.0-alpha.5` / `5000005`，`Index.ets`
  版本常量同步；`gateway/package.json` 与 `GATEWAY_VERSION` 保持
  `0.5.0-alpha.1`，本轮没有改动 `gateway/`、协议或 DSH 偏好读写。
- hvigor：`assembleHap --mode module -p product=default -p module=entry@default
  -p buildMode=debug --no-daemon`，**BUILD SUCCESSFUL**；签名 HAP 经
  `hdc install -r` 安装成功。真机设置页版本行显示 `0.5.0-alpha.5`。
- 网关回归：`node --test --test-isolation=none test/*.test.mjs`，进程退出码 0，
  **35 passed / 0 failed**。
- 本地化：日/西/法/德/俄/葡六张表各 **296** 个唯一 key，每张都有
  `Resize conversation list`；新增内容仅用于分隔条 `accessibilityText`，没有新增
  可见文案。中英文键由 `t('调整对话列表宽度', 'Resize conversation list')` 提供。
- 本轮只改 App 布局、拖动逻辑与上述辅助功能标签，未改插画、颜色 token、对话内容
  或输入区布局。

## 真机分栏验证

以下 `pane-resizer` 是 16vp 命中区的布局节点，节点中心即侧栏右边缘；宽度换算为
`bounds 宽度 / 2.5`。App 本地偏好 `sidebarWidth` 在停止 App 后只读核对。

- **默认 270vp**：最终 `pane-resizer` 为 `[655,98][695,1770]`，中心 675px /
  270vp；侧栏宽 675px，对话页从 675px 开始，空态 `chat-empty-art` 为
  `[1538,594][1938,1014]`（与 alpha.4 相同）。握柄可见但不占额外布局宽度。
- **中间值联动**：在分隔条上横向拖动后，保存值为 `sidebarWidth=409`，
  `pane-resizer` 为 `[1003,98][1043,1770]`，侧栏与对话页都随拖动连续变宽/变窄，
  不是只改线条位置。
- **上限 440vp**：继续向右拖并超出上限，节点停在 `[1080,98][1120,1770]`
  （中心 1100px / 440vp），保存 `sidebarWidth=440`。对话区为 x=1100–2800px，
  宽 1700px / 680vp；空态插画中心为 1950px，与对话区中心一致，输入卡片完整且
  未溢出。
- **下限 220vp**：向左拖并超出下限，节点停在 `[530,98][570,1770]`
  （中心 550px / 220vp），保存 `sidebarWidth=220`。对话区为 x=550–2800px，
  宽 2250px / 900vp；空态插画中心为 1675px，与对话区中心一致。侧栏标题、
  四个顶栏图标、设备栏与设置入口均可见，较长会话名按原省略号规则显示。
- **重启持久化**：保存 220 后强制停止并重新启动，`pane-resizer` 仍为
  `[530,98][570,1770]`，插画仍为 `[1475,594][1875,1014]`。再从分隔条拖回
  270vp，保存 `sidebarWidth=270`；再次冷启动后节点恢复
  `[655,98][695,1770]`，插画恢复 `[1538,594][1938,1014]`。
- **主题**：在 270vp 下切到 Light 核对握柄与分隔位置可见、布局不变；随后在外观
  中设回**跟随系统**，DSH 共享配置 `ui-theme.preference` 为 `system`。系统当前为
  深色，最终 App 停留在深色新对话空态页、默认 270vp。
- **辅助功能**：分隔条带上述 `accessibilityText`，六种附加语言均有对应翻译；未做
  读屏逐项实测。

## 清理与范围

- 临时截图、布局转储、构建/网关日志与 App 偏好只读副本均已删除；
  设备 `/data/local/tmp` 的 `v055*` 临时文件全部清除，没有提交截图或偏好文件。
- 未创建、删除或编辑任何 DSH 会话或工作区；本轮只新增 App 本机 `sidebarWidth`
  布局偏好，并将用于测试的共享外观偏好恢复为 `system`。没有修改网关或账户信息。
- 已知边界：仅在宽屏平板上实测拖动、边界、中间值与重启持久化；未做手机竖屏、
  窄屏抽屉、运行中改变窗口尺寸、损坏偏好文件或手势取消的专项真机测试。相关路径
  由 840vp 判宽、显示时夹紧、空值/非有限值回退默认与取消恢复起始值兜底。
