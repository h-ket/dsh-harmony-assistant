# DSH Harmony Assistant 网关

这是一个运行在电脑 DSH 进程内的 Host 插件，为鸿蒙手机和平板上的
`dsh-harmony-assistant` App 提供局域网窄接口。

## 能力

- 一次性配对码换取设备令牌，令牌只以 SHA-256 摘要保存在电脑上；
- 列出 DSH 工作区，并可为指定工作区新建会话；
- 按电脑上已存在的目录添加 DSH 工作区（`POST /v1/workspaces` → `workspaceRegistry.create`，
  可选标题，标题留空时由 DSH 取目录名；重复目录返回已有工作区）；
- 为工作区选择提供只读文件夹浏览（`GET /v1/fs/directories`）：只返回绝对目录路径与
  子文件夹名，不读取文件内容；`POST /v1/workspaces/:id/edit` 可同时更新名称与有序目录
  列表，默认移动工作区的主文件夹固定；
- 读取 DSH 的 Agent 预设、权限预设与模型目录（`GET /v1/options`）；新建会话可指定
  工作区、预设、模型和权限；已有会话可切换模型
  （`POST /v1/sessions/:id/model`）和权限（`POST /v1/sessions/:id/permission`）；
- 返回工作区父子关系，以及 DSH `workspaceRegistry` 中权威的归档/置顶会话 id，
  供 App 的 Workspace Tree、Filter sessions 和置顶排序使用；
- 提供白名单批量操作 `POST /v1/sessions/actions`（`pin` / `unpin` / `archive` / `unarchive`），
  仅委托 DSH `workspaceRegistry` 的对应会话方法，成功后返回最新权威归档/置顶集合；
  拒绝置顶已归档会话、拒绝归档运行中会话（不会强制停止）；
- 提供会话重命名/永久删除与工作区重命名/归档/删除等具名管理路由；不暴露任意注册表
  或方法调用。管理动作分别委托 DSH 核心与 Archive Manager overlay；
- 向已有会话发送文字和内联图片，复用电脑上 DSH 的模型、工具和会话；
- 按会话转发流式文字/思考片段、最终消息、工具进度和标题变化；
- 停止正在运行的一轮回答。
- 读取/更新 DSH 共享的语言偏好（`locale.preference`）和外观偏好
  （`ui-theme.preference`）；只通过 Host `settings` 服务、只限这两个字段，不读写其他配置。

## 默认行为

- 首版默认监听 `0.0.0.0:17890`，供同一局域网内的手机或平板连接；只需要本机访问时，
  把插件配置里的 `host` 改为 `127.0.0.1`；
- 配对页只在本机回环地址可打开：`http://127.0.0.1:17890/`；
- App 内断开连接会调用 `POST /v1/device/revoke` 撤销该设备令牌；电脑端管理页也可撤销；
- 不暴露 DSH Web UI、插件管理、终端、文件内容读取、任意文件入口或工具调用入口；
  文件夹浏览只服务于工作区目录选择，不返回文件内容，也不提供文件写删；
- 会话操作只允许上述四种动作与最多 500 个去重会话 id；无法访问对应注册表方法时明确报错，
  客户端重新读取 bootstrap 同步状态；多 id 操作不是跨会话事务；
- 不把通用设置接口透给移动端；偏好写入只允许语言和外观两个值，并校验 revision；
- 不代理模型 API Key，模型与工具都在电脑上的 DSH 中运行；
- 首个版本不包含移动端审批操作，也不含公网穿透。

## DSH 版本

- 网关 `0.6.0-alpha.2` 声明 `engines.dsh: ^0.4.0-rc.1`，在 DSH `0.4.0-rc.1` 上实测加载；
- 工作区目录读取默认环境主目录，会话归属只按 `workspace.sessionIds` 记账，工作区标题
  允许重复（DSH 0.4 语义）；
- 永久删除会话使用 DSH 0.4 核心的 `workspaceRegistry.deleteSession`（安装
  `@michengai/dsh-archive-manager` 1.12.2 时由兼容 overlay 接管清理）；归档工作区仍
  依赖 Archive Manager，未启用时返回 503；
- DSH 0.3 请继续使用网关 `0.3.0-alpha.1`，旧版本不支持此网关声明。

迁移与真实运行验证细节见 [gateway-dsh-0.4.md](gateway-dsh-0.4.md)。
