# v0.5.0-alpha.1 验证记录

验证日期：2026-12-27～28  
版本：App / gateway `0.5.0-alpha.1`（App `versionCode: 5000001`，protocol v1）  
环境：DSH `0.4.0-rc.1` Desktop；HarmonyOS API 26 平板（2800 × 1840）；本地临时配对
设备验证，测试后撤销，不保存令牌。文档不记录设备序列号、LAN IP 或本机路径。

## 自动验证

- 网关：`node --test --test-isolation=none test/*.test.mjs`，**35 passed / 0 failed**。
  - 原有 30 项继续通过（配对、流、偏好、工作区/会话管理、归档、DSH 0.4 环境语义）。
  - 新增 5 项覆盖：
    - `GET /v1/fs/directories` 只返回子目录、排除文件、路径/父目录/roots、相对路径 400、
      不存在与指向文件的路径 400、未认证 401；
    - `POST /v1/workspaces/:id/edit` 同时修改标题与多文件夹、仅改标题保留目录、默认工作区
      主文件夹保护、空/重复/不存在/相对路径与空标题错误；
    - `GET /v1/options` 返回预设（含 broken 不可选）、权限与模型目录；
    - `POST /v1/sessions` 应用预设/模型/权限、非法输入不创建、应用失败删除空会话；
    - 已有会话模型/权限更新、响应与列表投影、404/400 验证。
- hvigor：`assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon`，**BUILD SUCCESSFUL**；签名 HAP 通过 `hdc install -r` 安装并启动。
- 六种额外语言表：每种 **282** 个唯一 key（原 206 + 新增 75 + `Read-only` 1），
  对 `Index.ets` 中全部 `t(zh, en)` 英文 key 检查 **missing=0**；中英文直接取自 `t()`。
- 版本/资源一致：App `app.json5`、设置/关于版本常量、gateway `package.json`、
  `GATEWAY_VERSION` 均为 `0.5.0-alpha.1`；App `versionCode: 5000001`；`engines.dsh`
  保持 `^0.4.0-rc.1`。`app.json5` 含 `alternateIcons` 的 `light` / `dark` 资源。
- AppScope 三个图标 PNG 与 Entry 两个 PNG 为透明 RGBA；Light/Dark 432×432 的角像素
  alpha 均为 0；Light/Dark 源 SVG 分别标识 `0.2.0-alpha.7` 与 `0.3.0-alpha.5`。

## 真实 DSH 网关验证

网关经 DSH 插件管理器禁用/启用重新装载：

- `GET /v1/health` 返回
  `{"ok":true,"service":"dsh-harmony-assistant-gateway","protocol":1,"version":"0.5.0-alpha.1"}`。
- `GET /v1/options` 实时返回 DSH 当前目录：7 个 Agent 预设（默认 `standard`）、3 个权限
  预设（默认 `workspace-write`：`read-only` / `workspace-write` / `danger-full-access`）、
  3 个模型提供方分组（含默认模型与 reasoning effort）；未硬编码模型名。
- `GET /v1/fs/directories` 不传 `path` 返回主目录的物理路径、父目录、2 个根快捷项和
  实际子目录列表。
- 在临时目录创建临时工作区，调用编辑接口后返回标题与 2 个有序目录；`/v1/workspaces`
  也返回 2 个 `paths`。用默认模型、`standard` 预设、`workspace-write` 权限创建临时会话，
  发送并在 DSH 完成后，列表返回同一 `sessionId`、模型、权限与标题；调用已有会话
  `/model`（同一路由/effort）和 `/permission`（`read-only`）均成功，列表投影随之更新。
- 另用显式 `workspaceId` 创建非默认工作区临时会话，`/v1/workspaces` 的 `sessionIds`
  确认新会话归属于该临时工作区，而不是默认工作区（App 端到端见下）。
- 临时会话先删除，再删除临时工作区，最后撤销临时验证设备；`/v1/bootstrap` 确认临时
  workspace/session 均不存在，默认移动工作区会话数恢复为测试前的 6。

## 真机 UI 回归

通过 hdc 注入、层级边界、截图和网关/DSH 数据核对；不保存或提交截图。

### 新对话与对话选项

- 新对话页 Composer 上方显示 4 个芯片：工作区、预设模式、模型、权限，初始为
  “移动对话 / standard / DeepSeek V4.1 Flash 1017 · Max / 工作区内写入”。
- 第一次实现发现自定义 `@Builder` 只按值接收拼接后的字符串导致切换后芯片不刷新；
  改为 `OptionChip(kind)` 在 Builder 内部读取状态后，真机切换工作区为 WSL-workspace、
  预设为 chat、模型为 DeepSeek-V4-Pro + High、权限为只读，均即时反映在芯片上（随后恢复
  默认或重新启动以清除草稿）。
- 工作区/预设/模型/权限子页面分别显示目录：7 个预设、3 个权限，以及 3 个 provider 分组；
  点击 DeepSeek-V4-Pro 进入“思考强度”子页（默认/Off/Low/High/Max），选择 High 后芯片更新。
