# v0.6.0-alpha.2 验证记录

验证日期：2026-12-29

版本：App `0.6.0-alpha.2`（`versionCode: 6000002`）；gateway `0.6.0-alpha.2`；protocol v1。

环境：DSH `0.4.0-rc.1` Desktop；HarmonyOS API 26 平板（2800 × 1840）。不记录设备序列号、
LAN IP 或本机路径。审查结论见 [深度审查](review-v0.6.0-alpha.1.md)。

## 连接修复验证

- 根因：之前插件重载使 DSH 归档管理器的 `archive_manager_workspaces` 域处于关闭状态，
  网关读接口在归档元数据读取失败时直接返回 503，App 把刷新失败显示为“电脑离线”。
- 修复：
  - 网关读取归档元数据失败时降级为“不按已归档工作区过滤”，在 `bootstrap` 返回
    `archiveStateAvailable: false`，并把告警去重写入日志；写操作仍失败关闭。
  - App 收到 `archiveStateAvailable: false` 时保持在线并显示提示。
  - 网关重载后重新启动并确认 `GET /v1/health` 返回 `0.6.0-alpha.2`。
  - 平板 USB 连接在 HDC 中恢复为 Connected；重新安装 alpha.2 并启动后，侧栏显示
    “电脑在线”，顶栏显示“DSH · 电脑在线”。

## 构建与回归

- 网关测试：`node --test --test-isolation=none test/*.test.mjs`，**40 passed / 0 failed**
  （归档元数据失败用例改为断言“200 + `archiveStateAvailable: false` + 列表可读”）。
- App 构建：hvigor `assembleHap`（debug）**BUILD SUCCESSFUL**；签名 HAP `install -r` 成功。
- 六语言表：日/西/法/德/俄/葡各 **395** 个唯一 key（新增归档提示 1 条）。
- 版本一致性：App `app.json5`、页面版本常量、gateway `package.json` 与
  `GATEWAY_VERSION` 均为 `0.6.0-alpha.2`。

## 真机界面验证

- 设置页版本行文本为 `0.6.0-alpha.2`。
- 设置 → 模型与提供商：在在线状态下成功显示提供商与模型/密钥状态（账号登录、密钥
  已配置、需要密钥）、添加模型提供商与辅助模型入口，说明 App 通过加密通道读取模型
  设置正常。
- 审查后修复的常量、时区与加密载荷拼接代码均随该构建安装到平板。
- 结束后已退出设置页，返回新对话页；设备与本地临时测试文件已清理。

## 边界

- DSH 归档管理器自身的存储域关闭状态属于运行期问题，本轮网关以读取降级规避列表失败；
  重启 DSH 后归档域会重新初始化。
- 未对模型页执行新的破坏性写入测试；未修改任何真实 API 密钥。
