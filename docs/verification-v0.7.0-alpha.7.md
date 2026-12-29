# v0.7.0-alpha.7 验证记录

验证日期：2026-12-30

App `0.7.0-alpha.7`（versionCode 7000007）；网关 `0.7.0-alpha.7`。

## 构建与运行

- hvigor `assembleHap ... --no-daemon`：**BUILD SUCCESSFUL**；签名 HAP 安装并启动到
  HarmonyOS API 26 平板。
- 网关经 DSH 插件管理器重载，健康检查返回 `0.7.0-alpha.7`。
- `node --test --test-isolation=none test/*.test.mjs`：**44 passed / 0 failed**；新增断言覆盖
  prompt 默认 `queue`、显式 `steer` 透传与响应中的 `mode`。

## 真机运行中发送

使用 DeepSeek Account 模型会话，发送让 DSH 执行 `pwsh Start-Sleep -Seconds 45` 的长任务，
在工具运行期间继续输入并发送。

1. **排队发送**
   - 运行中有草稿时，停止键左侧出现带细边框的发送箭头；点按后弹出“DSH 正在回答，如何发送？”
     并显示“排队发送 / 插话发送”。
   - 选择“排队发送”后，本地消息气泡显示“排队中，等待当前回答结束”。
   - DSH 会话日志显示该消息先进入 inbox，但直到第一轮 `turn/end` 之后才在新一轮中成为
     `user/message`；随后自动回复 `QUEUED-OK`，本地“排队中”状态消失。
2. **插话发送**
   - 另一次 45 秒长任务运行期间选择“插话发送”，本地气泡显示“插话请求已发送”。
   - DSH 会话日志显示消息在长任务运行期间进入当前 turn 的 inbox；当前工具步骤结束后、原
     turn 结束前成为 `user/message`，随后在同一 turn 内回复 `STEER-OK`，无需等待下一轮。
   - 插话不会强行中止正在运行的工具。

说明：

- 运行中也可点击 + 继续添加图片，图片与文字共用同一 prompt 路径；本次真机只验证了文字消息。
- 排队状态为 App 本地乐观显示；DSH 端队列的编辑、移除、重排未在移动端展示，仍需在 DSH 端操作。
- 发送失败时会恢复输入且不改变运行状态；该路径未在真机强制触发，逻辑由代码路径保证。

## 文档

- 文档相对链接检查通过；临时脚本与测试文件已清理，保留必要验证截图在工作区 `.scratch/`
  （不纳入仓库）。
