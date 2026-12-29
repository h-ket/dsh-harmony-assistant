# v0.6.0-alpha.1 项目深度审查

审查日期：2026-12-29
范围：`app/`（ArkTS）与 `gateway/`（Node ESM）全部源码、测试、文档与仓库卫生。
方法：逐项人工阅读 + 静态扫描（硬编码、隐私串、密钥输出、重复字面量、文件规模）。

## 结论摘要

| 维度 | 结论 | 本轮处理 |
|---|---|---|
| 安全性 | 基本合格；密钥只写不读、信封加密、挑战单次、日志已净化 | 修复日志换行注入；加密请求体拼接健壮化 |
| 模块化 | 网关分层良好；App 单文件过大 | 记录债务 + 收敛共享常量 |
| 可读性 | 命名清晰、注释充分；存在魔数与重复字面量 | 抽出 `CONTENT_MAX_WIDTH`、`DEFAULT_DEVICE_NAME` |
| 产品化 | 连接健壮性不足（归档状态异常即全站 503） | 读取降级 + 明确提示；时区不再硬编码 |
| 硬编码 | 无隐私数据；少量兜底常量与布局数字 | 常量命名；兜底标注单一来源 |

## 一、安全性

- **密钥路径**：App 只提交新密钥或清除；读接口仅返回 `configured/writable/source/masked`。
  测试断言快照与写响应都不含明文密钥。✅
- **传输**：AES-256-GCM（固定 AAD）+ RSA-OAEP-SHA256 包裹随机密钥；挑战绑定设备令牌、
  15 分钟、单次使用；重放 409、跨设备 403、篡改 400。✅
- **公钥固定**：App 首次读取即固定指纹，指纹变化停止写入并要求核对电脑。✅
- **私钥落盘**：`model-channel-key.pem` 以 0600 创建，读取时校验 RSA-2048。Windows
  上 `chmod` 近似无效，依赖用户目录 ACL——**已知平台限制**，文档记录。
- **日志**：`gateway.log` 只记录错误摘要；本轮修复了外部错误消息可能含换行导致日志
  伪造的问题（统一压平换行）。✅
- **仓库卫生**：`.gitignore` 覆盖 `app/.hvigor/`、`app/build/`、`build-profile.json5`、
  签名材料与 `.env`；`git ls-files` 未跟踪任何签名或本机缓存。`app/entry/build-profile.json5`
  被跟踪，但内容仅为模块构建配置，无密钥或本机路径。✅
- **配对**：按 IP 失败计数 + 60 秒窗口限流（`pairFailures`）。令牌为 32 字节随机值，
  仅存 SHA-256 摘要。✅
- **待改进（未改）**：局域网为明文 HTTP，建议后续加 HTTPS/WSS 或标注“仅可信局域网”。

## 二、模块化

- 网关：`gateway.js`（HTTP 路由/装配）、`model-settings.js`（模型设置领域）、
  `secure-channel.js`（加密通道）、`store.js`（配对与令牌）、`timeline.js`（事件归一）
  职责清晰，依赖单向。✅
- App：`pages/Index.ets` **10,349 行 / 378 KB**，承载全部页面与状态，可维护性差。
  **已知债务**。建议按“模型设置 / 设置 / 侧栏 / 会话”拆为独立组件文件，通过
  `@Link/@Prop` 或回调传递状态；因涉及大量跨页面状态且当前无真机可回归，本轮不做
  大规模重构，避免引入回归。建议作为下一迭代首要技术任务。

## 三、可读性

- 命名一致（`model*` 前缀、`SettingsXxxPage`），关键分支有中文注释。✅
- 重复字面量：`maxWidth: 620` 出现 **30** 次，`'HarmonyOS 设备'` 兜底 2 处。
  本轮抽出 `CONTENT_MAX_WIDTH` 与 `DEFAULT_DEVICE_NAME`；其余 `.height(40/52/36)` 属
  具体控件尺寸，保留原样以免过度抽象。
- `model-settings.js` 的 `FALLBACK_*` 与 DSH schema 存在值重复，已加注释说明“仅在
  schema 不可用时兜底”，保持 schema 为单一事实来源。✅

## 四、产品化

- **连接健壮性（已修复）**：此前 DSH 归档管理器状态不可读时，`/v1/bootstrap` 直接
  503，App 表现为“电脑离线”。现改为：读取降级（不按归档过滤）+ `archiveStateAvailable:
  false`，App 顶部显示“无法确认已归档工作区”提示；**写操作仍在归档状态不可确认时
  失败关闭**（提示词、归档等不受影响）。日志对同一故障只记一次，避免刷屏。
- **时区（已修复）**：App 原先把 `'Asia/Shanghai'` 写死进请求体；现由设备解析 IANA
  时区，解析失败则不传，交由网关配置默认值。✅
- 版本一致性：App / gateway / `GATEWAY_VERSION` 均为 `0.6.0-alpha.1`；README 测试数
  与六语言 key 数已同步。✅
- 计数型文案（如“N 个提供商”）对六种附加语言仍回落英文，属已知 i18n 限制。

## 五、硬编码数据

- 未发现设备序列号、本机绝对路径、局域网 IP、令牌或真实密钥进入源码或文档；文档中
  的 `192.168.1.10` 为示例地址。✅
- 剩余常量均可解释：`DEFAULT_PORT/HOST`、`MAX_BODY_BYTES`、`PANE_*`、`CONTENT_MAX_WIDTH`、
  `DEFAULT_DEVICE_NAME`、模型兜底枚举；均已命名或有注释。

## 六、本轮改动清单

1. `gateway/src/gateway.js`：归档状态读取降级（`archivedWorkspaceIds()` 返回 `null`）、
   `bootstrap` 增加 `archiveStateAvailable`、日志换行净化、一次性告警。
2. `gateway/src/model-settings.js`：兜底枚举注释（schema 为单一来源）。
3. `app/.../Index.ets`：`CONTENT_MAX_WIDTH` / `DEFAULT_DEVICE_NAME` 常量、时区解析、
   归档状态提示、加密请求体拼接健壮化。
4. `app/.../GatewayClient.ets`：`clientTimeZone` 改为可选。
5. 测试：归档元数据失败时改为断言“读取降级且 `archiveStateAvailable=false`”。
6. 六语言表各 **395** key（新增归档提示）。

以上修复随 **App / gateway `0.6.0-alpha.2`**（App `versionCode: 6000002`）发布。

## 七、遗留与建议（按优先级）

1. **拆分 `Index.ets`**（最高）：先抽模型设置页与设置页，再抽侧栏。
2. 局域网 HTTPS：自签证书固定指纹或提供明确风险提示。
3. Windows 私钥文件权限：改用 DPAPI 或提示用户目录 ACL。
4. 计数文案本地化：改为 ICU 复数或按语言分支（已有 `deviceCountLabel` 先例）。
