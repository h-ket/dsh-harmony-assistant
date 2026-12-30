# 局域网网关协议 v1

约定：

- Base URL：`http://<电脑IP>:17890`
- JSON 编码 UTF-8；成功响应含 `ok: true`，错误为
  `{ "ok": false, "error": { "code": "...", "message": "..." } }`。
- 除 `/v1/health` 和 `/v1/pair` 外，全部要求
  `Authorization: Bearer <deviceToken>`。

## 1. 配对与发现

### `GET /v1/health`（无需令牌）

```json
{ "ok": true, "service": "dsh-harmony-assistant-gateway", "protocol": 1, "version": "0.5.0-alpha.1" }
```

### `POST /v1/pair`（无需令牌）

请求：`{ "code": "12345678", "deviceName": "MatePad", "platform": "HarmonyOS" }`

响应：

```json
{
  "ok": true,
  "protocol": 1,
  "token": "<只返回一次的随机设备令牌>",
  "device": { "id": "...", "name": "MatePad", "createdAt": 0 },
  "server": { "name": "DSH", "version": "0.5.0-alpha.1" },
  "defaultWorkspaceId": "<移动对话工作区 id>"
}
```

同一 IP 一分钟内连续失败 8 次后暂时返回 HTTP 429。

### 本机管理页（仅回环地址）

- `GET /` 或 `/admin`：显示配对码、电脑可访问地址、已配对设备。
- `POST /admin/rotate-code`：更换配对码（固定配置的 `pairingCode` 除外）。
- `POST /admin/revoke`：表单 `id=<deviceId>`，撤销一个设备令牌。

## 2. 工作区与会话

### `GET /v1/bootstrap`

返回 App 启动所需全部数据：

```json
{
  "ok": true,
  "protocol": 1,
  "gateway": { "version": "0.5.0-alpha.1", "startedAt": 0 },
  "device": { "id": "...", "name": "MatePad" },
  "defaultWorkspaceId": "ws-mobile",
  "workspaces": [
    { "id": "ws-mobile", "title": "移动对话", "path": "C:\\...\\DSH\\mobile-chat", "paths": ["C:\\...\\DSH\\mobile-chat"], "isDefault": true, "sessionIds": ["..."] },
    { "id": "ws-child", "title": "子目录", "path": "C:\\...\\DSH\\mobile-chat\\notes", "parentId": "ws-mobile", "sessionIds": [] }
  ],
  "sessions": [
    { "id": "session-...", "title": "标题", "workspaceId": "ws-mobile", "running": false, "updatedAt": 0, "preset": "standard", "model": { "provider": "...", "model": "...", "reasoningEffort": "max" }, "permission": "workspace-write" }
  ],
  "archivedSessionIds": ["session-old"],
  "pinnedSessionIds": [],
  "archiveStateAvailable": true
}
```

`workspaces[].path` 在 DSH 0.4 中读取自工作区默认环境的主目录（`workspaceRegistry.environments.mainDirectory(workspace.defaultEnvironmentId)`），
`workspaces[].paths` 是同一默认环境按顺序排列的全部目录资源（第一个仍是主目录）；
两者都不是旧版的 `Workspace.path`。会话是否属于工作区只看 `workspace.sessionIds` 的记账，
不再按会话的 `cwd` 推断；没有记账的会话显示为未分组。工作区凭据以 `workspaceId` 为准，
DSH 0.4 起不同工作区允许同名。

`bootstrap.archiveStateAvailable`：为 `false` 表示网关无法确认已归档工作区，本次
`workspaces` / `sessions` 未按已归档工作区过滤；App 显示提示，但连接保持在线。写
操作（如发送消息）在该状态下仍按原有规则失败关闭。`POST /v1/sessions/:id/cancel` 在归档状态不可确认时返回 503 `archive-state/unavailable`，与提示/流/批量操作一致。

`workspaces` 返回全部已注册工作区（包括暂无会话的工作区），但会排除 DSH Archive Manager
标记为已归档的工作区；对应工作区的会话也从 `sessions` 排除，而不会变成未分组。
`sessions` 是 DSH 当前可见的普通顶层会话（不含空白会话、子代理会话），包含已归档会话，
按更新时间降序；App 根据视图筛选条件决定是否显示。已删除工作区留下或原本未归属任何
工作区的可见会话仍有 `workspaceId` 字段，但值为空字符串 `""`（Ungrouped / 未分组）。
`workspaces[].parentId` 仅在存在路径严格为其祖先的已注册工作区时出现（用于
`Workspace Tree` 分组），根工作区省略该字段。
`archivedSessionIds` / `pinnedSessionIds` 直接来自 DSH `workspaceRegistry`，是客户端视图的
唯一归档/置顶依据；归档会话在 App 中只读，取消归档后才能打开。App 通过下面的
`POST /v1/sessions/actions` 批量置顶/取消置顶或归档/取消归档。
标题来自 DSH 的 `title` 投影；缺失时回退为“新对话”。
`sessions[].preset` / `model` / `permission` 来自 DSH 会话投影（Agent 预设、模型选择、
`permissions` 当前值）；已开始的会话或投影尚未给出模型时字段可省略。App 用这组字段显示
当前选项，并通过下面具名接口或 `/v1/options` 读取完整可选目录。

