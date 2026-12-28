# v0.5.0-alpha.4 验证记录

验证日期：2026-12-28

版本：App `0.5.0-alpha.4`（`versionCode: 5000004`）；配套 gateway 保持
`0.5.0-alpha.1`，协议和代码未变。

环境：DSH `0.4.0-rc.1`；HarmonyOS API 26 平板（2800 × 1840，已解锁）。
文档不记录设备序列号、LAN IP 或本机路径。

## 构建与自动检查

- 版本：`app/AppScope/app.json5` 为 `0.5.0-alpha.4` / `5000004`，`Index.ets`
  版本常量同步；`gateway/package.json` 与 `GATEWAY_VERSION` 保持
  `0.5.0-alpha.1`，本轮没有改动 `gateway/`、协议或偏好读写。
- hvigor：`assembleHap --mode module -p product=default -p module=entry@default
  -p buildMode=debug --no-daemon`，**BUILD SUCCESSFUL**；签名 HAP 经
  `hdc install -r` 安装成功。真机设置页版本行显示 `0.5.0-alpha.4`。
- 网关回归：`node --test --test-isolation=none test/*.test.mjs`，进程退出码 0，
  **35 passed / 0 failed**。
- 本轮只移动现有 UI 节点，没有新增或修改文案、语言表、插画资源、颜色 token 或
  不透明度；Light / Dark 插画仍为 160 × 168vp，不透明度分别为 0.82 / 0.55。

## 真机界面验证

- **入口位于插画下方**：Dark 与 Light 空对话页的 `chat-empty-art` 均为
  `[1538,594][1938,1014]`，`composer-option-workspace` 为
  `[1515,1034][1721,1107]`、`composer-option-preset` 为
  `[1751,1034][1961,1107]`。入口在插画下方约 8vp，不再出现在输入卡片上方。
- **整组居中**：两项入口与插画并集的水平中心为 1738px；2800px 屏幕减去左侧
  270vp（675px）侧栏后的主对话区中心为 1737.5px。整组在 TopBar 与底部 Composer
  之间由同一个 `Column` 垂直居中；浅深主题截图均确认没有挤压输入卡片或覆盖其他内容。
- **选择交互与重排**：从新入口打开“选择工作区”，选择 Windows-workspace 后标签即时
  更新，两项入口仍围绕同一中心（`[1423,1034][1813,1107]` 与
  `[1843,1034][2053,1107]`）；从新入口打开“预设模式”，选择 chat 后标签更新
  （工作区 / 预设宽度 `[1458,1034][1848,1107]` / `[1878,1034][2019,1107]`），
  组中心保持居中。弹层流程与上一版一致。
- **输入区与重置**：新对话的 Composer 不再出现工作区/预设入口；点顶部新对话后，
  已选草稿恢复为“移动对话 / standard”，整组仍在空态中心，底部权限/模型行位置不变。
- **已有对话隐藏空态**：打开已有会话“1加1等于几”，消息正常显示；
  `chat-empty-art`、`composer-option-workspace`、`composer-option-preset` 数量均为 0，
  只保留该会话底部的权限与模型入口。再点新对话后空态插画与两个入口恢复。
- **主题与恢复**：测试中切到 Light 核对浅色画面与 0.82 透明度，随后恢复为 **跟随
  系统**；DSH 共享配置 `ui-theme.preference` 为 `system`，系统当前为深色，最终 App
  停留在深色新对话空态页。

## 清理与范围

- 临时截图、布局转储与网关测试日志均已删除；设备 `/data/local/tmp` 的 `v054*`
  临时文件全部清除，没有提交截图。
- 未创建、删除或编辑任何 DSH 会话或工作区；草稿选择只存在本机内存并由新对话重置。
  除验证主题后在结束时设为 `system` 的共享外观偏好外，没有修改 DSH 数据或网关配置。
- 已知边界：只核对宽屏平板的空态与一个已有会话；未做手机竖屏、软键盘弹出或超长名称的
  新增专项回归（仍复用原有横向滚动与名称省略实现）。
