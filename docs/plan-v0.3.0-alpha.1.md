# v0.3.0-alpha.1 方案与实施说明

## 版本决定

本轮使用 **0.3.0-alpha.1**（App `versionCode: 3000001`），而不是 `0.2.0-alpha.4`：

- 会话/工作区的重命名、永久删除、归档工作区与未分组映射改变了移动端可写的数据模型；
- 多选升级为同时承载选择与手动拖拽的编辑模式，交互模型发生变化；
- Markdown 从占位式原生渲染改为按 DSH 排版与 token 重做，并加入代码复制；
- 图标更新到 DSHA-Image `v0.2.0-alpha.3`（柔和增强版）。

这不是 `0.2.0` 系列的补丁式增强，因此升 minor；协议仍是 v1 的向后兼容新增路由。

## 第一性原理与边界

1. **单一事实来源**：会话、标题、工作区注册关系、归档/置顶集合全部来自 DSH；App 只做
   薄客户端与即时视图更新。App 重启或刷新后以 `/v1/bootstrap` 为准。
2. **复用 DSH 能力，不绕过它**
   - 会话重命名：`sessionController.rename({ sessionId, title })`；
   - 工作区重命名：工作区实体 `setTitle(title)`；冲突检查覆盖所有已注册工作区；
   - 归档全部会话：核心 `workspaceRegistry.archiveAllSessions(workspaceId)`，原子拒绝运行中成员；
   - 删除工作区：核心 `workspaceRegistry.delete(workspaceId)`，只移除注册，目录/日志保留，
     会话进入 Ungrouped（`workspaceId: ""`）；
   - 永久删除会话、归档工作区：只调用已安装 `@michengai/dsh-archive-manager` 暴露在
     `workspaceRegistry` 上的 `deleteSession(sessionId)`、`archiveWorkspace({workspaceId})`；
     缺失时返回 503，网关绝不直接删文件或自行改归档文件；
   - 归档工作区列表：读取 overlay 的 `archivedWorkspacesReadOnly()`；`listWorkspaces`
     隐藏它，`listSessions` 同时排除其成员，而不是把它们错归到 Ungrouped。
3. **失败安全、可逆**
   - 永久删除与归档工作区在 App 中先弹确认；删除会话标题明示两端永久移除；
   - 运行中的会话拒绝归档/删除；工作区内有运行中会话时拒绝 delete/archive-all；
   - 默认“移动对话”工作区可重命名，禁止归档/删除，避免新对话默认落点失效；
   - 工作区删除保留目录与原转录；DSH 关闭/缺失 Archive Manager 时对应动作 503 且原状不变。
4. **没有新增模型能力、插件管理、文件浏览或权限面**。协议新增的动作仍由设备令牌鉴权；
   网关不保存模型 Key。

## 网关

`gateway/src/gateway.js` 增加：

| 路由 | DSH 调用 |
|---|---|
| `POST /v1/sessions/:id/rename` | `sessionController.rename` |
| `POST /v1/sessions/:id/delete` | Archive Manager `deleteSession` |
| `POST /v1/workspaces/:id/rename` | 工作区实体 `setTitle` |
| `POST /v1/workspaces/:id/archive-all-sessions` | `registry.archiveAllSessions` |
| `POST /v1/workspaces/:id/archive` | Archive Manager `archiveWorkspace` |
| `POST /v1/workspaces/:id/delete` | `registry.delete` |

- `listSessions()` 保留没有工作区的可见顶层会话并返回 `workspaceId: ""`，同时跳过属于
  已归档工作区的会话；`listWorkspaces()` 过滤归档工作区并使用可见列表推导 `parentId`。
- 统一注册表错误映射：`WorkspaceActiveSessionError` → 409 `workspace/session-active`，
  `WorkspaceActiveSessionsError` → 409 `workspace/sessions-active`，
  `WorkspaceArchivedSessionPinError` → 409 `sessions/archived`，未知会话 → 404；
  Archive Manager 能力缺失分别映射为 503 `sessions/delete-unavailable`、
  `workspaces/archive-unavailable`。
- 工作区名称冲突、空标题、默认工作区保护均有明确的 4xx 错误，不静默忽略。
- 测试 fake 增加 rename/delete/workspace 管理方法与归档工作区读接口，覆盖真实有效载荷、
  空/重名标题、运行中拒绝、归档过滤、未分组映射、批量归档原子失败、503 降级。

## App：编辑模式与菜单

### 编辑模式

- 入口仍是侧栏顶部的多选图标，进入后顶行交叉淡入并平移到“选择对话”或
  “已选择 N 个对话”+“退出编辑”；不再保留旧的“取消 / 全选 / 清除”三栏。
- 底部设备栏在编辑态原地替换为两条细线分隔的选项槽：`置顶/取消置顶` 与
  `归档/取消归档`；未选中、选择集合不支持该动作或操作进行中时禁用并降低不透明度。
  不再有单独的底部滚动动作条或胶囊按钮。
- 会话行首选择容器宽度在 0 与 24vp 间动画，行内容右移让位；正常态/编辑态的行高与
  列表纵向位置保持相同（真机 UI 边界核验）。选择行使用 `selectedRowBg`。
- 所有编辑态标签由选中会话的归档/置顶状态即时派生；操作成功后退出编辑并重新同步。

### 长按拖拽