归档工作区的过滤读取自可选 `@michengai/dsh-archive-manager` overlay 的
`archivedWorkspacesReadOnly()`；未安装该插件时按“没有归档工作区”处理。工作区删除仍由
DSH 核心 `workspaceRegistry.delete` 完成（见下文）。

`GET /v1/sessions` 同样返回 `sessions`、`archivedSessionIds` 和 `pinnedSessionIds`（支持
现有 `workspaceId` 查询参数）。

### `GET /v1/options`

返回当前 DSH 进程可用的对话选项目录；需要设备令牌：

```json
{
  "ok": true,
  "defaultWorkspaceId": "ws-mobile",
  "presets": {
    "available": true,
    "items": [
      { "id": "standard", "name": "standard", "description": "", "isDefault": true, "available": true }
    ]
  },
  "permissions": {
    "available": true,
    "options": [{ "value": "workspace-write", "name": "workspace-write", "description": "..." }],
    "defaultPreset": "workspace-write"
  },
  "models": {
    "available": true,
    "default": { "provider": "deepseek", "model": "deepseek-flash" },
    "groups": [
      { "id": "deepseek", "name": "DeepSeek", "models": [
        { "id": "deepseek-flash", "name": "DeepSeek-V4.1-Flash", "reasoning": { "efforts": [], "defaultEffort": "high" } }
      ] }
    ],
    "failures": []
  }
}
```

- `presets` 通过 `ctx.agentPresets` 的 roster 生成，`isDefault` 标记 DSH 默认项，`broken`
  的定义不可选（`available: false`）；
- `permissions` 调用 `permissionPresets.catalog()`，`options[].value` 是切换时使用的值，
  `defaultPreset` 是 DSH 对后续会话的默认；`custom` 只作为当前值展示，不能选择；
- `models` 调用 `modelController.catalog()`，保留 DSH 的默认模型、reasoning effort 和
  分组信息；服务不可用或读取失败时对应 `available` 为 `false`，不会臆造选项。

### `POST /v1/sessions`

请求示例：

```json
{
  "workspaceId": "ws-mobile",
  "agentPreset": "standard",
  "model": { "provider": "deepseek", "model": "deepseek-flash", "reasoningEffort": "high" },
  "permission": "workspace-write"
}
```

- `workspaceId` 省略时使用网关的默认移动对话工作区；所有字段先按 `/v1/options` 的当前
  目录校验，未知/损坏/已下线的预设、模型、思考强度或权限返回 400
  `sessions/preset-invalid` / `sessions/model-invalid` / `sessions/permission-invalid`；
- 调用 DSH `sessionController.create({ workspaceId, agentPreset? })`，返回 `session.id`；
- 若有 `permission`，通过 `permissionPresets.setPreset({ sessionId, preset })` 写入新建
  会话；若有 `model`，通过 `sessionController.selectModel({ sessionId, ...selection })`
  写入（model 选择遵守 DSH 官方 API，会在后台更新 DSH 默认模型）；
- 选项应用失败时尝试删除刚创建的空会话并返回 400 `sessions/options-failed`；DSH 服务
  缺失时返回相应的 503 错误；
- 成功返回 `{ "ok": true, "session": { ... } }`。响应中带 `preset`，以及已应用的
  `model`、`permission`；未指定的字段由 DSH 默认值决定。

### `POST /v1/sessions/:id/model`

请求为 `{ "provider": "...", "model": "...", "reasoningEffort": "..." }`（effort 可省略）。
仅允许对当前可见的非归档会话调用；委托 DSH `sessionController.selectModel()`，返回
`{ "ok": true, "sessionId": "...", "model": { ... } }`。模型不可用时返回 400
`sessions/model-invalid`，DSH 不支持时返回 503 `sessions/models-unavailable`。

### `POST /v1/sessions/:id/permission`

请求 `{ "preset": "read-only" }`；值必须来自当前权限目录。委托 DSH
`permissionPresets.setPreset()`，返回 `{ "ok": true, "sessionId": "...", "permission": "..." }`。
若会话尚未物化（进程中没有 live Session），网关会先通过 `agents.resolveAgent()` 使其
可用再重试；仍无法切换时返回 409 `sessions/permission-not-live`，要求在 App 先打开对话。
未知值返回 400 `sessions/permission-invalid`；服务不可用返回 503
`sessions/permissions-unavailable`。危险预设的二次确认由 App 执行，网关不把确认状态
保存在服务器上。

### `POST /v1/sessions/actions`

批量置顶/取消置顶或归档/取消归档。请求：

```json
{ "action": "pin", "sessionIds": ["session-a", "session-b"] }
```

- `action` 只能是 `pin`、`unpin`、`archive`、`unarchive`；`sessionIds` 为非空字符串数组，
  网关去重，最多 500 个。
