# v0.6.0-alpha.1 验证记录

验证日期：2026-12-28

版本：App `0.6.0-alpha.1`（`versionCode: 6000001`）；gateway `0.6.0-alpha.1`；
protocol v1。环境：DSH `0.4.0-rc.1` Desktop；HarmonyOS API 26 平板（2800 × 1840）。
文档不记录设备序列号、LAN IP、密钥或本机路径。

## 构建与自动检查

- 网关：`node --test --test-isolation=none test/*.test.mjs`，**40 passed / 0 failed**
  （原 35 项 + 新增 5 项模型设置测试）。
- App：`assembleHap --mode module -p product=default -p module=entry@default
  -p buildMode=debug --no-daemon`，**BUILD SUCCESSFUL**；签名 HAP 安装成功。
- 版本：`app.json5` 为 `0.6.0-alpha.1` / `6000001`，页面版本常量同步；
  `gateway/package.json` 与 `GATEWAY_VERSION` 为 `0.6.0-alpha.1`。
- 六种附加语言表各 **394** 个唯一 key；模型页全部英文 key 检查 missing=0。
- 安全断言：快照响应不包含完整密钥（测试用 `sk-…` 断言响应文本不含明文）；写入后
  只返回 `masked`；重放同一信封返回 409；篡改密文返回 400；其他设备使用同一挑战
  返回 403；只读部署返回 503。

## 网关真机/真实 DSH 验证

- 网关以 `0.6.0-alpha.1` 启动，`GET /v1/health` 返回版本与协议正确。
- 真实 DSH 快照：`GET /v1/model-settings` 返回 3 个已配置提供商
  （DeepSeek Account / DeepSeek API / opencode-go）及 41 个可添加提供商；密钥状态
  只有 `configured / masked`，未出现完整值。
- 加密写入：先创建临时自定义提供商、写入假密钥、删除提供商，均成功；随后读取
  `~/.dsh/.credentials.yaml` 与该 profile 的 patch，临时引用和提供商均已清除。
  测试使用假值，未触碰任何真实密钥。
- 过程中 DSH 的 `archive_manager_workspaces` 存储域在插件重载后处于关闭状态，
  导致网关启动读取工作区失败；按 DSH 插件顺序先禁用/启用归档管理器后再启动网关，
  网关恢复运行后重新启用归档管理器，健康检查保持正常。该现象是 DSH 运行期的插件
  重载状态，不是网关代码路径，已在开发记录中说明。

## App 真机验证

- 设置主页出现「模型」分组与「模型与提供商」行；网关离线时进入该页显示
  “无法读取模型设置”和空状态提示，未崩溃。
- 网关恢复后模型页显示 4 个提供商行：DeepSeek Account（2 个模型 · 账号登录）、
  DeepSeek API（2 个模型 · 密钥已配置）、opencode-go（31 个模型 · 密钥已配置 ·
  配置有错误）、CodeArts（10 个模型 · 需要密钥）。
- 打开 opencode-go：显示脱敏密钥预览、更换/清除入口、环境变量提示、基础地址与
  31 个模型；页面允许编辑但未保存任何修改。
- 添加入口：显示第三方/自定义切换与目录（amazon-bedrock、ant-ling、anthropic 等）；
  未创建提供商。
- 辅助模型页：显示“自动选择”与当前目录；**实际通过端到端加密写入**选择
  `deepseek-official · DeepSeek-V4.1-Flash`，页面即时显示“辅助模型已保存”并回到
  列表显示新值；随后重新进入并选择“自动选择”恢复原状。
- 该次写入同时验证了 ArkTS 侧 RSA-OAEP-SHA256 + AES-256-GCM 信封、一次性挑战、
  网关解封与 DSH 设置写入。

## 清理与边界

- 临时截图、布局转储与测试脚本已删除；设备 `/data/local/tmp` 的 `v061*` 文件全部
  清除。测试未保留任何密钥、令牌或偏好副本。
- 未修改任何真实提供商的密钥或模型配置；唯一真实写入是辅助模型（已恢复为自动）。
- 已知边界：添加自定义提供商的完整 UI 流程（含模型发现成功路径）未在真机走完；
  第三方目录仅验证展示与搜索；iOS/手机竖屏未验证。
