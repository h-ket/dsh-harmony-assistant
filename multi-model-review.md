# 多模型代码审查记录：v0.6.0-alpha.3

日期：2026-12-29
范围：`dsh-harmony-assistant` 全项目（App ArkTS、gateway Node ESM、docs、仓库卫生），基线 `v0.6.0-alpha.2`（`3f47084`）。
审查模型：Hy4.1 flash（网关安全与架构，独立只读）、Kimi-K3.2-Flash（App 代码质量，独立只读）、GLM-5.3-Flash（文档与仓库卫生，独立只读）。
说明：本轮尝试用 `opencode-go/glm-5.3`、`opencode-go/deepseek-v4.1-flash`、`codearts/deepseek-v4.1-flash-1017` 等指定模型时均返回 403/402 认证错误，已按可用模型替换，并在本记录中如实标注；三份报告均只读、不共享发现，随后由根代理交叉核验。
历史轮次 v0.3.0-alpha.1 的审查记录见 `docs/` 与 git 历史；v0.6.0-alpha.1 的单模型深度审查见 [review-v0.6.0-alpha.1.md](docs/review-v0.6.0-alpha.1.md)。

## 已采纳并修复（v0.6.0-alpha.3）

| 发现 | 来源 | 处置 |
|---|---|---|
| 模型通道公钥 pinning 只比对服务端返回的 `fingerprint` 字符串，不校验 `SHA-256(SPKI)`，且用本次响应公钥加密，主动 MITM 可重放指纹并替换公钥 | App/Kimi | 新增 `fingerprintSpki()` 计算 SPKI 的 SHA-256，先验证指纹与公钥一致、再与固定值比对；加密只使用已固定的 `modelPinPublicKey`；`SecureChannel` 在 `finally` 中清零随机 AES key |
| 挑战在设备绑定校验前被消费，其他设备可提交受害者挑战使其失效 | 网关/Hy4 | `secure-channel.js` 先校验 `deviceId` 再删除挑战，仅过期或成功后消费 |
| 归档元数据故障时写路径未失败关闭（`cancel`/`prompt`/`stream`/`session actions`），与注释和读取降级不一致 | 网关/Hy4 | 新增 `requireArchiveState()`，上述写路径统一 503 `archive-state/unavailable`；保留读取降级与 `archiveStateAvailable` |
| `model-settings` 的 `discover` 会将 `apiKey` 发往任意 `baseURL`（含 `127.0.0.1`、`169.254.169.254`），且回显上游异常细节 | 网关/Hy4 | `validBaseUrl` 拒绝凭据与云元数据地址；`discover` 拒绝本机/私网/回环地址；上游异常只写服务端日志，返回泛化文案 |
| 日志注入：`message` 未净化控制字符，动态 `targetId` 可伪造日志行 | 网关/Hy4 | `log()` 对 `message` 与 `extra` 统一折叠 `\r\n` 及控制字符 |
| 畸形 percent 编码 URL 返回 500；`methods[action]` 命中原型链 | 网关/Hy4 | URL 解码捕获 `URIError` 返回 400 `gateway/bad-path`；动作查找改用 `Object.prototype.hasOwnProperty.call` |
| 管理页 POST 仅校验 loopback，缺少跨源保护 | 网关/Hy4 | 新增 `requireAdminRequest()` 校验 `Origin`/`Sec-Fetch-Site`，返回 403 `gateway/csrf`；协议文档补错误码 |
| `updateSessionMeta` 手工重建对象漏拷 `model/permission/presetSelectable`，流/快照后会话标签回退默认模型 | App/Kimi | 保留原会话可选字段 |
| `modelWriteBlocked` 在只读时静默返回；新增提供商时密钥保存失败仍显示绿色成功；`closeSettings` 未清空密钥草稿 | App/Kimi | 只读时写入 `modelActionError`；密钥失败时停留在添加页并提示；关闭设置清空 `modelAddKey` 等草稿 |
| 重试抖动比例（0–1 小数）使用 `InputType.Number` 无法输入小数点；底部头像误用不存在的 `person` 图标 | App/Kimi | 抖动输入改 `InputType.Normal`；头像改 `user` |
| 4 个新增 `t()` 英文键缺六语言翻译，另有 3 个安全提示未翻译 | App/Kimi | 补齐，六语言表各 **403** 个唯一 key，缺失 0；修正日语安全提示中误留的中文 |
| 验证记录 `verification-v0.6.0-alpha.1.md` 误写 395 key（tag 实际 394）；`gateway/package.json` 声明不存在的 `README.md`；`gateway-dsh-0.4.md` 版本引言过期 | 文档/GLM | 全部修正；协议文档示例补 `archiveStateAvailable`、cancel 归档失败与两个新错误码 |
| `gateway.js:431` 缩进错位 | 文档/GLM | 修正 |

## 审查后验证

- 网关测试：`node --test --test-isolation=none test/*.test.mjs`，**40 passed / 0 failed**。
- App 构建：hvigor `assembleHap`（debug）**BUILD SUCCESSFUL**。
- 六语言表：每语言 **403** 个唯一 key，`t()` 英文 key 缺失 0（仅余历史转义引号键已存在）。
- 隐私扫描：无设备序列号、LAN IP、本机路径或真实密钥进入提交。

## 接受的设计边界（不阻塞本次）

- **App 单文件过大**：`Index.ets` 已达 10,825 行、215 个 `@State`、76 个 `@Builder`，是本轮 App 审查共识的最高优先级技术债务。拆分涉及大量跨页面状态与真机回归，放在下一独立迭代，按 `services/`（流控制、模型设置、偏好同步、列表模型）→ `components/`（chat/sidebar/settings）→ `Navigation` 路由的顺序渐进拆分。
- **局域网明文 HTTP**：配对码/令牌/prompt 仍走 HTTP；当前安全模型是“仅可信局域网”，模型写入由端到端信封保护。中长期需 TLS 或基于配对码的会话密钥协商。
- **历史图片回显**：网关只下发附件元数据，App 无附件下载通道；`toChatViewItem` 的 `imageUris` 为空，历史图片只剩占位标签。属于产品功能缺口，需要与网关 `/v1/attachments/:id` 一起实现。
- **系统返回键**：`Index` 单路由无 `onBackPress`，返回键会退出 App 而非关闭弹层；建议下一迭代优先补栈式返回处理。
- **配对码强度与有效期**：8 位纯数字、`codeCreatedAt` 未校验 TTL、限流仅按单 IP；作为局域网可信模型下的已知边界，纳入后续安全加固。
- **公钥 pinning 仅内存**：重启后重新 TOFU；持久化固定指纹（Asset Store）与带外确认是后续增强。
- **token 存普通 Preferences**：明文存于应用沙箱；后续迁移 AssetStore/HUKS。
- **主题 token / Markdown 解析 / 流式性能**：裸 hex、4 反引号围栏、逐 token 全量解析、`scrollToBottom` 强制拉回等，均作为可读性/体验债务记录，不阻塞本次发版。