- 动作委托 DSH `workspaceRegistry` 的 `pinSession`、`unpinSession`、`archiveSession`、
  `unarchiveSession`；不修改模型、工具、权限或工作区归属。
- 已归档的会话不能置顶（409 `sessions/archived`）；进行中的会话不能归档
  （409 `workspace/session-active`，不会强制停止运行）；置顶/归档目标不存在或不可见时
  返回 404 `sessions/not-found`。
- 已处于目标状态的 id 视为成功且不重复调用；成功响应按 DSH 当前权威集合返回：

```json
{
  "ok": true,
  "action": "pin",
  "processedSessionIds": ["session-a", "session-b"],
  "archivedSessionIds": [],
  "pinnedSessionIds": ["session-a", "session-b"]
}
```

- 多 id 按顺序执行，不是跨 id 事务；中途调用失败时返回错误，客户端应重新读取
  `/v1/bootstrap` 同步权威状态。`workspaceRegistry` 缺少对应方法时返回 503
  `sessions/actions-unavailable`。

### `POST /v1/sessions/:id/rename`

请求：`{ "title": "新的会话标题" }`；标题去掉首尾空白后不能为空。调用 DSH
`sessionController.rename()`，所以手机与电脑端使用同一标题投影；成功返回实际接受的
标题：`{ "ok": true, "sessionId": "...", "title": "..." }`。空标题返回 400
`sessions/title-required`，不可见/不存在的会话返回 404 `sessions/not-found`。

### `POST /v1/sessions/:id/delete`

永久删除一个会话，请求体为空或 `{}`。调用
`workspaceRegistry.deleteSession(sessionId)`：DSH 0.4 起这是核心能力；安装了
Archive Manager 1.12.2+ 时由其兼容 overlay 接管清理。它清理由 DSH 管理的直播会话、
子代理、投影缓存、转录与归档/置顶记账，并通知 DSH 移除该会话；不是只从手机侧隐藏。
成功返回 `{ "ok": true, "deleted": true, "sessionId": "..." }`。

- 运行中的会话返回 409 `workspace/session-active`，不强制停止生成；
- 当前 DSH 缺少 `deleteSession` 时返回 503 `sessions/delete-unavailable`，不会自行删除文件；
- 目标不可见/不存在返回 404 `sessions/not-found`。

### 工作区管理

所有工作区动作都直接委托 DSH 注册表；成功响应均含 `ok: true`。`id` 不存在时返回 404
`workspace/not-found`。默认的“移动对话”工作区可编辑名称与追加/移除附加文件夹，但归档
与删除返回 409 `workspace/default-protected`，其环境主文件夹也固定；保护 App 的新对话
默认落点。

#### `GET /v1/fs/directories`

供 App 的文件夹浏览器选择工作区目录。查询参数 `path` 是电脑上的绝对目录路径；省略或为空
时打开用户主目录。响应示例：

```json
{
  "ok": true,
  "path": "C:\\Users\\me",
  "parent": "C:\\Users",
  "roots": [
    { "kind": "home", "name": "me", "path": "C:\\Users\\me" },
    { "kind": "drive", "name": "C:", "path": "C:\\" }
  ],
  "entries": [{ "name": "projects", "path": "C:\\Users\\me\\projects" }],
  "total": 1,
  "truncated": false
}
```

- 需要设备令牌；只返回目录（`dirent.isDirectory()`），不返回文件、文件大小或内容，也不提供
  创建、重命名、删除功能；
- 仅接受绝对路径并解析为物理目录（`realpath`）；相对路径返回 400
  `filesystem/path-invalid`；不存在、无权限或不是目录返回 400
  `filesystem/directory-unavailable`；
- 按名称不区分大小写排序，最多返回 500 项，超过时 `truncated: true`、`total` 仍为完整
  数量；`roots` 为 Home 与 Windows 可用盘符（POSIX 为 `/`）。

#### `POST /v1/workspaces`

添加一个电脑上的目录为 DSH 工作区。请求：

```json
{ "path": "C:\\Users\\me\\projects\\notes", "title": "笔记" }
```

- `path` 是电脑上已存在的目录绝对路径（Gateway 不创建目录、不直接写文件系统）；去掉
  首尾空白后为空返回 400 `workspaces/path-required`；
- `title` 可省略或为空；省略/空白时由 DSH `workspaceRegistry.create()` 取目录最后一段，
  非空时调用 `create(path, title)`；若该默认环境目录已有工作区，DSH 返回已有工作区，
  网关响应 `created: false`，不会重复创建或改标题；
- 无效/不可访问目录返回 400 `workspaces/create-failed`；DSH 缺少 create 能力返回 503
  `workspaces/create-unavailable`。

成功返回 `{ "ok": true, "created": true, "workspaceId": "...", "title": "...", "path": "..." }`。
该工作区由 DSH 注册，所以电脑 DSH 与 App 下一次刷新都会出现它。App 在添加表单里既允许
手工输入绝对路径，也可通过上面的目录接口浏览电脑文件夹后回填路径。

#### `POST /v1/workspaces/:id/edit`

