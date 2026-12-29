# v0.7.0-alpha.5 方案：移动端审批与归档域缓存恢复

App `0.7.0-alpha.5`（versionCode 7000005）；网关 `0.7.0-alpha.5`。

## 目标

在 alpha.4 只读审批状态的基础上，让手机/平板也能处理 DSH 的待审批请求，同时不改变
DSH 的权限模型。

## 网关

- 启动时向 DSH `approval/request` waterfall 注册应答器，维护内存待审批队列，并把请求
  继续交给后续应答器（电脑端）。
- `GET /v1/approvals` 列出待审批项（id、sessionId、toolName、callId、reason、createdAt）；
  `POST /v1/approvals/:id` 接受 `allowed-once` 或 `rejected`。
- 手机与电脑先决定先生效；其他应答器返回 `unavailable` / `cancelled` 时不抢占手机待审批；
  请求取消或网关停止时，挂起项按 `cancelled` 收尾。
- 审批接口位于设备鉴权之后，只允许已配对设备令牌调用。
- 启动兼容：Archive Manager 1.12.x 在 DSH 的 workspaceRegistry 上缓存归档域；插件重载会
  关闭域但不清理缓存，后续调用报 `domain 'archive_manager_workspaces' is closed`。网关启动时
  碰到这一特定错误，只删除该失效缓存，让归档管理器自行重新打开域；其他读取失败保持原样，
  写操作继续失败关闭。

## App

- 增加 `ApprovalRequestInfo` 等类型与 `GatewayClient.listApprovals()` /
  `decideApproval(id, outcome)`。
- 页面可见时约每 1.5 秒轮询待审批列表；任意页面显示模态卡片，含工具名、原因、
  “拒绝 / 允许一次”，提交期间禁用按钮，错误在弹窗内显示。
- 审批通知与结果文案改为不区分处理端的“等待确认 / 审批已处理”，附加语言同步。
- 未做后台推送、系统通知或离线审批。

## 安全与限制

- 不自动批准；只提供一次性授权或拒绝；所有决定仅经设备令牌鉴权接口。
- 审批依赖网关在线与 App 前台轮询；手机不在线时仍由电脑端处理。
- 不改变 DSH 的沙箱、权限预设和审查插件；`allowed-once` 只放宽该次工具调用。

## 测试

网关单测新增审批转发、`GET/POST`、非法结果、不存在请求和归档域失效缓存恢复，共 44 项。
