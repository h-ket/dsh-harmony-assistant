# DSH 0.4 兼容更新：网关 0.3.0-alpha.2

> 这是 DSH 0.4 升级的迁移记录；当前功能版本见 `gateway/package.json`，已包含本页全部兼容修改。

日期：2026-12-27  
运行环境：DSH `0.4.0-rc.1`（本机安装目录的 `@deepseek-ai/dsh/package.json` 与 Host
`Runtime.getVersion` 一致）；App 保持 `0.3.0-alpha.1`，不重新打包 App。

## 阻塞原因

升级到 DSH 0.4.0-rc.1 后，profile 中的本地 bundle
`dsh-harmony-assistant-gateway@0.3.0-alpha.1` 被标为 `incompatible-version`：

- `runtimeVersion`: `0.4.0-rc.1`
- `requirements.engines.dsh`: `>=0.3.0-rc.5 <0.4.0-0`

网关因此没有加载，`127.0.0.1:17890` 未监听。仅放宽版本范围不足以完成更新：DSH 0.4
还改变了工作区数据模型与标题唯一性。

## 采用的 DSH 0.4 升级指南

从安装的 `@deepseek-ai/dsh/docs/upgrade-guide/README.md` 读取从起始
`0.3.0-rc.5` 到运行 `0.4.0-rc.1` 的相邻指南，逐项对照插件用到的接口：

- **已应用 `v0.4.0-alpha.1/workspace-environment`**：`Workspace.path` / `status()` 移除，
  目录改由默认环境的 `environments.mainDirectory(workspace.defaultEnvironmentId)` 读取；
  会话成员只看 `sessionIds` 记账，不再按 `cwd` 推断；多个工作区可共享目录。
- **已应用 `v0.4.0-alpha.1/workspace-identity-by-id`**：工作区重命名不再因同名冲突拒绝
  （`workspace/name-conflict` 移除），工作区仅按 id 标识；任务/Webhook 也以 `workspaceId`
  创建会话。定时任务和 Webhook 不是本插件接口面，未改其代码。
- **已核对但无需改码**：`v0.4.0-alpha.2/workspace-session-stop-session-ids`（网关不监听
  `workspace/session-stop`，归档/删除由 registry 与 Archive Manager 处理）、
  `v0.4.0-alpha.2/agent-loop-create`、`cordis-std-timer`、`session-search-*`、
  `explicit-hostid-workspace-files`、`forge-*`、`ptc-*`、多个纯 Web UI 指南以及
  `v0.4.0-alpha.3/llm-type-map-declarations`（网关不创建 Agent/工具、不注入 timer、
  不使用 forge/PTC/LLM 类型表或 Web slot）。
- 网关仍使用 `sessionController.list/create/prompt/cancel/follow/rename` 与
  `workspaceRegistry` 的公开方法；在 DSH 0.4.0-rc.1 的 `src/commands.ts` / `src/index.ts`
  中确认这些签名没有变化。

安装的 `@michengai/dsh-archive-manager` 已为 1.12.2，其 `engines.dsh` 为
`>=0.2.2-rc.1 <0.5.0-0`，在 DSH 0.4.0-rc.1 中启用且 active；`archivedWorkspacesReadOnly`、
`archiveWorkspace`、`deleteSession` 方法签名仍与本网关一致。

## 代码变化

- `package.json`：版本 `0.3.0-alpha.1` → `0.3.0-alpha.2`；
  `engines.dsh`：`>=0.3.0-rc.5 <0.4.0-0` → `^0.4.0-rc.1`（按运行版本使用带 prerelease
  后缀的 SemVer 范围，不用版本豁免）。
- `timeline.js`：`GATEWAY_VERSION` 同步为 `0.3.0-alpha.2`。
- `gateway.js`：
  - 新增兼容读取器 `workspaceMainDirectory()`：优先
    `ctx.workspaceRegistry.environments.mainDirectory(defaultEnvironmentId)`；只有
    test double/旧快照没有环境字段时才回退到 `workspace.path`；
  - `start()` 的默认工作区标题修复与日志改用真实默认环境目录，不再访问
    `Workspace.path`；
  - `listWorkspaces()` 返回的 `path` 与 `parentId` 推导改读默认环境目录；
  - `listSessions()` 仅按 `workspace.sessionIds` 映射归属，删除 `cwd` 路径回退；
  - 工作区重命名删除同名冲突检查，保留空标题 400 与未知工作区 404；
  - 永久删除会话仍通过 `workspaceRegistry.deleteSession`：DSH 0.4 核心已有该能力；
    安装了 Archive Manager 时由兼容 overlay 接管清理。归档工作区仍使用 Archive Manager。
- 测试：
  - fake registry 增加 `environments.mainDirectory`，默认工作区仍保留兼容路径字段；
  - 工作区树测试改用 `defaultEnvironmentId` 验证环境目录输出与父子关系；
  - 新增“会话只按工作区记账归属、即使 cwd 在工作区目录也不自动归属”的回归；
  - 重命名测试改为同名工作区可保存，空标题/未知目标仍拒绝；
  - 总计 **29 passed / 0 failed**。
- 文档：`docs/protocol.md`（版本、环境目录、归属与同名语义）、`README.md`、
  `docs/architecture.md`、`docs/development.md` 与本插件 `docs/DETAIL.md` 同步更新。

## 运行验证（真实 DSH 0.4.0-rc.1）

1. 修改 manifest 后通过 `plugin_manager set_bundle` 禁用再启用本地 bundle
   `dsh-harmony-assistant-gateway`；`list_plugins` 中
   `include:harmony-assistant-gateway` 为 `enabled: true`、`fiberPhase: active`。
2. `GET http://127.0.0.1:17890/v1/health` 返回
   `version: 0.3.0-alpha.2`；网关日志记录重新监听，无错误。
3. 临时配对一台本地验证设备（验证后立即 self-revoke，不保存 token）：
   - `GET /v1/bootstrap` 成功：3 个工作区、29 个可见会话（数量随本机会话状态变化），
     所有工作区 `path` 非空，默认工作区存在且路径指向 `mobile-chat`；
   - 在默认工作区 `POST /v1/sessions` 创建临时会话，`workspaceId` 与默认工作区一致；
   - `POST .../prompts` 被接受，轮询到真实回答完成且标题投影出现；
   - `POST .../delete` 删除成功，随后 bootstrap 中该会话消失；
   - `POST /v1/workspaces/:id/rename` 将一个现有工作区改为临时后缀，`/v1/workspaces`
     读到新标题；随后恢复原标题；两次均成功；
   - 全部验证完成后临时设备已撤销，临时会话已永久删除。
4. 未修改 DSH 安装文件、profile 的 `cordis.patch.yml` 或 `package.json`，未卸载
   Archive Manager；未在宿主机上做会阻塞其他会话的升级。
5. 平板仍在锁屏状态，本机未再启动 App；App 端没有代码变化，协议路由/字段保持兼容。
   DSH 0.4 在首次启动时已把宿主的 workspace/schedule 存储升级到 v3，这是宿主升级
   自身完成的一次性迁移，不属于本插件的写入。