- 权限选择“完全访问”时弹出 `AlertDialog`，含风险说明与取消/允许；点击取消后权限保持
  工作区内写入。选择 `read-only` 后芯片显示“只读”。
- 新对话端到端：将新对话工作区改选临时多文件夹工作区**后发送临时提问**；App 创建会话
  并收到回答，`/v1/bootstrap` 显示该会话 `workspaceId` 为临时工作区、`preset=standard`、
  `permission=workspace-write`、模型默认值与所选一致；侧栏在临时工作区下出现对应会话。

### 已有对话选项

- 打开已有对话时芯片只保留模型与权限（无工作区/预设），值来自 DSH 会话投影。
- 在临时会话的“对话选项”中打开模型页：列表按 provider 分组；滚动到 opencode-go 的当前
  模型并进入思考强度页，选择同样的 Max；返回主页面只列模型与权限，无错误。
- 在临时会话把权限切到只读，芯片与主页面立即变为“只读”；临时会话结束后通过
  `/v1/sessions` 核对：`permission=read-only`、`model=opencode-go/deepseek-v4.1-flash/max`。

### 添加工作区的目录浏览与编辑工作区

- 添加工作区弹窗路径输入旁出现“浏览”。用有效初始路径打开后，浏览器显示物理绝对路径、
  “主目录”/盘符根快捷项、上一级、`child` 子文件夹与“选择此文件夹”；软键盘在打开浏览器
  时收起（首次发现键盘遮挡底部按钮，加入 `clearFocus()` 后复测）。
- 点击 `child` 进入子目录，路径区更新为子路径，显示空状态；点击“选择此文件夹”返回添加
  弹窗，路径输入框更新为该子目录。初始路径无效时自动回退主目录并显示提示。
- 填写标题并提交，新工作区出现在侧栏顶部；长按该行菜单为“编辑工作区 / 归档所有会话 /
  归档工作区 / 删除工作区”（修复过一次补丁误改会话菜单首项的问题，复测会话/工作区
  两个分支的路由与文案正确）。
- “编辑工作区”弹窗显示名称输入、当前文件夹（主文件夹标签）、路径输入、浏览、添加、
  取消/保存。输入第二个目录并点“浏览”，浏览器从该目录打开，选择当前文件夹后返回；
  列表显示两个文件夹，第二项有“设为主文件夹 / 移除”。点击“设为主文件夹”后第二项移到
  首位并标记主文件夹。保存后侧栏标题更新，网关核对为 2 个 `paths` 且新主文件夹在首位。
- 真机用可编辑路径与标题验证，临时目录在 `.scratch` 下，结束后删除。

### DSHA-Image Light / Dark 图标

- 设置主页面“应用”分组显示“应用图标”，右侧为当前“雾蓝柔光”；点开图标页两张大卡片
  分别显示 Light“雾蓝柔光”和 Dark“深海夜光”的预览、标题与说明，Light 初始带 accent
  描边与勾选。
- 选择 Dark 后卡片选中样式切到 Dark，Toast 显示“已切换到 Dark 图标”，页面无错误；
  `hdc shell bm dump -n com.dshharmonyassistant.app` 显示 `alternateIcons` 含
  `$media:app_icon_light` 与 `$media:app_icon_dark`，`curAlternateIconName` 为 `"dark"`。
- 再选择 Light 后界面回到 Light 选中，`curAlternateIconName` 为 `"light"`；测试后保留
  Light。

## 清理

- 为测试创建的临时会话（API 联调 1 个、App/UI 联调 3 个，其中包括一个被误留的空会话，
  先发临时消息使其可删除后再删）、两个临时工作区（API 联调与 App 编辑各一个）、相应
  临时目录和所有临时验证设备均已删除/撤销；临时工作区已从 `/v1/workspaces` 消失，
  默认工作区会话数恢复为 6。
- 未创建/修改真实用户文件的正文内容；编辑工作区的测试目标只涉及 `.scratch` 内临时目录，
  不使用用户真实项目目录的删除操作。界面临时草稿在重启后恢复默认。

## 已知边界

- 文件夹浏览只提供子目录名与路径，不显示文件、不读文件内容、不提供新建/删除；仅认证
  设备可用且单次最多 500 项。
- 默认工作区“移动对话”的主文件夹固定；其他工作区的主文件夹可在编辑弹窗调整。修改一个
  已被 DSH 使用的工作区目录列表不会迁移已存在会话的 cwd，新会话才使用新的主目录。
- 预设模式仅在新对话创建时可选；已开始会话的预设由 DSH 固定，不在 App 中途切换。
- 模型切换沿用 DSH `sessionController.selectModel()`，由 DSH 按其约定保存默认模型；
  App 不保存模型 Key，也不绕过 DSH 校验。
- `bundleManager.setAlternateIcon` 需要 API 26.0.0+ 的备用图标支持；不支持时设置页会显示
  失败并保留主 Light 图标。设备重启后是否由系统保持备用图标未在重启场景单独验证；App
  启动时会读取本机保存的选择并重新应用。
- 本轮没有手机竖屏/外接键盘回归；长按拖拽排序与 Markdown 渲染沿用上一版本验证，未改动。
