# v0.2.0-alpha.1 方案与实施说明：沿用 DSH 的偏好设置

状态：已确认并实现为 alpha.1
日期：2026-12-26
依据：当前本机运行的 DSH 0.3.0-rc.5（`dsh-client-locale`、`dsh-client-ui-theme`、Host `settings` 服务）

## 1. 目标

当前鸿蒙原生 UI 已经复用 DSH 的会话、工作区、流式回答和工具事件。这一版继续把**能精确对应**的用户偏好交还给 DSH，App 不再保存第二份：

- 在 App 改语言，DSH 网页端也使用同一选择；反过来也一样；
- 在 App 改外观，DSH 网页端也使用同一选择；反过来也一样；
- “跟随系统”仍按当前设备的系统语言/深浅色解析，不复制电脑端的结果；
- 不扩产品范围，不把 App 变成 DSH 的完整工作台。

成功标准：语言和外观以 DSH 设置作为唯一持久化来源；离线或 DSH 未提供该设置时不崩溃、不偷偷写入、不显示假选项。

## 2. 已核对到的 DSH 能力

DSH 的 Host `settings` 服务按 namespace 读取和修改已挂载插件的配置：

- `describe()` 返回每个 namespace 的当前值 `value`、用户覆盖 `user` 和 `revision`；
- `update(ns, patch, expectedRevision)` 合并修改，`mutate(ns, ops, expectedRevision)` 可用 `unset` 清除可选项；
- 以下 namespace/field 由 DSH 自带插件声明，并持久化在 DSH 用户设置中。

| 设置 | DSH namespace.field | DSH 语义 | 本版处理 |
|---|---|---|---|
| 语言 | `locale.preference` | 可选字符串，缺省表示跟随客户端语言；DSH 内置 zh/en/ja/es/fr/de/ru/pt，也允许插件加语言 | **复用** |
| 外观 | `ui-theme.preference` | 枚举 `light / dark / system`，默认 `system` | **复用** |
| 正文/代码/终端的字号、字体族 | `ui-theme.fontSize`、`codeFontSize`、`terminalFontSize`，以及各角色字体族字段 | Web CSS 像素；正文 10–22px、默认 14px，另有独立字体族字段 | **本版不复用** |

不复用字号的原因：v0.1 的 Font size 是 7 档相对缩放 + “跟随系统”，而 DSH 的 `fontSize` 是 Web 正文的整数 px 值；二者单位和覆盖范围都不同。硬接会要求放弃“跟随系统”、改变滑块含义，或另造一层换算。字号本版继续只保存在 App 本机，设置页标明“仅本设备”。

已确认补齐 DSH 内置 8 种语言的 App 文案；自定义/未识别的 locale 仍回退 English 并提示，不覆盖 DSH 偏好。

## 3. 复用边界

### 交由 DSH 统一管理

- `locale.preference`：中文、英文、跟随系统（清除显式偏好）。
- `ui-theme.preference`：浅色、深色、跟随系统。
- 两项变更都以 DSH 写入成功为准，再更新 App 界面。

### 仍属于 App 本地

- 各页面的界面文案、日期格式等客户端翻译资源：DSH 只提供“选了哪个 locale”，不提供原生页面要显示什么字。
- 颜色令牌、圆角、间距、字体层级、动效：继续使用 `DesignSystem.ets`；DSH 的 CSS 主题变量不能直接搬到 ArkUI。
- 屏幕宽度/布局模式、Font size 与 Follow system、设备配对信息、服务器地址、设备令牌。
- 上次打开的工作区/会话、输入框草稿、请求重试状态等纯客户端状态。

### 明确不做

- 不向 App 开放通用 `settings` 修改能力，只映射上面两个字段；禁止让客户端读写其他 namespace 或凭据。
- 不读 DSH Web 的内部配置文件，不读 DSH 的界面文案包。
- 不新增模型选择、权限、审批、文件浏览或插件入口。
- v0.2 不假设有设置变更推送，不做轮询；只在使用 DSH 写入后刷新，以及每次进入设置页/App 回到前台时拉取。