- 仅当 `编辑模式 && 手动排序 && 非搜索 && 非操作中` 时，`ForEach.onMove` 才启用。
- 实现中发现：`ForEach.onMove` 在首次渲染为 `undefined` 后，后续状态改变不会可靠地
  重新挂载回调。因此 List 内按条件创建两份 `ForEach`：可拖拽分支挂 `.onMove(handler,
  eventHandler)`，不可拖拽分支完全不挂。进入/退出编辑或切换排序时整个 ForEach 重建，
  回调才真正生效。这也意味着 App 启动时处于普通状态不会误启用拖拽。
- 原生 `.onMove` 负责长按起拖、浮起跟随、占位/让位间隙、边界自动滚动与取消回弹；
  两个参数的重载提供 `onLongPress / onDragStart / onDrop`。用这些回调维护
  `draggingRowKey`，行增加 1vp accent 边框、1.025 倍缩放、阴影与更高 zIndex 作为激活
  反馈；`onDrop` 或触摸抬起会清理。未加入震动权限/触觉（可选增强）。
- `handleManualDrag` 仍执行组内/置顶分区/未归档校验并写回本机手动顺序；不合法落点不改
  数据，由系统回弹。工作区行、跨工作区、跨置顶分区、归档会话都不会被接受。

### 行菜单、弹层与工作区

- 普通状态下长按会话行（420ms 自定义计时器，移动超过 12vp 取消）或点击**活动行**右侧
  的普通三点，打开 `bindPopup` 菜单。菜单锚定在行右侧的 28vp 锚点，靠近底部时从上方
  弹出、否则从下方弹出。活动行图标不再是带圆圈的省略号。
- 会话菜单：重命名、置顶/取消置顶（归档会话不显示）、删除（危险色）。
- 工作区菜单：重命名、归档所有会话、归档工作区、删除工作区（危险色）。只有实际注册的
  工作区有菜单；Ungrouped 没有。
- 工作区/树模式中所有已注册工作区（包括暂无会话的文件夹）都显示文件夹行；未归属/被
  删除工作区留下的会话集中在“未分组”文件夹下。工作区标题行新增仅视觉的
  `folder_badge_plus`（添加工作区）图标。
- 重命名弹层包含已有标题输入框、保存/取消/错误信息；位于屏幕上方的 72vp 起始处，避免
  横屏软键盘遮住操作按钮。删除/归档确认弹层复用同一套圆形遮罩与双列底栏；支持错误
  文案留在弹层内、处理中禁用。
- 可逆操作成功后按 DSH 刷新：会话重命名即时更新侧栏与顶栏；删除活动会话或归档当前
  会话会关闭到空白新对话；删除工作区后同一会话以新的 `workspaceId` 留在未分组。

## Markdown

`ui/Markdown.ets` 仍是零依赖 ArkTS 解析器，`Index.ets` 的 builder 按 DSH
`MarkdownText` 的 CSS 量级重做：

- 正文 14/24；h1 21/30、h2 19/28、h3 18/26 粗体，h4–h6 14/24 中等偏粗；
  标题顶部 32/16vp，其他块 16vp，引用底部 0，水平线 32/16；用解析阶段计算 `gapTop`
  模拟 CSS margin 折叠。
- 列表合并为真正的列表块（顶层缩进 + 6vp 项间距）、任务列表复选框、引用 2vp 左线
  +14vp 内边距；表格 13/22、无外框、表头中等字重、单元格上下 10vp/左右 12vp
  （首列左 0、末列右 0）、按列内容估宽并从左对齐横向滚动；支持 GFM 对齐。
- 围栏代码块：语言栏 11/18 与正文 11/19 等宽字体、圆角深/浅色 token、Shiki 同款
  配色。内置轻量词法高亮覆盖 TS/JS、JSON、Shell、Python；其余语言按纯文本显示。
  语言栏右侧“复制 / 已复制”按钮通过 HarmonyOS pasteboard 写入，不含 HTML/脚本。
- 内联代码 0.875em、DSH 浅/深色背景；链接默认无下划线、加粗/斜体/删除线/粗体内联
  嵌套沿用；显式链接、`<https://...>` 与 GFM 裸 http(s) URL 可点击，统一经系统浏览器。
- 解析新增移动端必要的任务列表和表格对齐，不执行原始 HTML、不加载远程图片。

原生实现不会声称等同于 DSH 的完整 web 栈：KaTeX 公式、脚注、全语言 Shiki、精确的
列宽算法与 hover/focus 交互仍不包含在 alpha.1。

## 图标与版本

- `docs/assets/dsha-image-app-icon.svg` 与 DSHA-Image 源 `v0.2.0-alpha.3` 逐字节一致（SHA-256 相同），
  再将同一 1024 viewBox 矢量稿栅格化为 AppScope 432×432、Ability/启动 216×216 PNG。
- App、gateway 版本统一为 `0.3.0-alpha.1`；App `versionCode: 3000001`。
- 六种额外语言新增 44 个界面 key（初版 32 个 + 审查后补的错误/无障碍文案 12 个，
  每种 194 个），保留既有翻译不变。

## 验证计划

- `node --test --test-isolation=none test/*.test.mjs`：28 项；
- hvigor 构建签名 HAP 并安装到 API 26 平板；
- 真机执行编辑模式、手动拖拽、会话菜单、重命名/删除、工作区菜单与四类动作、
  Ungrouped、Markdown 示例与代码复制；观察 App 与服务端刷新结果；
- 测试结束后还原手动顺序/标题、删除临时验证工作区和会话、撤销临时设备令牌，重载最终
  网关并移除临时验证接口；不提交截图与任何设备标识。
