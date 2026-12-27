# v0.4.0-alpha.1 验证记录

验证日期：2026-12-27  
版本：App / gateway `0.4.0-alpha.1`（App `versionCode: 4000001`，protocol v1）  
环境：DSH `0.4.0-rc.1` Desktop（`Runtime.getVersion` 与安装包一致）；依赖
`@michengai/dsh-archive-manager` 1.12.2；HarmonyOS API 26 平板（2800 × 1840）。

## 自动验证

- `node --test --test-isolation=none test/*.test.mjs`：**30 passed / 0 failed**。
  - 继承 v0.3 的 28 项和 DSH 0.4 环境/归属回归；
  - 新增 `POST /v1/workspaces` 测试：已有目录创建、标题留空取目录名、指定标题、
    重复目录返回同一 id 且 `created: false`、空路径 400、不存在目录 400。
- hvigor `assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon`：
  **BUILD SUCCESSFUL**；签名 HAP 成功 `hdc install -r`。
- 六种额外语言表：每种 **206** 个唯一 key；新增 12 个 key 全部存在，旧 194 个不变。
- 版本一致：App `app.json5`、设置/关于页常量、gateway `package.json`、`GATEWAY_VERSION`
  均为 `0.4.0-alpha.1`；`engines.dsh` 保持 `^0.4.0-rc.1`。

## 真实 DSH 0.4 网关验证

网关已通过 DSH 插件管理器重新装载为 `0.4.0-alpha.1`：

- `GET /v1/health` 返回
  `{"ok":true,"service":"dsh-harmony-assistant-gateway","protocol":1,"version":"0.4.0-alpha.1"}`；
- 使用一次性本地验证设备（测试后立即撤销，不保存 token）：
  - `POST /v1/workspaces` 使用已创建临时目录 → `created: true`，标题与路径匹配请求；
  - 同目录再次添加 → `created: false`，`workspaceId` 与第一次相同；
  - `GET /v1/workspaces` 能读到新工作区及其默认环境 `path`；
  - 不存在的目录 → 400 `workspaces/create-failed`；
  - `POST /v1/workspaces/:id/delete` 清理临时工作区 → `deleted: true`，列表中消失；
  - 临时目录与临时设备均已移除/撤销。
- 该请求链全部由真实 DSH 注册表完成；网关未写 `workspace.json`、未创建目录。
- 之前的 DSH 0.4 会话创建/prompt/永久删除/工作区重命名回归在本轮代码下仍由 30 项网关
  测试覆盖；本轮网关只新增 `POST /v1/workspaces` 与版本号变化，没有改既有会话路由。

## 真机 UI 回归

最终 v0.4.0-alpha.1 HAP 在平板解锁后完成交互回归（通过 hdc UI 注入、层级边界与截图核对，
不保存截图）：

- **工作区折叠修复**：首次验证点击后只有状态数组改变、列表仍显示旧行。排查为折叠 key
  使用 `workspace:<id>`，而 sessionRows 查询误用裸 `<id>`；统一带前缀 key 并让
  `sessionRows(collapsed)` / `sessionListKey(row, collapsed)` 显式接收状态后复测通过。
- **工作区模式**：点击 mobile-chat 后其全部会话与后续组整体上移，再次点击恢复；点击
  WSL-workspace 等其他工作区行同样生效。收起/展开时 `folder_fill`/`folder` 图标切换。
- **缩进修正**：真机首次测量对话标题 x=135、工作区文字 x=105，相差约 12vp，缩进过头。
  修正为工作区行统一 depth 步长 18vp、会话绘制用 `(depth-1)*18` 并加 24vp 状态槽后，
  工作区模式、树模式和单一列表的对话标题与对应工作区文字都在同一 x=105 边界对齐。
  子工作区行相对根工作区缩进到 x=150；其对话标题也为 x=150，与子工作区文字对齐。
- **工作区树 + 临时子工作区**：经 App 右侧 folder-plus 打开添加弹层，输入电脑上已存在的
  临时子目录与标题，确认后新工作区同时出现在 DSH（`parentId` 指向 mobile-chat）和 App
  树节点，子工作区行 x=150。折叠父工作区会隐藏该子工作区及其会话；单独折叠子工作区只
  隐藏子会话、父会话保留；再展开均恢复。
- **添加工作区 UI**：真实在弹层中通过键盘填入目录路径与可选标题并点“添加”，成功后弹层
  关闭、server 数据刷新、树中出现新行；随后在该新工作区中经真实网关创建并完成一条临时
  对话，刷新 App 后见到子工作区会话，验证了 `POST /v1/sessions`、prompt 与 App 归属。
- **单一列表**：切换到单一列表后无任何工作区行，可见对话标题均为 x=105，统一保留 24vp
  状态槽；所有原工作区会话仍显示。
- **编辑入口/退出**：顶栏右侧整理为 folder-plus（添加工作区）/ 搜索 / 视图选项 / 铅笔；
  点击铅笔进入编辑态，标题变“选择对话”，右上为蓝色叉号（无“退出编辑”文本），
  行首显示选择圆圈；点击叉号成功回到普通态与设备 footer。
- **状态槽圆点**：运行态会话的 7vp 蓝点出现在标题左侧 24vp 槽内（与 folder 图标占位对齐），
  不在文字与圆点之间反复挤动；普通无状态行保留同样的空白槽。
- **清理**：临时子工作区会话和注册关系通过真实网关删除，临时子目录删除，临时设备撤销，
  视图模式恢复为 `工作区`；App 回到新对话页，原始会话与排序仍在。

添加工作区表单目前只接受电脑绝对路径；不提供目录选择器。未做手机竖屏/外接键盘回归。

## 已知边界

- 状态槽只显示当前 App 已有的运行中状态。DSH 0.4 的 `sessionController.list()` 没有
  提供独立的“完成/待审批/未读”权威字段，本轮没有臆造新的未读状态，也没有改动网关
  会话状态协议；后续要区分这些状态需先由网关获得权威数据再接入同一槽位。
- 工作区默认展开；折叠状态保存在本机（key 为工作区 id / `ungrouped`），不会写回 DSH。
- 添加工作区要求目录已存在；不会自动创建文件夹。重复目录由 DSH 返回已有工作区，
  App 只提示“该目录已经是工作区”。
- 本轮未做多模型审查（属于局部 UI 迭代）；上一版本多模型审查记录仍保留。