同时更新名称和默认环境的有序目录资源。请求：

```json
{
  "title": "项目笔记",
  "paths": ["C:\\Users\\me\\projects\\notes", "C:\\Users\\me\\docs"]
}
```

- `title` 去掉首尾空白后为空返回 400 `workspaces/title-required`；
- `paths` 省略时保留现有目录（用于只改标题）；提供时必须为 1–64 个绝对目录路径、去重，
  空数组返回 400 `workspaces/paths-required`，重复返回 `workspaces/paths-duplicate`，
  非法/不存在/不是目录返回 `workspaces/paths-invalid`；
- **第一个目录是主文件夹**。默认移动对话工作区的主文件夹必须保持原值，否则返回 409
  `workspace/default-primary-protected`；其他工作区可将任意目录移到首位；
- 通过 `environments.setResources(id, [{ kind: "dir", path }, ...])` 写入目录列表，再用
  `setTitle` 更新名称；标题更新失败时尝试回滚目录列表。DSH 缺少环境写能力时返回 503
  `workspaces/paths-unavailable`；
- 成功返回 `{ "ok": true, "workspaceId": "...", "title": "...", "path": "...", "paths": ["...", "..."] }`。

#### `POST /v1/workspaces/:id/rename`

请求：`{ "title": "新的工作区标题" }`。标题去掉首尾空白后不能为空；调用工作区实体的
`setTitle()` 并返回 `{ "ok": true, "workspaceId": "...", "title": "..." }`。同名视为
no-op。DSH 0.4 起工作区可以同名（`workspace/name-conflict` 已移除），调用方必须始终
用 `workspaceId` 指定工作区。

#### `POST /v1/workspaces/:id/archive-all-sessions`

原子归档该工作区中所有未归档会话，调用 DSH `workspaceRegistry.archiveAllSessions()`；
工作区及其归属保留，已归档会话和置顶集合按 DSH 规则更新。有任一成员正在运行时
整次操作不写入并返回 409 `workspace/sessions-active`。成功返回：

```json
{
  "ok": true,
  "workspaceId": "...",
  "newlyArchivedSessionIds": ["session-..."],
  "archivedSessionIds": ["session-..."]
}
```

#### `POST /v1/workspaces/:id/archive`

把整个工作区隐藏（不是删除会话）：要求 Archive Manager overlay 的
`archiveWorkspace({ workspaceId })`，成功后该工作区及其会话从 `/v1/workspaces` 与
`/v1/bootstrap` 消失；目录、会话与归属保留，可在电脑端 DSH 的归档管理器中恢复。
工作区内有运行中的会话时返回 409 `workspace/sessions-active`（与归档全部会话一致）。
缺少插件能力时返回 503 `workspaces/archive-unavailable`。成功返回
`{ "ok": true, "workspaceId": "...", "archived": true }`。

#### `POST /v1/workspaces/:id/delete`

调用 DSH 核心 `workspaceRegistry.delete(workspaceId)` 移除工作区注册关系。目录与日志
保留；其会话变成未分组（后续 `bootstrap.sessions` 中 `workspaceId` 为 `""`）。
工作区内有运行中的会话时返回 409 `workspace/sessions-active`，不写入。成功返回：

```json
{ "ok": true, "workspaceId": "...", "deleted": true, "ungroupedSessionIds": ["session-..."] }
```

### `POST /v1/sessions/:id/prompts`

```json
{
  "requestId": "req-...",
  "text": "请讲解这道题",
  "images": [
    { "mediaType": "image/png", "data": "<base64>", "name": "题目.png" }
  ],
  "mode": "queue"
}
```

- `text` 与 `images` 至少一项非空；最多 8 张图片，类型支持 png/jpeg/webp/gif。
- `requestId` 用于把 App 的本地乐观消息与 DSH 持久化消息关联。
- `mode` 可选 `queue`（默认）或 `steer`：`queue` 在当前回答结束后发送，`steer` 把消息加入
  当前回答、在当前步骤结束后处理；其他值按 `queue` 处理。
- 已归档会话只读；网关在送入 DSH 前返回 409 `sessions/archived-readonly`，需先取消归档。
- 响应：`{ "ok": true, "accepted": true, "requestId": "req-...", "mode": "queue" }`。

### `POST /v1/sessions/:id/cancel`

请求体为空或 `{}`；调用 DSH 取消正在运行的一轮。响应包含 `accepted: true`。

### `POST /v1/device/revoke`

需要当前设备令牌；无请求体或 `{}`。撤销调用方自己的设备令牌并使其立即失效
（之后 `GET /v1/bootstrap` 返回 401）。App 的“断开并重新配对”会先调用该接口，
再清除本地服务器地址与令牌。响应：`{ "ok": true, "revoked": true }`。

### `GET /v1/devices`

需要任意已配对设备令牌。返回当前设备 id 和已配对设备列表（只含 id、名称、平台、
平台版本、创建时间、最近在线时间，绝不返回 token 或 token 摘要）：
`{ "ok": true, "currentDeviceId": "...", "devices": [...] }`。

