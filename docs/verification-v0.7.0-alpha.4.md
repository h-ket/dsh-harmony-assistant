# v0.7.0-alpha.4 验证记录

验证日期：2026-12-30

App `0.7.0-alpha.4`（versionCode 7000004）；网关 `0.7.0-alpha.4`。

## 构建与重载

- hvigor `assembleHap ... --no-daemon`：**BUILD SUCCESSFUL**；签名 HAP 安装并启动。
- 网关经 DSH 插件管理器重载（按既有顺序处理归档管理器域关闭问题），健康检查返回
  `0.7.0-alpha.4`。

## 自动审查

- 审批通知与结果文案、自动审查确认说明已在代码与构建中生效；本轮未构造真实工具审批会话做
  端到端强制确认（避免在真机触发高权限工具调用）。
- 手机端仍不直接批准工具调用；被自动审查拒绝的调用继续在电脑端确认，手机端展示工具名、
  `reason`（若提供）与本地化后的审批结果。

## 语音输入接口

- 网关单测覆盖：`/v1/speech/catalog` 未鉴权 401、白名单字段（不返回下载源）、
  `/v1/speech/transcribe` 透传 providerId/language 与音频长度、返回转写文本、缺少音频返回
  400 `speech/invalid`。
- `node --test --test-isolation=none test/*.test.mjs`：**42 passed / 0 failed**。
- 真机录音与播放界面尚未接入（下一迭代）。

## 文档

- 文档相对链接检查通过；临时脚本已清理。