## 4. 网关改动

### 依赖

网关已注入 `sessionController`、`workspaceRegistry`；通过 `ctx.get('settings')` 可选读取 Host `settings` 服务，旧环境缺少它时对应偏好降级为不可用。只调用公开的 `describe/update/mutate`，不直接改 DSH 文件。

### API 草案（新增，不修改已有 v1 接口）

`GET /v1/preferences`（需设备令牌）：

```json
{
  "ok": true,
  "settings": {
    "language": { "available": true, "value": null, "revision": 12, "hasUserValue": false },
    "appearance": { "available": true, "value": "system", "revision": 12, "hasUserValue": false }
  }
}
```

- `language.value = null` 表示没有显式 `locale.preference`，即跟随客户端系统；`zh`/`en` 表示显式选择。
- `appearance.value` 固定为 `system | light | dark`。
- `available=false` 表示当前 DSH 没有挂载对应 namespace；不返回其配置全文，也不泄露其他 namespace。
- `hasUserValue` 表示 DSH 是否有用户明确写入的覆盖值，只用于一次性迁移判断。

`PATCH /v1/preferences`：

```json
{
  "language": "en",
  "expectedRevision": { "language": 12 }
}
```

- 每次请求只能修改 `language` 或 `appearance` 其中一项，避免跨 namespace 的部分写入；
  实现接受了此限制（原草案示例的两个字段不能同一请求提交）。
- `language` 接受 `null` 或 DSH 内置的 8 个 locale id（`zh/en/ja/es/fr/de/ru/pt`）；
  `appearance` 接受 `system | light | dark`。
- `language: null` 清除 `locale.preference`（回到 DSH 的客户端语言规则）；`appearance: "system"` 写入 `ui-theme.preference`。
- 带 `expectedRevision` 时用 DSH 的 revision 做乐观并发：冲突返回 `409` 和最新值，不覆盖电脑端刚做的修改。
- namespace 缺失或不支持则返回明确的 `503`/`available=false`；非法值 `400`。
- 真实 DSH 下从插件自有 HTTP 服务写配置会继承 HMR 异步上下文并报嵌套事务错误；网关只在
  配置写入时退出该上下文，并在真实 DSH 上验证了写入、原位更新与冲突返回。

实现原则：每次写入后重新读取两个 namespace 的值和 revision 再返回，避免把旧值当新值；日志只记字段名和结果，不记 DSH 配置内容。

## 5. App 改动

### 数据流

- 移除 `LocalStore` 中 `languageMode`、`appearanceMode` 的长期用途（保留一次性迁移读取）。
- `GatewayClient` 增加读取/更新 preferences 的方法；`Models.ets` 增加对应响应类型。
- App 启动和 `settings` 页面显示时拉取；写入成功后更新本地 UI 状态与 revision。失败时保持旧值并显示错误，不假装成功。
- 请求未完成时禁用重复提交；“跟随系统”显示为 DSH 的缺省/清除偏好，而不是写入一个名为 system 的语言。

### 界面语义

- Language 显示跟随系统 + 8 种语言（中文、English、日本語、Español、Français、Deutsch、
  Русский、Português (Brasil)）；跟随系统提交为清除偏好（`null`），其余提交对应 locale id。
- Appearance 的三个选项保持不变，直接映射到 DSH。
- 两个设置行标出这是 DSH 共享设置，避免误解为只影响本设备。
- Font size 保留本机设置，并加“仅本设备”说明。
- 8 种内置语言已补齐界面文案；若 DSH 的 `locale.preference` 是插件注册的其他语言：不覆盖 DSH 值，App 回退 English，并显示“该语言暂未翻译”的提示；用户可主动改选任一内置语言或跟随系统，那会同时改变 DSH 偏好。
- 若 DSH 设了 `zh` 但 App 文案目前是 `zh-Hans`：只在映射层统一，不把 App 内部值写回 DSH。

### v0.1 → v0.2 迁移

