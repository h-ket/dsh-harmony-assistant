# v0.6.0-alpha.6 验证记录

验证日期：2026-12-29

版本：App `0.6.0-alpha.6`（`versionCode: 6000006`）；配套 gateway 保持
`0.6.0-alpha.3`，协议与后端未改。环境：DSH `0.4.0-rc.1` Desktop；HarmonyOS API 26
平板（2800 × 1840）。不记录设备序列号、LAN IP、本机路径或密钥。

## 构建与版本

- hvigor `assembleHap --mode module -p product=default -p module=entry@default
  -p buildMode=debug --no-daemon`：**BUILD SUCCESSFUL**；签名 HAP 经
  `hdc install -r` 安装并启动。最终包在恢复正式动画时长（弹出 130ms / 退出 90ms）
  后重新构建安装。
- 设置页“关于”中的版本行读回 `0.6.0-alpha.6`；`app.json5` 为
  `0.6.0-alpha.6` / `6000006`，`Index.ets` 版本常量同步。网关 `0.6.0-alpha.3`
  未改（`package.json` / `GATEWAY_VERSION` 均未动）。
- 未新增 `t()` key、语言表条目或资源：推理等级行复用已有英文键
  `Reasoning effort`（中文显示“推理等级”），其余选项/说明均为既有文案。

## 真机核对：新对话草稿

- **工作区弹窗**：点击插画下方的“移动对话”弹出卡片式小弹窗（向下、300vp 宽），
  列出 `移动对话 / WSL-workspace / Windows-workspace` 及路径；当前项为 accentSoft
  圆角底 + 对勾。选择 `WSL-workspace` 后底部标签立即变为 `WSL-workspace` 且弹窗
  关闭；重新打开选择 `移动对话` 恢复为默认草稿。
- **预设模式弹窗**：向下弹出，列出 `standard / 标准模式（WSL 旧版）/ 标准模式（WSL）/
  ptc / minimal`，`standard` 带选中样式；选择 `ptc` 后标签变为 `ptc` 且弹窗关闭。
  后续新开/重启新对话恢复为 `standard`。
- **权限弹窗**：在输入区向上弹出，列出 `只读 / 工作区内写入 / 完全访问 / 自动审查`
  及底部权限说明（内容超过 380vp 时弹窗内滚动）。选择 `只读` 后标签更新、弹窗关闭；
  重新打开时 `只读` 带选中样式。选择 `自动审查` 弹出系统确认框
  “启用自动审查？”，点“允许”后弹窗关闭、标签更新为 `自动审查`。最终新对话默认恢复为
  `工作区内写入`。
- **模型两行主弹窗**：输入区向上弹出，初始两行为
  `模型 → Hy4.1 flash · x0.00`、`推理等级 → High`，右侧均有小箭头；无箭头、无白边。
- **模型选择**：点击“模型”行淡出切换为按提供商分组的模型列表
  （`DeepSeek API`、`DeepSeek Account`、`opencode-go`、`CodeArts` 等，列表内可滚动）。
  选择 `Qwen3.8 Flash` 后弹窗关闭、输入区标签变为 `Qwen3.8 Flash · Off`（带入该模型
  默认档位 Off）。重新打开主弹窗两行为 `Qwen3.8 Flash` / `Off`。
- **推理等级随模型变化**：
  - `Qwen3.8 Flash`：默认、Off、Minimal、Low、Medium、High；当前 `Off` 选中。
    选择 `High` 后标签变为 `Qwen3.8 Flash · High`。
  - 通过模型列表改用 `DeepSeek-V4.1-Flash`：标签变为 `DeepSeek-V4.1-Flash · High`；
    其推理等级为 默认、Off、Low、High、Max（带英文说明），当前 `High` 选中；
    滚动后选择 `Max`，标签变为 `DeepSeek-V4.1-Flash · Max`。
  - `DeepSeek V4.1 Flash 1017`：推理等级为 默认、Low、High、Max（无 Off/Medium）。
  - 默认的 `Hy4.1 flash · x0.00`：可见档位为 默认、High。
  以上确认档位与说明由当前模型的 `reasoning.efforts` 决定，而非固定列表。

## 真机核对：已有会话立即写回

- 打开已有会话“圆周运动加速度方向”，记录修改前底部标签：
  `DeepSeek V4.1 Flash 1017 · Max`、`工作区内写入`。打开模型主弹窗，两行为
  `DeepSeek V4.1 Flash 1017` / `Max`，与当前会话一致。
- **模型写回**：点击“模型”进入列表，滚动到 `DeepSeek API` 组选择
  `DeepSeek-V4.1-Flash`；等待网络返回后弹窗自动关闭，标签变为
  `DeepSeek-V4.1-Flash · High`。期间 `chatOptionBusy` 生效，成功后不会停留在旧页面。
