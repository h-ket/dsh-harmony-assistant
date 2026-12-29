# v0.7.0-alpha.5 验证记录

验证日期：2026-12-30

App `0.7.0-alpha.5`（versionCode 7000005）；网关 `0.7.0-alpha.5`。

## 构建与运行

- hvigor `assembleHap ... --no-daemon`：**BUILD SUCCESSFUL**；签名 HAP 安装并启动到
  HarmonyOS API 26 平板。
- 网关经 DSH 插件管理器重载，健康检查返回 `0.7.0-alpha.5`。
- `node --test --test-isolation=none test/*.test.mjs`：**44 passed / 0 failed**。

## 真机移动审批

测试会话位于移动对话工作区，权限预设为“工作区内写入”。让 DSH 用 `pwsh` 在工作区外
创建临时测试文件，触发沙箱放宽写入审批。

1. **允许一次**：手机弹出“等待你的审批”卡片，显示工具 `pwsh`、DSH 提供的 `reason` 和
   “拒绝 / 允许一次”；点“允许一次”后网关日志记录
   `mobile approval allowed-once for pwsh in session ...`，工具实际执行，文件创建成功且
   内容正确，待审批列表清空。
2. **拒绝**：第二次请求弹出同样卡片；点“拒绝”后网关日志记录
   `mobile approval rejected for pwsh in session ...`，目标文件没有创建，第一次创建的文件
   不受影响。
3. 两次测试后删除测试文件；测试消息保留在 DSH 会话历史中，可由电脑端删除。

说明：

- 手机与电脑可同时看到请求，任一方先决定即生效；本次真机验证了手机端先决定的路径，
  未做与电脑端同时点击的竞态实测。等待、取消和停止时的 `cancelled` 清理由单测覆盖。
- 手机端提示已改为“等待确认 / 审批已处理”，英文及附加语言同步。
- App 未做后台推送；App 在后台时不弹窗，审批可由电脑端处理。

## 归档域缓存恢复

- 此前归档管理器停用/启用后，其归档域被关闭但注册表上的缓存未清理，网关启动报
  `DomainError: domain 'archive_manager_workspaces' is closed`，写操作返回
  `archive-state/unavailable`。
- 网关启动时检测到该错误，清除失效缓存并重新读取归档状态；日志出现
  `reset stale archive workspace domain cache` 后，网关恢复在线，会话创建、消息发送和
  上述审批测试均正常。归档管理器保持启用。
- 该恢复只清理 `archivedWorkspacesDomainPromise` 失效缓存，不修改归档数据；其他归档
  读取错误仍按失败关闭处理。

## 文档

- 文档相对链接检查通过；临时脚本与测试文件已清理，仅保留必要的验证截图在工作区
  `.scratch/`（不纳入仓库）。
