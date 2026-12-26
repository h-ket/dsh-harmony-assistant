# v0.2.0-alpha.1 验证记录

验证日期：2026-12-26
环境：DSH 0.3.0-rc.5、HarmonyOS API 26 平板（具体设备标识不记录）

## 结论

语言与外观已改为使用 DSH Host 的共享偏好；Font size 继续只存于 App 本机。
App 已补齐 DSH 内置的 8 种语言（中文、English、日本語、Español、Français、Deutsch、Русский、
Português (Brasil)），并通过真实 DSH 读写与平板真机切换验证。

## 1. 网关自动化测试

```powershell
node --test --test-isolation=none test/*.test.mjs
```

**16 passed / 0 failed**。新增偏好覆盖：

- 读取允许列表、namespace 缺失时 `available:false`、永不返回无关设置；
- `language` 写入/清除（`mutate` unset）、`appearance` 写入；
- 非法字段、非法值、一次多项、revision 不匹配返回 400/409 且不改值；
- 兼容 `include:` 前缀的 profile entry id，也兼容无前缀 id；
- Host 没有 `settings` 服务时降级；
- 写入配置前退出继承的 HMR 事务上下文，避免嵌套事务错误。

## 2. 真实 DSH 联调

- 重载 `include:harmony-assistant-gateway` 后 `/v1/health` 返回
  `version: 0.2.0-alpha.1`；
- `GET /v1/preferences` 在真实 DSH 上返回可用的语言与外观（均带 revision 与
  `hasUserValue`）；过程中没有更改用户原有值的需要；
- 同值 `PATCH` 写入成功且 revision 保持不变（DSH 配置编辑器去重）；
- 实际将语言写为 `en`，再恢复为 `zh`；App 也将语言写为 `ja`、再恢复 `zh`：
  通过独立配对设备读取值确认每一步的 DSH 值变化；
- 实际将外观通过 App 从 `dark` 切到 `light`，再恢复 `dark`；值由 DSH 设置确认；
- 临时验证设备均立即调用 `/v1/device/revoke` 撤销；最终 DSH 语言为 `zh`、外观为 `dark`
  （与验证前一致）。

### 真机写入中发现的问题

首次调用真实 DSH 写入时报 `HMR transactions cannot be nested`：网关自有的 HTTP 服务
在插件加载时继承了 DSH HMR 的 AsyncLocalStorage 上下文，而 DSH 的配置编辑器写入
会进入自己的 `runExclusive` 事务。网关现在仅在实际配置写入前通过同版本 DSH 的 HMR
服务退出该上下文，其他路径不变；之后真实写入、原位更新和冲突返回均正常。

## 3. App 编译与真机

- 版本：`app` 与 `gateway` 均为 `0.2.0-alpha.1`，`versionCode=2000000`；
- `hvigorw assembleHap ...`：**BUILD SUCCESSFUL**；签名 HAP 安装成功；
- 设置页显示“语言和外观由 DSH 统一管理；字体大小仅保存在本设备。”；
- 首次启动读取到 DSH 的 `zh` / `dark`，显示中文深色界面，版本行显示 `0.2.0-alpha.1`；
- Language 弹窗显示跟随系统 + 8 种语言；平板可视区域问题已修复（9 行全部可见）；
- 选择日本語：设置页、侧栏、空状态、提示文字、设备数量与确认按钮均变为日文；
  通过外部配对设备读取到 DSH `locale.preference = ja` 后，再在 App 恢复中文；
- 选择 English 后强制停止并重新启动 App：仍为英文，说明持久化来源是 DSH 而不是
  已删除的本地旧键；随后恢复中文；
- 外观选择浅色：设置页、状态栏内容颜色、侧栏与外观行图标立即更新为浅色/太阳；
  再恢复深色，外部读取 DSH `ui-theme.preference` 为 `dark`；
- 普通连接、会话列表、工作区入口、版本与设置页在 v0.2 上可用；会话发送、图片与
  审批提示等既有主链路不是本轮改动，沿用 v0.1 的回归结果，本轮未逐项重跑。

## 4. 兼容与降级

- 旧版网关（无 `/v1/preferences`）仍能编译进入 App 的本地回退路径；
- 网关中任一 namespace 缺失时对应字段 `available:false`，另一字段仍可独立工作；
  Host 无 settings 服务时 GET 全部不可用，PATCH 返回 503；
- App 在读取/保存失败时保留旧值并在设置页显示错误；语言保存失败时弹窗保持打开；
- v0.1 本地语言/外观键只在 DSH namespace 可用时迁移一次；DSH 已有用户覆盖时 DSH 优先；
  成功后清除旧键。该迁移的“本地显式非默认值 → DSH 空偏好”分支未在真机上单独夹具验证，
  仅经过代码审阅与编译；回退/优先逻辑与网关 revision 行为已覆盖。

## 5. 截图与隐私

本版本不把真机截图提交到公开仓库（截图会包含状态栏、会话名或设备信息）。
本次验证只记录通用结果，未记录设备序列号、局域网 IP、配对码或令牌。

## 6. 已知边界

- 8 种语言覆盖 App 自有静态文案、相对时间、设备数量、错误前缀与三条系统通知模板；
  来自 DSH 或插件的原始错误详情、会话/工作区标题、工具名称属于数据，不随 App 词条翻译；
- DSH 还允许插件注册其他 locale id；当前 App 对非内置语言回退 English 并在设置页提示，
  不覆盖 DSH 偏好；
- DSH @提及、审批、文件预览/交付、模型/权限面板等不属于本版范围；
- 桌面 DSH Web UI 的视觉刷新未单独截图验证；已通过 DSH Host 设置值确认 App 写入生效。

## 7. 本地测试痕迹

- 验证过程中曾临时配对若干名为 preferences-* 的检查设备，均已撤销；
- 真实 DSH 和 App 的共享语言/外观恢复为 `zh` / `dark`（与验证前一致）；
- Font size、Follow system 的本机持久化逻辑沿用 v0.1，本版未改变。
