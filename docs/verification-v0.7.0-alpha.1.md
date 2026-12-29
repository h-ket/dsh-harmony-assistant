# v0.7.0-alpha.1 验证记录

验证日期：2026-12-30

App `0.6.0-alpha.10`（versionCode 6000010）；网关 `0.6.0-alpha.4`。
环境：DSH `0.4.0-rc.1` Desktop；HarmonyOS API 26 平板（2800 × 1840）。

## 构建与网关重载

- hvigor `assembleHap ... --no-daemon`：**BUILD SUCCESSFUL**；签名 HAP 安装并启动。
- 网关以本地 link 方式安装，经 DSH 插件管理器停用/启用 `dsh-harmony-assistant-gateway` 重载；
  期间再次遇到已知的 `archive_manager_workspaces` 域关闭导致网关启动失败的问题，按此前记录
  先停用归档管理器、重载网关、再恢复归档管理器后，健康检查返回
  `{"version":"0.7.0-alpha.1"}`。

## 真机核对

- 设置页出现“插件”分组与“插件管理”行；进入后标题为“插件管理”，顶部提示安装/移除/更新
  仍在桌面 DSH 完成。
- 页面成功通过新网关 `GET /v1/plugins` 读取真实列表，并按 DSH 返回的 `official` 字段分组：
  顶部为“官方插件 · 20”，向下滚动后出现“社区插件 · 18”，各包含标题、本地化说明、版本、
  插件数量和启用开关；列表可滚动。官方组中可见 `自动授权审查`、`自定义插件索引`、`开发者工具`
  等，社区组包含已安装的第三方插件包。
- 版本号按“新增功能升小版本”的约定由 `0.6.0-alpha.10` 调整为 `0.7.0-alpha.1`
  （versionCode `7000001`），网关同步为 `0.7.0-alpha.1`；健康检查与设置页版本行一致。
- **未在真机上执行启停切换**：避免改动正在使用的 DSH 运行环境（网关本身也在其中）。
  启停路径由网关单测覆盖；App 侧为简单请求 + 重新加载，已编译。

## 网关测试

- 新增用例覆盖：`/v1/plugins` 未鉴权 401；列表白名单字段（标题/说明/版本/状态/行数），
  确认 `source` 等不泄露；`POST /v1/plugins/bundle` 调用
  `setBundleEnabled('dsh-demo', false)` 并返回脱敏后的 `restart-required` 结果；
  `packageResult` 不外泄；缺少 `enabled` 返回 400 `plugins/invalid`。
- `node --test --test-isolation=none test/*.test.mjs`：**41 passed / 0 failed**。

## 已知限制

- 只支持 bundle 级列表与启停，不提供安装、移除、更新、版本豁免、单插件（bundle 内 row）开关
  或配置编辑；后续可按需扩展。
- 新增中文/英文文案，未补其它语言翻译，缺失语言按既有机制回退英文。
- 验证用的临时截图/布局文件已清理。