首次成功读取 DSH 偏好时执行一次：

1. 若 DSH 的对应字段已有用户覆盖，DSH 的值优先；
2. 若 DSH 没有用户覆盖，而 v0.1 本地有显式非默认选择，则把它写入 DSH 一次；
3. 成功后将旧本地语言/外观键删除，并在本地记一个一次性迁移标记；
4. DSH 不可用或网关仍是旧版时，不删除本地旧值，继续按旧方式工作，并提示“当前 DSH 不支持共享设置”。

不迁移字号，因为它不共享。迁移只发生在 App 设置与 DSH 偏好之间，不改会话、工作区或模型。

### 不引入的新状态

不增加第二份“peer 语言”或“远端主题缓存作为真源”；本地最多缓存最近一次成功快照，用于断网时正确渲染，不用于离线修改。

## 6. 兼容与失败策略

| 情况 | 行为 |
|---|---|
| 网关旧版无 `/v1/preferences` | App 保持 v0.1 的本地语言/外观，不迁移，提示共享设置不可用 |
| DSH 无 locale 或 ui-theme namespace | 对应字段 marked unavailable；可用的另一项继续共享，不写入缺失 namespace |
| 离线/请求失败 | 保留最后成功的页面状态；设置页显示失败，保存失败时保持旧值并提示 |
| revision 冲突 | 提示 DSH 设置已在别处变化，提供刷新/重试；不覆盖冲突方 |
| DSH 语言为自定义/未识别值 | 不覆盖、不崩；回退 English + 只读提示 |
| 本地 v0.1 有显式选择、DSH 也有值 | DSH 优先，记录迁移结果，不擅自覆盖 |

## 7. 验证计划

### 网关（mock Host `settings`）

- 读取：缺失 namespace、值存在、`language=null`、irrelevant namespace 不出现在响应；
- 写入：`language=zh/en/null`、`appearance=light/dark/system`；清除语言使用 unset；更新后返回新 revision；
- 安全：任意未允许字段/namespace 被拒绝；响应不包含 DSH 配置树、凭据或其他设置；
- 失败：revision 不匹配返回 409 且无写入，非法值 400，namespace 缺失不崩溃。

### 真实设备（只记录通用结果，不带序列号/IP/截图）

- 在 DSH 网页改语言为 English → App 重新进入设置显示 English；App 改回中文 → DSH 网页重新加载显示中文；
- DSH 网页改深色 → App 重新进入变为深色；App 改浅色 → DSH 变浅色；两边 `system` 各自跟随本机系统；
- 跟随系统：清除 DSH 语言偏好后，App 用系统语言、DSH Web 用浏览器语言；
- DSH 设为内置 `ja` 等 8 种语言时 App 显示对应文案；未知自定义 locale 回退 English 且不覆盖；
- 断网、旧网关、revision 冲突、namespace 缺失；
- Font size 与 Follow system 不受共享语言/外观影响；关闭重开 App 后保持；
- v0.1 升级路径：不丢已有选择，不覆盖已有 DSH 偏好。

## 8. 交付与版本

- 目标版本：`0.2.0-alpha.1`（App 与 gateway 同步；协议仍是 v1 的加字段/加路由）。
- 更新 `docs/protocol.md`、`docs/architecture.md`、`docs/verification-v0.1.0.md`（或新版本验证记录）、README 的当前能力描述。
- 不改动现有会话/流/多设备接口；不改 DSH 本体的插件或配置。
- 验证完成后才标为 release，没有完成上述项之前保持 alpha。

## 9. 已确认的决定

1. 语言 + 外观共用 DSH 设置，Font size 本版仍为 App 本地。
2. App 改语言/外观允许同时改变 DSH 网页端设置；DSH 是单一真源。
3. 补齐 DSH 内置的 8 种语言（含日、西、法、德、俄、葡萄牙语）的 App 文案；未知自定义 locale 仍回退 English。

验证结果见 [verification-v0.2.0-alpha.1.md](verification-v0.2.0-alpha.1.md)。
