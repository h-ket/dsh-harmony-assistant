# v0.7.0-alpha.1 方案：设置插件管理页

App `0.6.0-alpha.10`（versionCode 6000010）；网关 `0.6.0-alpha.4`。

## 范围

用户要求增加插件管理页面。为控制风险，采用最小方案：只展示 DSH 插件包并启停，
**不暴露**安装、移除、更新、版本豁免、配置编辑或任意包安装路径。所有接口沿用设备令牌鉴权。

## 网关

- `GET /v1/plugins`：调用 `ctx.get('pluginManager').listBundles()`，按白名单返回插件包。
- `POST /v1/plugins/bundle`：校验 `name` 与非空布尔 `enabled` 后调用
  `pluginManager.setBundleEnabled(name, enabled)`，返回白名单化的 `ChangeResult`。
- 不返回 `source` 路径、entryId、安装目标、包管理器日志或诊断详情；DSH 不支持时 503，
  失败 502。

## App

- 设置“模型”分组之后新增“插件”分组与“插件管理”入口（`plugins` 页）。
- 插件页按 DSH `listBundles()` 返回的 `official` 字段分为“官方插件 / 社区插件”两组；每组列出
  标题、说明、版本、插件数量与启用开关；停用先确认，启用直接执行；
  切换后重新读取列表，需要重启时提示。
- 新增 `GatewayClient.listPlugins()` 与 `setPluginBundleEnabled()`；新增中英文案，
  其余语言缺省回退英文。
