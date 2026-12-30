# v0.5.0-alpha.1 方案：文件夹浏览、多文件夹工作区、对话选项与双图标

版本：App / gateway `0.5.0-alpha.1`（App `versionCode: 5000001`，protocol v1）。

## 目标

1. 添加工作区除手填路径外，可以像文件管理器一样逐级查看电脑文件夹并选择当前目录。
2. 工作区菜单的“重命名”改为“编辑工作区”，同时管理工作区名称与多个文件夹路径。
3. 新对话可选择工作区、预设模式（DSH Agent 预设）；对话可管理模型与权限。
4. 使用 DSHA-Image 新版 Light / Dark 图标，并在设置页提供图标选择。

## 网关设计

- **工作区编辑** `POST /v1/workspaces/:id/edit`：请求 `{ title, paths }`（`paths` 可省略，
  只改标题）。先校验标题、绝对目录、数量（1–64）与去重，再通过默认环境的
  `environments.setResources(id, [{kind:'dir', path}, ...])` 整体写入有序文件夹，最后
  `workspace.setTitle(title)`；标题失败时回滚目录。响应返回 `title`、`path` 和全部
  `paths`，`/v1/workspaces` 列表同步增加 `paths`。
- **主文件夹**：第一个目录即 DSH 环境主目录。默认“移动对话”工作区禁止更改首项，避免
  网关重启后找不到默认目录而新建另一个工作区；其他工作区可通过 App 的“设为主文件夹”
  把任意目录移到首位。至少保留一个文件夹，首项不可移除。
- **文件夹浏览** `GET /v1/fs/directories?path=`：认证后返回物理绝对路径、父目录、根快捷
  项、子文件夹名（无文件内容）、总数与是否截断；省略 `path` 打开 Home。只接受绝对路径，
  只返回 `isDirectory()` 的条目，最多 500 项；错误固定为 `filesystem/path-invalid` /
  `filesystem/directory-unavailable`。不提供写入、重命名、删除或文件读取。
- **对话选项目录** `GET /v1/options`：读取 DSH `agentPresets.remoteExportList()`、
  `permissionPresets.catalog()`、`modelController.catalog()`，返回可用性标志、预设默认项、
  权限默认值、模型分组、模型默认选择与思考强度。服务缺失或读取失败时对应
  `available: false`，不伪造选项。
- **新对话** `POST /v1/sessions`：兼容旧 `{workspaceId}`；新增可选 `agentPreset`、
  `model: {provider, model, reasoningEffort?}`、`permission`。先按选项目录校验，再调用
  `sessionController.create`；成功应用权限（`permissionPresets.setPreset`）与模型
  （`sessionController.selectModel`）。任何一步失败都会尝试删除刚创建的空会话并返回错误。
- **已有会话** `POST /v1/sessions/:id/model` 与 `/permission`：只允许可见会话，分别调用
  DSH 官方 `selectModel` / `setPreset`；权限切换遇到未物化会话时先通过 `agents.resolveAgent`
  尝试加载，否则返回 `sessions/permission-not-live`。`/v1/sessions`、
  `/v1/bootstrap` 的会话行增加可选的 `model`、`permission`、`presetSelectable`；已有
  `preset` 从 DSH 投影读取。模型切换由 DSH 自己决定是否更新默认模型，网关与 App 不直接
  修改 DSH 配置。
- **安全默认**：路由继续逐请求验证设备令牌；目录接口只暴露目录名；危险权限确认由 App
  弹出（`完全访问` 与 `自动审查`），确认前不提交；未配置服务或非法目录/选项都 fail closed。

## App 设计

- **添加工作区**：路径输入改为输入框 + “浏览”；底层仍保留手填。图形浏览器作为独立
  居中弹层叠加在添加/编辑弹窗上，显示路径、根快捷项、上一级、子目录列表和底部
  “选择此文件夹”。无效初始路径回退主目录并提示；打开时清除焦点以收起软键盘，避免底部
  按钮被遮挡。
- **编辑工作区**：菜单首项改为“编辑工作区”，打开新弹窗：名称输入、有序文件夹列表
  （首项“主文件夹”标签；非首项显示“设为主文件夹”与“移除”）、新路径输入 + 浏览/添加、
  说明、错误与取消/保存。默认工作区隐藏“设为主文件夹”并说明首项固定。保存后刷新
  bootstrap。原 `/rename` 网关路由保留兼容，但 App 菜单不再调用。
- **对话选项**：Composer 上方横向滚动芯片：新对话显示工作区、预设模式、模型、权限；
  已有会话只显示模型、权限。底部选项弹层含主页面与各子页，模型列表按 DSH provider 分组，
  选中带推理能力的模型进入思考强度子页；读取时显示进度/错误。新对话选择保留在草稿，
  发送第一条消息时随创建请求提交；已有会话切换立即调用网关并在成功后将返回的权威值
  写回本地会话行。`完全访问`/`自动审查` 先弹系统 `AlertDialog` 确认；取消不改变状态。
- **芯片响应性**：`OptionChip` 只接收种类 id，在 Builder 内部通过 `optionChipLabel()`
  读取状态。原因是 ArkUI 自定义 Builder 的按值字符串参数不会随状态重新求值；该修正已在
  真机确认工作区/预设/模型/权限芯片都会即时刷新。
- **图标**：`AppScope/app.json5` 的 `alternateIcons` 声明 `light` / `dark`；主图标及
  startIcon / Ability icon 更新为新版 Light。设置主列表“应用”分组增加“应用图标”，
  详情页两张带预览选项，调用 API 26 `bundleManager.setAlternateIcon`，成功后写入
  LocalStore 并提示，失败在页内显示；启动时重新应用已保存备用图标。原始 SVG 与说明
  见 [app-icon.md](app-icon.md)。

## 本地化与版本

- 新增界面英文 key 75 个，另补 `Read-only`（真机看到 `read-only` 主机值后加入本地化），
  六种额外语言表由 206 增至 282 个 key；中英文由 `t(zh, en)` 直接维护。
- App `versionName` / 网关 package / `GATEWAY_VERSION` 升至 `0.5.0-alpha.1`，App
  `versionCode` 升至 `5000001`；`engines.dsh` 保持 `^0.4.0-rc.1`，protocol 仍为 1。

## 验证计划

- 网关单测由 30 增至 35：文件夹浏览（只列目录、容器目录、无效路径、401）、工作区编辑
  （标题+多文件夹、仅标题、默认主目录保护、空/重复/非法/相对路径/空标题）、选项目录、
  新对话选项应用与非法输入不创建、应用失败清理、已有会话模型/权限更新与列表投影。
- hvigor 构建签名 HAP；检查六语言 key 数与缺失；真实 DSH 网关重载后用 `GET /v1/health`
  确认新版本。
- 临时配对设备/临时工作区/临时会话联调所有新增接口，并在真机走目录浏览、添加/编辑
  工作区、芯片与弹层、危险权限确认、现有会话权限/模型切换和图标切换；结束后清理。