### `POST /v1/devices/revoke`

需要当前设备令牌，请求体 `{ "id": "目标设备 id" }`。用于“多设备管理”中移除其他
设备；目标为当前设备时返回 400（当前设备应调用 `/v1/device/revoke`），目标不存在
返回 404。移除后目标令牌立即失效。App 会在执行前显示确认弹层。

### `GET /v1/preferences`

读取 DSH Host 的共享语言与外观偏好，只返回两个允许字段的标量值、revision 和
是否已有用户覆盖；不会返回其他设置、配置树或凭据。namespace 缺失时可用性为 false。

```json
{
  "ok": true,
  "settings": {
    "language": { "available": true, "value": "zh", "revision": 6, "hasUserValue": true },
    "appearance": { "available": true, "value": "dark", "revision": 4, "hasUserValue": true }
  }
}
```

- `language.value = null` 表示没有显式 `locale.preference`，客户端跟随自身系统语言；
- `appearance.value` 为 `system | light | dark`；
- `hasUserValue` 用于 v0.1 → v0.2 一次性迁移时判断 DSH 是否已被用户明确设置。

### `PATCH /v1/preferences`

修改一项 DSH 偏好。**每次请求只能包含 `language` 或 `appearance` 其中之一**，
防止跨 namespace 部分写入；另一项通过下一次请求修改。

```json
{ "language": "en", "expectedRevision": { "language": 6 } }
```

- `language` 接受 `null` 或 `zh / en / ja / es / fr / de / ru / pt`；`null` 会清除显式
  `locale.preference`，回到跟随客户端。
- `appearance` 接受 `system / light / dark`，写入 `ui-theme.preference`。
- 带 `expectedRevision` 时，网关先校验 revision；不匹配返回 HTTP 409 和最新快照，
  不覆盖其他客户端刚刚完成的修改。
- namespace 未挂载或 Host 没有 `settings` 服务时返回 HTTP 503 `preferences/unavailable`。
- 网关只调用 DSH Host `settings` 服务的 `describe / update / mutate`，并将写入放在
  该服务要求的 HMR 串行事务上下文之外；不直接编辑 DSH 配置或设置文件。

### `GET /v1/model-settings`

模型设置页的只读快照。需要设备令牌。返回可配置提供商的归一化视图、凭据**状态**
（`configured / writable / source / masked`，绝不包含完整密钥）、模型目录、协议与
推理等级枚举、重试默认值、辅助模型设置，以及 `channel`：网关模型加密通道的
`algorithm`、`publicKeySpki`（X.509 SPKI DER 的 Base64）与 `fingerprint`
（SPKI 的 SHA-256 十六进制）。

```json
{
  "ok": true,
  "writable": true,
  "channel": {
    "algorithm": "RSA-OAEP-SHA256+AES-256-GCM",
    "publicKeySpki": "MIIBIjANBgkq…",
    "fingerprint": "24df368f…"
  },
  "providers": [
    {
      "provider": "opencode-go",
      "displayName": "opencode-go",
      "adapter": "pi-ai",
      "configured": true,
      "removable": true,
      "editable": true,
      "credential": { "configured": true, "writable": true, "source": "file", "masked": "oc_sk…" },
      "models": [{ "id": "m-one", "name": "M One", "input": ["text", "image"] }],
      "revision": 3
    }
  ],
  "availableProviders": [],
  "auxiliary": { "available": true, "value": "automatic", "revision": 0, "slots": [] },
  "catalog": { "available": true, "default": {}, "groups": [], "failures": [] },
  "revisions": { "llm-pi-ai": 3, "auxiliary-model": 0 },
  "protocols": ["openai-completions", "openai-responses", "anthropic-messages", "google-generative-ai"],
  "reasoningLevels": ["off", "minimal", "low", "medium", "high", "xhigh", "max"],
  "retryableCodes": ["RATE_LIMIT", "TIMEOUT"],
  "retryDefaults": { "maxRetries": 5, "backoff": { "initialDelayMs": 500, "maxDelayMs": 10000, "jitterRatio": 0.1 } }
}
```

### `GET /v1/model-settings/channel`

签发一次性的写入挑战（15 分钟有效，绑定当前设备令牌，单次使用）。响应在
`channel` 字段基础上多一个 `challenge`。每个写请求都必须携带新的挑战。

### `POST /v1/model-settings/apply`

接受一个密封信封 `{ "envelope": { "algorithm", "wrappedKey", "iv", "ciphertext" } }`。
信封 = RSA-2048 OAEP-SHA256 包裹的随机 32 字节 AES 密钥 + AES-256-GCM 加密的 JSON
载荷（认证标签附在密文末尾 16 字节，AAD 为固定协议串
`dsh-harmony-assistant:model-settings:v1`）。载荷字段：`v: 1`、`challenge` 与下列
动作之一：