- **推理等级写回**：从模型主弹窗进入推理等级，滚动选择 `Max`；等待后弹窗自动关闭，
  标签变为 `DeepSeek-V4.1-Flash · Max`。
- **权限写回**：打开权限弹窗选择 `只读`，网络返回后弹窗关闭、标签变为 `只读`；
  重新打开弹窗 `只读` 为当前选中项。
- **恢复**：通过同一流程把模型改回 `opencode-go` 组的 `DeepSeek V4.1 Flash 1017`
  （切回后默认档位为空，主弹窗显示 `默认`），再从推理等级选择 `Max`；权限改回
  `工作区内写入`。最终底部标签恢复为 `DeepSeek V4.1 Flash 1017 · Max` 与
  `工作区内写入`，与修改前一致。

## 外观弹窗与主题

- **深色**（系统当前为深色，App 设为跟随系统）：在设置点击“外观”，弹窗显示
  `系统 / 浅色 / 深色`，`系统` 带 accent 对勾。布局中弹窗卡片范围约
  `[1750,1271][2135,1583]`（px）；对左上与右下圆角邻域采样，RGB 三分量均 > 60 的
  亮像素为 **0**，放大图圆角为干净的深色过渡并带柔和投影，与卡片外的深色背景自然
  衔接，无 alpha.4/alpha.5 前出现的浅灰亮环。
- **切换浅色**：选择“浅色”后设置页与对话页切换为浅色主题；再次打开外观弹窗，
  白底卡片、soft shadow、`浅色` 蓝色对勾显示正常，无裁切；对话区模型两行弹窗在浅色下
  同为白底圆角卡片、深色文字、无白边异常。
- **恢复跟随系统**：最后通过外观弹窗选择“系统”，共享 profile 配置
  `ui-theme.preference` 读回 `system`，App 回到深色主题；设置值为“跟随系统”。
- 视觉验证中使用了浅色主题，验证结束已恢复；未改字体设置。

## 动画与切换时序

正式实现：`bindPopup` 使用 `rowMenuTransition()`——弹出 130ms 透明度 + 0.96→1 缩放
（EaseOut），退出 90ms 透明度（EaseIn）；模型/推理等级切换在旧弹窗的
`onStateChange(isVisible=false)` 后重新显示同一锚点的新页面。

由于 `snapshot_display` 单次抓帧间隔约 0.6s，无法直接捕捉正式实现的 220ms 总过渡，
采用临时放慢的验证包（仅改 `rowMenuTransition()` 的 duration 为 1800ms / 1400ms，
其余代码相同）抓帧：

- **弹出**：在点击模型入口后约 1.0s 与 1.6s 的帧中，模型两行弹窗呈半透明、轻微缩小；
  约 2.2s 后与最终帧一致。确认不是瞬间出现。
- **模型 → 模型列表**：约 1.0s 旧两行弹窗仍可见；约 1.6s 旧弹窗半透明并缩小；
  约 2.2s 为空档；约 2.7s 新模型列表半透明出现；约 3.2s 更接近不透明；约 3.8s
  完全显示。抓帧结束后布局转储仍可读到模型列表分组，说明新弹窗未被关闭。
- **发现并修复的竞态**：首版用“隐藏后延迟 100ms/1400ms 再打开”的定时器实现；放慢
  主题时长后，旧弹窗的隐藏事件晚于定时器到达，会把刚重新打开的弹窗清掉。改为由
  `onStateChange(isVisible=false)` 驱动待切换页后重新抓帧，以上帧序列与最终仍打开的
  状态均通过；正式 130/90ms 包也再次确认模型列表与推理等级页切换后保持打开、
  点击外部可关闭。
- 正式速率的抓帧（间隔约 0.6s）首帧已是最终弹窗，未观察到闪烁/重影；中间帧证据来自
  放慢包。验证结束后已把时长恢复为 130ms / 90ms 并重建最终包（全文件检索无临时数值残留）。

## 其他回归与清理

- 设置 → 新对话默认：主页面四行（默认工作区 / 默认预设模式 / 默认权限 / 默认模型）
  正常；进入“默认工作区”仍显示原全屏列表（移动对话 / WSL-workspace /
  Windows-workspace），返回后回到设置并最终回到对话页。
- 网关未改动；按 `node --test --test-isolation=none test/*.test.mjs` 回归
  **40 passed / 0 failed**。
- `git diff --check` 通过；文档相对链接全部存在；仓库文件无 UTF-8 BOM。
- 验证中产生的临时截图、裁剪图、布局 JSON、放慢脚本已删除；设备 `/data/local/tmp`
  无本轮残留。App 最终停留在新对话页，草稿为 `移动对话 / standard /
  工作区内写入 / Hy4.1 flash · x0.00 · High`，外观跟随系统。
