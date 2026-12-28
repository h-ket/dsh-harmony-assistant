# v0.6.0-alpha.1 方案：设置模型页（对标 DSH Models）

版本：App `0.6.0-alpha.1`（`versionCode: 6000001`），gateway `0.6.0-alpha.1`，
protocol v1（新增 `/v1/model-settings*` 路由，向后兼容）。

## 目标

在 App 设置里加入与 DSH Web「模型」页对应的页面：查看和编辑模型提供商、API 密钥、
模型列表、端点、推理等级、重试策略、辅助模型，并可新增/移除提供商。密钥安全是
第一约束：**只写不读、手机不落盘、日志不记录**，且所有配置写入都经过端到端加密。

## 安全设计

- **单向密钥**：App 只能提交新密钥或请求清除；任何读接口都只返回 DSH 脱敏预览
  （`configured / writable / source / masked`）。网关不记录请求体、不写日志。
- **混合信封**：每个写请求使用一次性挑战（绑定设备令牌、15 分钟、单次使用）。
  载荷用随机 AES-256-GCM 加密（AAD 固定为
  `dsh-harmony-assistant:model-settings:v1`，认证标签附在密文末尾 16 字节），
  随机 AES 密钥用网关 RSA-2048 公钥以 OAEP-SHA256 包裹。
- **公钥固定**：App 首次读取时固定网关公钥指纹；同一会话内指纹变化立即停止写入并
  提示用户核对电脑，避免中间人替换公钥。
- **密钥文件**：网关在 `~/.dsh/harmony-assistant-gateway/model-channel-key.pem`
  生成/读取 RSA-2048 私钥（PKCS#8，权限 0600），不进入仓库、不写入 App。
- **最小暴露**：手机不保存密钥；App 只保留内存草稿，保存成功后清空。网关只调用
  DSH `credentialsController.set/unset`，不直接改凭据文件。

## 网关

- 新增 `gateway/src/secure-channel.js`：密钥生命周期、挑战签发/消费、信封加解封；
  `sealModelPayload()` 供自动测试构造同格式信封。
- 新增 `gateway/src/model-settings.js`：合并 `settingsController.describe()`、
  `llm.listConfigurableProviders()`、`llm.listProviders()`、`credentialsController.describe()`
  与 `modelController.catalog()`，归一化为只读快照；提供动作校验（提供商 ID、URL
  仅 http/https、模型容量正整数、重试数值/错误码、推理等级）并调用 DSH 写入。
- 路由：`GET /v1/model-settings`、`GET /v1/model-settings/channel`、
  `POST /v1/model-settings/apply`、`POST /v1/model-settings/discover`。全部要求设备
  令牌；写入前检查 DSH 设置是否可写，冲突返回 409，只读返回 503。
- 兼容：DSH 0.4 的 `settings.update/mutate` 仍在 HMR 事务上下文之外执行；模型目录
  通过官方 `llm` / `modelController` / `credentialsController` 服务读取，不手改
  `cordis.patch.yml`。

## App

- 设置主页新增「模型」分组与「模型与提供商」行，显示提供商数量。
- `SettingsModelsPage`：提供商列表（名称、模型数、密钥状态、配置错误）、添加入口、
  辅助模型入口。
- 提供商编辑页：只读信息（ID/类型/状态）、API 密钥（脱敏预览、更换、二次确认清除）、
  基础地址、自定义名称与协议、模型列表（增删改、恢复默认）、重试策略（继承/仅临时/
  全部、次数、退避、错误码与自定义码）、危险区移除。
- 模型表单：ID、名称、上下文/最大 token、文本/图片输入、pi-ai 推理等级与参数值。
- 添加提供商：第三方目录搜索选择，或自定义 API（ID、名称、协议、端点、密钥、
  模型发现/手填）。
- 辅助模型页：自动或从当前模型目录选择。
- `SecureChannel.ets`：ArkTS 侧 RSA-OAEP-SHA256 + AES-256-GCM 信封实现；密钥仅存在
  内存。六语言表各补 98 条，合计 **394** 个 key。

## 版本与验证

- App / gateway 均升至 `0.6.0-alpha.1`；`GATEWAY_VERSION` 同步。
- 验证：网关单测（新增 5 项覆盖快照脱敏、信封一次性、篡改/跨设备拒绝、提供商
  增删改校验、辅助模型与只读拒绝）、hvigor 构建、真机核对模型页与一次加密写入
  （临时改辅助模型后恢复）。结果见
  [v0.6.0-alpha.1 验证记录](verification-v0.6.0-alpha.1.md)。