| 动作 | 字段 | 说明 |
|---|---|---|
| `credential.set` | `provider`, `value`, `expectedRevision` | 只写凭据；必要时先记下 `apiKeyEnv`。写入后只返回脱敏预览。 |
| `credential.unset` | `provider`, `expectedRevision` | 删除该提供商的凭据引用。 |
| `provider.save` | `provider`, `mode: update\|add`, `custom?`, `profile`, `expectedRevision` | 保存端点、模型、重试、自定义协议/名称。 |
| `provider.remove` | `provider`, `expectedRevision` | 仅移除用户层提供商行。 |
| `auxiliary.save` | `model: "automatic" \| { provider, model, reasoningEffort? }`, `expectedRevision` | 保存辅助模型选择。 |

成功时返回与 `GET /v1/model-settings` 相同的最新快照。挑战未知、过期或重放返回
HTTP 409 `model-settings/challenge-stale`；设备不匹配返回 403；信封格式、认证失败
返回 400；revision 冲突返回 409 `model-settings/conflict`；只读部署返回 503。
网关不记录、不回显密钥，也不把密钥写入日志、状态文件或 App。

### `POST /v1/model-settings/discover`

同样使用密封信封，动作为 `models.discover`，可选 `provider / baseURL / api / apiKey`。
调用 DSH `llm.discoverModels` 查询端点公布的模型，返回 `models` 候选列表；失败返回
400 `model-settings/discovery-failed`。该接口不写设置，也不保存临时密钥。

### `GET /v1/plugins`

需设备令牌。读取 DSH `pluginManager.listBundles()`，返回：

```json
{
  "ok": true,
  "bundles": [
    {
      "name": "dsh-obsidian",
      "experimental": false,
      "title": "dsh-obsidian",
      "description": "...",
      "version": "1.0.0",
      "enabled": true,
      "official": false,
      "installed": true,
      "removable": true,
      "availability": "profile",
      "readOnlyReason": "",
      "rowCount": 1
    }
  ],
  "builtin": [
    { "id": "subagent", "titleZh": "子智能体", "titleEn": "Subagents" }
  ]
}
```

`experimental` 依据 DSH 的 `EXPERIMENTAL_BUNDLES` 得出；列表会过滤 DSH `HIDDEN_BUNDLES`
中的内置隐藏包（如 `@deepseek-ai/dsh-base`、`@deepseek-ai/dsh-web-app`），并过滤
`listedByDefault === false` 且未启用、未安装的可选包；只列出官方、已安装或带错误的包。
两者均运行时读取 DSH 安装包，失败时回退到与 DSH 0.4.0-rc.2 一致的镜像集合。
`builtin` 是 DSH 插件页“内置”组的只读镜像（来自客户端 `plugins.item` slot，主机插件管理器
无法枚举）。只返回白名单字段；`source` 路径、`rows` 内部的 entryId、`installTarget`、
`error.diagnostic` 等不返回。DSH 不支持插件管理时返回 503 `plugins/unavailable`，读取失败
返回 502 同码。

### `POST /v1/plugins/bundle`

请求 `{ "name": "<bundle 包名>", "enabled": true | false }`。只调用
`pluginManager.setBundleEnabled(name, enabled)` 启停 bundle；不提供安装、移除、更新、版本豁免
或配置编辑接口。成功返回：

```json
{
  "ok": true,
  "result": {
    "changed": true,
    "application": "applied | restart-required | overridden | failed | cancelled",
    "stage": "enable",
    "target": "dsh-obsidian",
    "enabled": true,
    "restartReason": "",
    "warnings": [],
    "error": null
  }
}
```

不返回 DSH 的包管理器输出、日志路径。缺少 `name` 或 `enabled` 非布尔返回 400
`plugins/invalid`；调用失败返回 502 `plugins/failed`。

### `GET /v1/speech/catalog`

需设备令牌。读取 DSH `speechController.catalog()`，返回可用识别提供商与当前选择：

```json
{
  "ok": true,
  "providers": [
    {
      "id": "sensevoice",
      "name": "SenseVoice",
      "location": "host-local",
      "languages": ["zh"],
      "preparation": { "phase": "ready", "message": "", "reason": "" }
    }
  ],
  "selection": { "mode": "auto", "providerId": "sensevoice", "language": "zh" },
  "maxAudioBytes": 4096,
  "maxDurationSeconds": 30
}
```

不返回提供商的下载地址列表或本地资源路径。DSH 未提供语音服务时返回 503 `speech/unavailable`。

### `POST /v1/speech/transcribe`

需设备令牌。请求 `{ "audioBase64": "<canonical WAV>", "providerId"?: "...", "language"?: "zh" }`。
调用 DSH `speechController.transcribe(request, signal)`，返回最终转写文本，不向会话写入事件：

```json
{ "ok": true, "transcript": { "text": "你好 world", "audioSeconds": 1.5, "inferenceSeconds": 0.2 } }
```

缺少音频数据返回 400 `speech/invalid`；识别失败返回 502 `speech/failed`（不回传模型/本地错误细节）。

### `GET /v1/approvals`

需设备令牌。列出网关当前持有的待审批请求（按创建时间排序）：

