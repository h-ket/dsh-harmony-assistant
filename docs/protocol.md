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
{ "ok": true, "service": "dsh-harmony-assistant-gateway", "protocol": 1, "version": "0.4.0-alpha.1" }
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
  "server": { "name": "DSH", "version": "0.4.0-alpha.1" },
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
  "gateway": { "version": "0.4.0-alpha.1", "startedAt": 0 },
  "device": { "id": "...", "name": "MatePad" },
  "defaultWorkspaceId": "ws-mobile",
  "workspaces": [
    { "id": "ws-mobile", "title": "移动对话", "path": "C:\\...\\DSH\\mobile-chat", "isDefault": true, "sessionIds": ["..."] },
    { "id": "ws-child", "title": "子目录", "path": "C:\\...\\DSH\\mobile-chat\\notes", "parentId": "ws-mobile", "sessionIds": [] }
  ],
  "sessions": [
    { "id": "session-...", "title": "标题", "workspaceId": "ws-mobile", "running": false, "updatedAt": 0 }
  ],
  "archivedSessionIds": ["session-old"],
  "pinnedSessionIds": []
}
```

`workspaces[].path` 在 DSH 0.4 中读取自工作区默认环境的主目录（`workspaceRegistry.environments.mainDirectory(workspace.defaultEnvironmentId)`），
而不是旧版的 `Workspace.path`。会话是否属于工作区只看 `workspace.sessionIds` 的记账，
不再按会话的 `cwd` 推断；没有记账的会话显示为未分组。工作区凭据以 `workspaceId` 为准，
DSH 0.4 起不同工作区允许同名。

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

归档工作区的过滤读取自可选 `@michengai/dsh-archive-manager` overlay 的
`archivedWorkspacesReadOnly()`；未安装该插件时按“没有归档工作区”处理。工作区删除仍由
DSH 核心 `workspaceRegistry.delete` 完成（见下文）。

`GET /v1/sessions` 同样返回 `sessions`、`archivedSessionIds` 和 `pinnedSessionIds`（支持
现有 `workspaceId` 查询参数）。

### `POST /v1/sessions`

请求：`{ "workspaceId": "ws-mobile" }`（省略则使用默认移动工作区）。
调用 DSH `sessionController.create()`，返回 `{ "ok": true, "session": { ... } }`。
不再传 `agentPreset`，由 DSH 使用自己的默认预设。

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
`workspace/not-found`。默认的“移动对话”工作区可重命名，但归档与删除返回 409
`workspace/default-protected`，保护 App 的新对话默认落点。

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
该工作区由 DSH 注册，所以电脑 DSH 与 App 下一次刷新都会出现它。App 目前只提供手工输入
电脑绝对路径，不调用远程目录选择器。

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
- 已归档会话只读；网关在送入 DSH 前返回 409 `sessions/archived-readonly`，需先取消归档。
- 响应：`{ "ok": true, "accepted": true, "requestId": "req-..." }`。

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
| 400 | `gateway/bad-json` / `gateway/empty-prompt` / `gateway/bad-image` | 请求不合法 |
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
| 413 | `gateway/body-too-large` | 请求体超过 64 MiB |
| 429 | `gateway/rate-limited` | 配对失败次数过多 |
| 400 | `preferences/bad-*` / `preferences/one-field` / `preferences/unknown-field` | 偏好请求不合法 |
| 409 | `preferences/conflict` | DSH 偏好 revision 已变化，响应 `settings` 带最新值 |
| 503 | `preferences/unavailable` | 当前 DSH 未提供对应共享设置 |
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
- `sessions[].workspaceId == ""` 是 v0.3.0-alpha.1 的未分组会话表示；旧客户端可忽略该
  新状态，不认识的字段仍按既有兼容承诺忽略；
- 协议版本不匹配时 App 应当提示升级，而不是继续发送不理解的请求（当前首版 UI 假定 v1）。
