# v0.6.0-alpha.3 验证记录

验证日期：2026-12-29

版本：App `0.6.0-alpha.3`（`versionCode: 6000003`）；gateway `0.6.0-alpha.3`；protocol v1。

环境：DSH `0.4.0-rc.1` Desktop；HarmonyOS API 26 平板。不记录设备序列号、LAN IP、本机路径或密钥。
多模型审查结论见 [multi-model-review.md](../multi-model-review.md)，前序深度审查见
[review-v0.6.0-alpha.1.md](review-v0.6.0-alpha.1.md)。

## 审查后修复验证

- 网关测试：`node --test --test-isolation=none test/*.test.mjs`，**40 passed / 0 failed**。
- App 构建：hvigor `assembleHap`（debug）**BUILD SUCCESSFUL**。
- 六语言表：每语言 **403** 个唯一 key；扫描 `t()` 与 `Model*` 文案调用的英文 key 缺失 0。
- 版本一致性：App `app.json5`、页面版本常量、gateway `package.json` 与 `GATEWAY_VERSION`
  均为 `0.6.0-alpha.3`；README、development、DETAIL 同步。
- 关键安全修复：
  - `fingerprintSpki()` 实际计算 SPKI 的 SHA-256，并与服务端指纹、已固定公钥双重比对；
    `SecureChannel` 在 `finally` 清零随机 AES key。
  - 网关挑战先校验设备绑定再消费；管理页 POST 校验 `Origin`/`Sec-Fetch-Site`；
    畸形 URL 编码返回 400；日志净化覆盖控制字符。
  - `requireArchiveState()` 覆盖 `cancel`/`prompt`/`stream`/`session actions` 写入口；
    读取降级保持 `archiveStateAvailable: false`。
  - 模型发现拒绝本机/私网/回环与云元数据地址，上游异常只写服务端日志。
  - `updateSessionMeta` 保留 `model/permission/presetSelectable`；密钥草稿在关闭设置时清空；
    新增提供商密钥失败时不再误报成功；抖动比例输入允许小数。
- 文档校正：`verification-v0.6.0-alpha.1.md` 的 key 数由 395 改为 tag 实际值 394；
  `gateway/package.json` 移除缺失的 `README.md`；`gateway-dsh-0.4.md` 与 `protocol.md`
  的过期版本/错误码同步。

## 边界

- 本轮为审查驱动的加固与文档发布，仅执行自动测试与编译验证；未在真机重复执行全部
  alpha.2 界面往返，功能面与 alpha.2 相同。
- 接受的设计边界（App 单文件拆分、局域网明文 HTTP、历史图片下载通道、系统返回键、
  token 安全存储、配对码强度等）详见 [multi-model-review.md](../multi-model-review.md)。