```json
{
  "ok": true,
  "approvals": [
    {
      "id": "5f1f6c1e-2b8a-4c2f-9d1a-2c9d2f3a4b5c",
      "sessionId": "session-...",
      "toolName": "pwsh",
      "callId": "call-...",
      "reason": "escalate sandbox ...",
      "createdAt": 1798568132017
    }
  ]
}
```

网关在启动时注册 DSH `approval/request` 应答器，同时把请求交给后续应答器（电脑端）。
手机与电脑任一方先给出决定即生效；等待期间请求被取消时按 `cancelled` 收尾，网关停止时
所有挂起项也按 `cancelled` 收尾。会话流不再为 `approval/asked` 生成“等待确认”提示；
`approval/decided` 仍生成不区分处理端的“审批已处理：已允许 / 已拒绝 / 已取消 / 不可用”提示。

### `POST /v1/approvals/:id`

需设备令牌。请求 `{ "outcome": "allowed-once" | "rejected" }`，把决定回传给 DSH：

```json
{ "ok": true, "id": "5f1f6c1e-2b8a-4c2f-9d1a-2c9d2f3a4b5c", "outcome": "allowed-once" }
```

`outcome` 不是这两个值返回 400 `approvals/invalid`；请求不存在或已被处理返回
404 `approvals/not-found`。网关不缓存已处理记录，也不会自动批准。

## 3. 会话流 `GET /v1/sessions/:id/stream`

响应是长连接 `application/x-ndjson; charset=utf-8`，每行一个 JSON 帧；空行是保活心跳。
服务端每 15 秒最多写一个换行。连接断开后重新 GET 会先从快照重建时间线，再继续增量。

### `snapshot`

```json
{
  "type": "snapshot",
  "protocol": 1,
  "session": { "id": "session-...", "title": "标题", "workspaceId": "ws-mobile", "preset": "..." },
  "cursor": 21,
  "running": false,
  "items": []
}
```

`items` 为按发生顺序排列的归一化条目，`cursor` 是 DSH 会话事件序号高水位。

时间线条目种类：

- `user`：`{ id, kind:"user", messageId, requestId?, time, text, images:[{attachmentId,mediaType,width,height,bytes,name?}] }`
- `assistant`：`{ id, kind:"assistant", messageId, time, text }`
- `tool`：`{ id:"tool:<callId>", kind:"tool", callId, name, arguments, status:"running"|"done"|"error", output?, time, updatedAt }`
- `notice`：`{ id, kind:"notice", level:"info"|"warning"|"error", text, time }`

只有 `source.kind === "user"` 的消息进入用户时间线；DSH 注入的运行时提示、系统提示不会
显示在手机对话中。助手消息只取可见 `text` 块；`reasoning` 用于实时流气泡，不沉淀进历史。

### `item`

```json
{ "type": "item", "seq": 26, "item": { "id": "tool:call_...", "kind": "tool", "name": "zotero_search", "status": "running", ... } }
```

用 `item.id` 在时间线中插入或替换。例如工具完成时同一 `tool:<callId>` 从 `running`
更新为 `done/error`；会话标题更新则通过 `title` 帧。

### `delta`

```json
{ "type": "delta", "attemptId": "attempt-...", "channel": "text", "index": 0, "text": "解题思路" }
```

`channel` 为 `text` 或 `reasoning`。App 将同一次尝试的 delta 累加到当前实时气泡。
只转发 text/reasoning，不转发模型原始工具参数增量；工具调用由持久化 `item` 卡片展示。

### 控制帧

- `{ "type": "live-reset", "attemptId": "..." }`：新尝试开始，清空当前实时气泡；
- `{ "type": "live-clear", "attemptId": "...", "reason": "committed" }`：
  尝试结束/最终消息已落盘，清空实时气泡；最终文本由 `item` 帧补上；
- `{ "type": "status", "running": true|false, "cursor": 21 }`：会话运行状态；
- `{ "type": "title", "title": "新标题" }`：DSH 标题投影更新；
- `{ "type": "error", "code": "gateway/stream-failed", "message": "..." }`：流内错误。

## 4. 错误码（常用）

