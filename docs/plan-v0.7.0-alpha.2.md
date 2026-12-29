# v0.7.0-alpha.2 方案：区分实验性插件

App `0.7.0-alpha.2`（versionCode 7000002）；网关 `0.7.0-alpha.2`。

## 背景

DSH 把一部分官方插件包标记为实验性（`@deepseek-ai/dsh-official-bundles` 导出的
`EXPERIMENTAL_BUNDLES`，共 18 个），其插件页对它们显示 Experimental 徽标。为按 DSH 的口径区分，
本次增加第三组渲染，并给网关返回 `experimental` 字段。

## 网关

- 新增 `experimentalBundleNames()`：优先动态导入 DSH 的 `@deepseek-ai/dsh-official-bundles`
  （或从 `process.resourcesPath` 定位 `app.asar` 内的模块）读取 `EXPERIMENTAL_BUNDLES`；
  都不可用时回退到与 DSH 0.4.0-rc.2 一致的镜像集合（18 个包名）。
- 同时读取 DSH 的 `HIDDEN_BUNDLES`（镜像 11 个内置包名）并在列表中过滤，避免把
  `dsh-base`、`dsh-web-app`、`dsh-desktop-host` 等内置隐藏包误当成社区插件展示。
- `GET /v1/plugins` 的每个插件包新增布尔字段 `experimental`；仍只返回既有白名单字段。
- 单测新增实验性包样例，断言 `experimental: true`、`official: true` 与普通包 `experimental: false`。

## App

- 插件管理页分三组：官方插件（official 且非实验性）、实验性插件（official 且 experimental）、
  社区插件（非 official），各自带数量；行为与启停逻辑不变。
