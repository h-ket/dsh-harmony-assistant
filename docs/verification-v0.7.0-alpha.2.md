# v0.7.0-alpha.2 验证记录

验证日期：2026-12-30

App `0.7.0-alpha.2`（versionCode 7000002）；网关 `0.7.0-alpha.2`。
环境：DSH `0.4.0-rc.1` Desktop；HarmonyOS API 26 平板（2800 × 1840）。

## 构建与重载

- hvigor `assembleHap ... --no-daemon`：**BUILD SUCCESSFUL**；签名 HAP 安装并启动。
- 网关经 DSH 插件管理器重载（按既有顺序处理归档管理器域关闭问题），健康检查返回
  `0.7.0-alpha.2`。

## 真机核对

- 打开插件管理页，列表按 DSH 分类显示为三组：
  - “官方插件 · 2”（Claude Code 子智能体、Codex 子智能体）；
  - “实验性插件 · 16”（自动授权审查、自定义插件索引、开发者工具、语音输入、语音朗读等）；
  - “社区插件 · 9”（`dsh-obsidian`、DS Harness Remote、`dsh-zotero`、`dsh-codearts` 等）。
- 网关同时按 DSH `HIDDEN_BUNDLES` 过滤内置隐藏包：`dsh-base`、`dsh-web-app`、
  `dsh-desktop-host` 等 11 个内置包不再出现在列表里（此前误归入“社区插件”）；过滤后共 27 个
  可见包 = 官方 2 + 实验性 16 + 社区 9。
- 页面的启用开关与之前一致（未在真机执行切换，避免改动正在运行的 DSH）。

## 测试与文档

- 网关 `node --test --test-isolation=none test/*.test.mjs`：**41 passed / 0 failed**。
- 新增 `experimental` 字段在单测中覆盖；`GET /v1/plugins` 说明与架构文档已更新。
- 截图：设置主页与插件管理页保存于工作区 `.scratch/` 供查看（不纳入仓库）。