| HTTP | code | 含义 |
|---|---|---|
| 400 | `gateway/bad-json` / `gateway/bad-path` / `gateway/empty-prompt` / `gateway/bad-image` | 请求不合法 |
| 403 | `gateway/csrf` | 本机管理页拒绝跨源 POST |
| 401 | `gateway/unauthorized` | 缺少或无效设备令牌 |
| 403 | `gateway/pair-denied` / `gateway/local-only` | 配对码错 / 非回环访问管理页 |
| 404 | `gateway/not-found` / `workspace/not-found` | 路由或工作区不存在 |
| 400 | `sessions/action-invalid` / `sessions/ids-required` / `sessions/id-invalid` / `sessions/ids-limit` | 会话批量操作参数不合法 |
| 404 | `sessions/not-found` | 置顶/归档目标会话不存在或不可见 |
| 409 | `sessions/archived` / `sessions/archived-readonly` / `workspace/session-active` | 已归档会话不能置顶或继续发送；进行中会话不能归档 |
| 503 | `sessions/actions-unavailable` | `workspaceRegistry` 不支持对应动作 |
| 400 | `sessions/title-required` / `workspaces/title-required` / `session/title-invalid` | 会话或工作区标题为空/无效 |
| 404 | `sessions/not-found` / `workspace/not-found` | 管理目标不存在或不可见 |
| 409 | `workspace/default-protected` | 默认工作区受保护 |
| 409 | `workspace/session-active` / `workspace/sessions-active` | 运行中的会话阻止删除或归档 |
| 503 | `sessions/delete-unavailable` | 当前 DSH 不支持 `deleteSession` |
| 503 | `workspaces/archive-unavailable` | 未启用 Archive Manager overlay |
| 503 | `workspaces/archive-all-unavailable` | 当前 DSH 注册表不支持归档全部会话 |
| 400 | `workspaces/path-required` / `workspaces/create-failed` | 添加工作区缺少路径，或目录不存在/不可访问 |
| 503 | `workspaces/create-unavailable` / `workspaces/archive-state-unavailable` | DSH 不支持创建 / 无法读取归档工作区状态（失败关闭） |
| 400 | `filesystem/path-invalid` / `filesystem/directory-unavailable` | 文件夹浏览只接受可打开的绝对目录 |
| 400 | `workspaces/paths-required` / `workspaces/paths-limit` / `workspaces/paths-duplicate` / `workspaces/paths-invalid` | 工作区文件夹列表为空、超过 64 个、重复或目录无效 |
| 409 | `workspace/default-primary-protected` | 默认移动对话工作区的主文件夹不能更改 |
| 503 | `workspaces/paths-unavailable` | DSH 没有环境目录写能力 |
| 400 | `sessions/preset-invalid` / `sessions/model-invalid` / `sessions/permission-invalid` | 新对话或会话切换使用了不在当前 DSH 目录中的选项 |
| 503 | `sessions/presets-unavailable` / `sessions/models-unavailable` / `sessions/permissions-unavailable` | 当前 DSH 未提供对应服务 |
| 409 | `sessions/permission-not-live` | 会话未在 DSH 进程中物化，需先打开对话 |
| 400 | `sessions/options-failed` | 新对话已创建但应用模型/权限失败（已尝试清理空会话） |
| 413 | `gateway/body-too-large` | 请求体超过 64 MiB |
| 429 | `gateway/rate-limited` | 配对失败次数过多 |
| 400 | `preferences/bad-*` / `preferences/one-field` / `preferences/unknown-field` | 偏好请求不合法 |
| 409 | `preferences/conflict` | DSH 偏好 revision 已变化，响应 `settings` 带最新值 |
| 503 | `preferences/unavailable` | 当前 DSH 未提供对应共享设置 |
| 400 | `approvals/invalid` | 审批结果不是 `allowed-once` 或 `rejected` |
| 404 | `approvals/not-found` | 待审批请求不存在或已处理 |
| 500 | `gateway/internal` 等 | 未分类内部错误 |

## 5. 兼容性承诺

- 路径前缀 `/v1/` 和上述字段名为协议 v1 的公开面；
- 新事件/新条目字段只做增量添加，App 必须忽略不认识的字段和帧类型；
- 网关不认识的新插件事件被跳过，不会中断会话流；
- `/v1/sessions/actions` 是 protocol 1 的新增路由；旧网关没有该路由时 App 只提示操作失败
  并重新同步会话，原有打开、发送和流式路径不受影响；
- v0.3.0-alpha.1 新增会话重命名/删除与工作区重命名/归档/删除路由；旧网关返回 404 时
  App 显示错误并保持原状，不影响既有会话流与偏好路径；
- v0.3.0-alpha.2 起网关要求 DSH `^0.4.0-rc.1`：使用工作区默认环境目录与按 id 的会话
  记账；工作区标题允许重复。原有路由与响应字段保持兼容，旧 DSH 0.3 需要继续使用
  网关 `0.3.0-alpha.1`。v0.4.0-alpha.1 增加 `POST /v1/workspaces`（采用 `workspaceRegistry.create`）
  与工作区文件夹展开/缩进 UI；旧网关没有该路由时 App 只提示操作失败，不影响既有会话。
- v0.5.0-alpha.1 增量增加 `GET /v1/fs/directories`、`GET /v1/options`、
  `POST /v1/workspaces/:id/edit`、`POST /v1/sessions/:id/model`、
  `POST /v1/sessions/:id/permission`，并在 `sessions` 行中追加 `model` / `permission` /
  `preset` 可选字段、在 `workspaces` 行中追加 `paths`。旧网关缺省这些字段或返回 404 时
  App 以默认值/错误提示降级，既有流与发送路径不变；`POST /v1/sessions` 保持旧请求兼容。
- `sessions[].workspaceId == ""` 是 v0.3.0-alpha.1 的未分组会话表示；旧客户端可忽略该
  新状态，不认识的字段仍按既有兼容承诺忽略；
- 协议版本不匹配时 App 应当提示升级，而不是继续发送不理解的请求（当前首版 UI 假定 v1）。
