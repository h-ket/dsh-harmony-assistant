# v0.7.0-alpha.4 方案：自动审查状态适配与语音输入接口

App `0.7.0-alpha.4`（versionCode 7000004）；网关 `0.7.0-alpha.4`。

## 自动审查适配（本轮完成的范围）

- 时间线 `approval/asked` 通知附带 `reason`（若 DSH 事件提供），`approval/decided` 将
  `allowed-once / rejected / cancelled / unavailable` 映射为“已允许 / 已拒绝 / 已取消 / 不可用”。
- App `localizedNotice` 对非中文界面同步翻译这些结果；“自动审查”二次确认文案明确说明两步行为。
- 移动端仍然不能在手机上直接批准工具调用：DSH 的审批应答是 `approval/request` waterfall，
  需要主机侧应答器与待审批队列，本轮不引入，等待后续专门设计。自动审查通过的工具调用不受影响；
  未通过的调用按既有行为停在电脑端等待确认，手机端可看到原因与最终结果。

## 语音输入起步

- 网关新增 `GET /v1/speech/catalog` 与 `POST /v1/speech/transcribe`，封装 DSH
  `speechController`（可选 providerId / language，canonical WAV base64）；对返回字段做白名单。
- App 新增 `SpeechCatalogResponse` 等类型与 `GatewayClient.speechCatalog()` /
  `transcribeSpeech()`，为下一步录音界面与权限申请做准备。
- 录音（AudioCapturer → WAV）、麦克风权限、录音按钮与转写回填将在下一迭代实现。

## 测试

网关单测新增语音目录/转写/非法参数断言，共 42 项。
