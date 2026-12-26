# v0.2.0-alpha.3 方案与实施说明：极简侧栏、原生 Markdown、长按拖拽与多选

状态：已实现并完成真机验证。
日期：2026-12-27。

## 目标

在 `0.2.0-alpha.2` 的 DSH 视图选项与过程行之上，按产品方向继续收敛：

1. 为助手回答补齐真正的 Markdown 渲染。
2. 有独立“视图选项”入口后，移除列表上方的工作区选择器及相关胶囊。
3. 移动端手动排序从行尾上/下按钮改为**长按 + 拖拽**。
4. 极简顶部：一行只保留左侧“工作区”字样和右侧搜索 / 视图选项 / 多选三个图标；
   点搜索后本行变搜索框并弹键盘，点视图选项弹选项面板，点多选进入多选态。
5. 繁杂说明删除或移到设置页的“帮助与引导”。
6. 多选动作按确认范围实现为：**置顶/取消置顶 + 归档/取消归档**，不提供删除。

## 交互与范围决策

- **Markdown 使用原生 ArkUI 渲染**：新增 `app/entry/src/main/ets/ui/Markdown.ets`，
  只做解析与安全片段模型；`Index.ets` 的 builder 用 `Text` + `Span` 渲染。不引入 WebView、
  前端运行时或第三方依赖，跟随主题、字体档位与深浅色。
- 覆盖的 Markdown 子集：标题 `#`–`######`、段落与软换行、无序/有序列表、引用、分隔线、
  围栏代码块（含语言标签、流式未闭合也安全展示）、粗体、斜体、删除线、行内代码、
  http(s) 链接/自动链接，以及管道表格。图片语法不加载远程资源，只降级为指向安全
  http(s) URL 的替代文字链接；`javascript:` 等非 http(s) URL 不产生可点击链接；原始 HTML
  按普通文本显示。
- **顶栏与搜索**：正常顶行左侧为“工作区”，右侧三个 36vp 图标。点击搜索后整行变为
  搜索框、请求焦点并弹键盘；右侧清除按钮关闭搜索，清空查询并收起键盘。搜索仍只匹配
  会话标题和工作区标题，不搜索助手正文。
- **移除工作区选择**：侧栏工作区选择行、`WorkspaceSheet`、输入卡片底部的工作区胶囊、
  旧选中工作区状态一并移除。新对话固定进入 DSH 默认的移动对话工作区（回退到第一个
  工作区）；列表继续显示全部工作区的会话。视图选项面板本身保留，由顶栏图标直接打开。
- **手动排序**：`ForEach.onMove` 提供系统长按浮起、拖拽预览、占位与落位。只在手动模式、
  未搜索、未多选时启用；列表行显示拖动把手。回调只接受同工作区分组（单一列表除外）、
  同置顶分区、未归档且连续的会话区间；跨组、跨置顶区或归档行不移动。重排结果写入
  本机 `sessionManualOrder` 并由 `LocalStore` 持久化。
- **多选模式**：顶部切换为“取消 / 选择对话 / 全选或清除”；会话行首显示圆形勾选，整行点击
  切换选择，不打开会话。底部按当前选中集合动态显示可用动作：`置顶`、`取消置顶`、
  `归档`、`取消归档`；只提交符合对应动作的已选 id。动作成功后退出多选；失败重新读取
  bootstrap 并以 toast 报错。归档运行中会在 App 先提示，网关仍是权威校验。
- **轻量化文案**：移除侧栏空态引导、欢迎副标题、输入卡片底部声明、添加设备/字体页长说明
  等；设置新增“帮助与引导”页，用三张卡片说明对话与视图、DSH 与本机、添加设备。

## 网关改动

- 新增 `POST /v1/sessions/actions`：
  - 请求 `{ "action": "pin"|"unpin"|"archive"|"unarchive", "sessionIds": [...] }`；
  - action 白名单；`sessionIds` 必须为非空字符串数组，去重后最多 500 个；
  - 只调用已注入 `workspaceRegistry` 的同名方法 `pinSession / unpinSession /
    archiveSession / unarchiveSession`，不暴露任意方法或删除；
  - 置顶前拒绝已归档会话（409 `sessions/archived`），归档前拒绝不可见或运行中的会话
    （404 `sessions/not-found`、409 `workspace/session-active`），不强制停止运行；
  - 已处于目标状态的 id 视为成功、不重复调用；成功后返回 `action`、
    `processedSessionIds` 与最新的 `archivedSessionIds`、`pinnedSessionIds`；
  - `workspaceRegistry` 缺少对应方法返回 503 `sessions/actions-unavailable`；
    多 id 顺序执行不保证事务，失败时由 App 重新 bootstrap 同步权威状态。
- 新接口未增加权限、令牌或通用 DSH 能力；DSH 中真实执行了 pin → unpin → archive →
  unarchive 全链路。
- 网关测试从 17 项增至 **20 项**：新增成功流转与幂等、归档运行中拒绝且零副作用、
  非法 action / 空 id / 置顶已归档 / 未知会话校验；原有测试全部保持通过。

## App 结构改动

- `Models.ets`：新增 `SessionActionResponse`；沿用 `WorkspaceInfo.parentId` 与
  `SessionListRow`。
- `GatewayClient.ets`：新增 `updateSessionFlags(action, sessionIds)`；HTTP 非 2xx 改为抛出
  带 `code` 的 `GatewayError`，App 可把 `workspace/session-active` 映射为本地化提示。
- `Index.ets`：
  - 接入 `MarkdownView / MarkdownBlockView / MarkdownInline`；最终助手消息与实时
    `LiveBubble` 共用；代码块保留语言标签与可复制文本，链接使用
    `UIAbilityContext.openLink` 打开系统浏览器，失败有 toast。
  - 删除工作区选择与工作区弹层相关状态/UI，新对话和兜底工作区统一通过
    `preferredWorkspaceId()` 取得。
  - 顶栏拆出 `SidebarHeader()`；搜索 `searching` 状态与 `sidebar-search` 焦点切换；
    多选状态与 `SelectionAction` builder。
  - 多选手势与动作：`selectionTargets()` 过滤可用 id、`applySelectionAction()` 调用网关，
    成功使用响应集合更新 `archivedSessionIds/pinnedSessionIds`；归档运行中先 toast 拦截。
  - 手动拖拽：`dragReorderEnabled()`、`sameDragRun()`、`handleManualDrag()`；移除
    行尾 chevron 与旧的邻接互换实现。
  - 行内状态修复：真机发现置顶/取消置顶后排序已更新，但 `ForEach` 保留子项继续使用旧
    `SessionListRow` 快照，导致图标残留/缺失。现在列表项直接读取 `@State` 派生的
    置顶、归档、运行与标题状态；行 key 追加分组模式，切换视图时缩进与组头立即重建。
  - 设置新增 `HelpPage()` 与“帮助与引导”入口；精简 Devices/Font/主设置说明。
- `I18n.ets`：六种额外语言新增 18 条界面词条，并更新归档点击提示（共 19 条），
  六张表各 150 个 key；中文/英文仍由 `t(zh, en)` 直接提供。

## 版本

- App `versionName: 0.2.0-alpha.3`、`versionCode: 2000002`；
- gateway 与 `GATEWAY_VERSION: 0.2.0-alpha.3`；协议仍为 v1 的向后兼容新增路由。

## 验收与边界

验证过程、真实 DSH 数据与未覆盖边界见
[verification-v0.2.0-alpha.3.md](verification-v0.2.0-alpha.3.md)。
