# 架构

```text
HarmonyOS App (ArkTS / ArkUI)
  │  HTTP/1.1 REST + NDJSON 流（局域网 http://电脑IP:17890）
  ▼
dsh-harmony-assistant-gateway
  DSH Host 插件，运行在 DSH 进程内
  ├─ 设备配对、令牌鉴权、本机管理页
  ├─ 工作区树/归档/置顶元数据、会话列表/新建、prompt/cancel、会话与工作区管理
  ├─ 只读目录名浏览、工作区多文件夹编辑、对话预设/模型/权限目录与切换
  ├─ 审批应答器（approval/request）→ 手机待审批队列
  └─ sessionController.follow → Timeline → 移动端时间线帧
  ▼
DSH Runtime：模型、工具、技能、MCP、内置/插件会话、审批
```

## 电脑侧：DSH Host 插件

- 包名 `dsh-harmony-assistant-gateway`，入口 `src/index.js`，声明
  `inject = ['sessionController', 'workspaceRegistry']`。
- 作为 DSH 本地 bundle 安装后，插件在 `ctx.effect` 内启动一个 Node HTTP 服务，
  卸载时关闭所有流和服务器。
- 没使用 DSH 自带的 Web 远程 API。原因是那套接口服务于浏览器客户端且暴露
  Remote 方法全集；本插件只向外提供手机需要的窄接口，内部再调用 DSH 的会话/工作区服务。
- 首版网关默认监听 `0.0.0.0`，供同一局域网的手机/平板访问；只想本机访问时把配置的
  `host` 设回 `127.0.0.1`。端口、移动端工作区目录、工作区标题、状态目录都可配置。
- 设备在 App 内断开时调用认证接口 `/v1/device/revoke` 撤销自身令牌；电脑管理页
  也只能从回环地址打开、显示配对码并撤销任意已配对设备。
- 语言和外观通过 DSH Host `settings` 服务复用 `locale.preference` 与
  `ui-theme.preference`；端点只暴露允许字段并带 revision 校验。DSH 客户端插件自己管理
  这些 namespace 的真实值和版本；网关不读写 DSH 配置文件，也不透传通用设置接口。
  网关的 HTTP 回调继承插件加载时的 HMR 异步上下文；配置写入前会退出该上下文，避免
  DSH 的配置事务嵌套错误。
- 语音输入起步：`GET /v1/speech/catalog` 与 `POST /v1/speech/transcribe` 封装 DSH
  `speechController`，只接受设备令牌；转写不写会话事件，DSH 未提供语音服务时 503。
- 移动端审批：网关监听 DSH `approval/request` waterfall，将待审批请求放入内存队列，
  通过仅设备令牌可用的 `GET /v1/approvals` / `POST /v1/approvals/:id` 供 App 查询与决定。
  手机与电脑都是应答者，先决定者生效；只接受 `allowed-once` 与 `rejected`，不自动批准。
  网关停止或请求被取消时，挂起项按 `cancelled` 收尾。启动时若发现 DSH 归档管理器重载后
  遗留的已关闭归档域缓存，只清除该项缓存以便重新打开归档域。App 把待审批请求渲染为当前
  会话对话流内的卡片：橙色“等待审批”标题条、工具名与原因、右下角“拒绝 / 允许一次”
  按钮，不再生成“等待确认”提示，也不使用全局模态弹窗。
- 运行中发送：`POST /v1/sessions/:id/prompts` 透传 DSH `prompt` 的 `queue` / `steer` 模式；
  网关仍按模式透传，插话加入当前回答并在当前步骤结束后处理。App 改为在本机维护当前会话的
  排队列表：运行中且输入框有草稿时，发送/停止键切换为发送箭头，点按后加入本地队列并变回
  停止方块；队列项可编辑、删除，或用箭头立即以 `steer` 发送；当前轮结束后 App 逐条以
  `queue` 模式发送首项。排队项不提前发给 DSH，因此可以编辑；队列非空时阻止切换会话或
  新建对话，避免把消息发到错误会话。
- 受限插件管理：`GET /v1/plugins` 仅返回插件包名称、本地化标题/说明、版本、启用状态、
  是否官方/实验性/已安装/可移除及行数，不返回本机路径或安装凭证；实验性由 DSH
  `@deepseek-ai/dsh-official-bundles` 的 `EXPERIMENTAL_BUNDLES` 判定，网关运行时优先读取
  DSH 安装包（失败时回退到 DSH 0.4.0-rc.2 的镜像集合）；`POST /v1/plugins/bundle` 仅调用
  DSH `pluginManager.setBundleEnabled(name, enabled)` 启停 bundle，不暴露安装、移除、更新、
  版本豁免或配置编辑。列表按 DSH 插件页同款条件过滤 `HIDDEN_BUNDLES`、未启用且未安装且
  不可见默认项；App 的“已安装”取非官方包，“实验性”取官方包，“内置”显示网关镜像的
  DSH 客户端插件项（只读）。“内置”项来自客户端 `plugins.item` slot，主机插件管理器无法枚举，
  因此只做静态镜像。两者都要求设备令牌。
- 状态目录默认 `~/.dsh/harmony-assistant-gateway/`，只保存配对码、设备名称、
  令牌的 SHA-256 摘要和最后活动时间；不保存明文设备令牌。
- 移动工作区默认 `~/DSH/mobile-chat`，启动时若不存在则创建并调用
  `workspaceRegistry.create(path, '移动对话')` 注册到 DSH。它不是 `.dsh` 的子目录，
  也不会与会话日志/凭据混在同一目录。
- DSH 0.4 起工作区不再持有 `path`，改为拥有一个环境并指向默认目录；网关从
  `environments.mainDirectory(workspace.defaultEnvironmentId)` 取得目录，会话归属
  只按 `workspace.sessionIds` 记账，不再用 `cwd` 推断。会话创建和任务按 `workspaceId`
  关联工作区，工作区允许同名因此不再做标题冲突拦截。
- v0.3 的会话永久删除与工作区归档不重写 DSH 存储：会话删除在 DSH 0.4 已有核心
  `workspaceRegistry.deleteSession`；工作区归档调用 `@michengai/dsh-archive-manager`
  的 overlay（`archiveWorkspace` / `unarchiveWorkspace` / `archivedWorkspacesReadOnly`）。
  插件 1.12.2 仍兼容并会接管其 `deleteSession` 清理。缺少该 overlay 时工作区归档
  返回 503，列表按无归档工作区处理；核心的重命名、归档全部会话、删除工作区仍由 DSH
  自己完成。

## 手机侧：原生 App

- 单模块 ArkTS Stage 工程 `app/entry`，bundleName 暂定
  `com.dshharmonyassistant.app`，显示名 `DSHA`。
- 页面：首次配对/连接页、宽屏侧栏 + 对话区（窄屏抽屉）、全屏设置（多设备、新对话默认、
  Language / Appearance / App icon / Font size、关于、帮助与引导）和视图选项、
  对话选项、编辑工作区、文件夹浏览等弹层。
- 业务状态集中在 `pages/Index.ets`；网络客户端在 `service/GatewayClient.ets`；
  偏好存储 `service/LocalStore.ets`；协议/视图模型 `model/Models.ets`；
  原生 Markdown 解析在 `ui/Markdown.ets`。
- App 不包含任何模型 API 地址或 Key；只持有一个设备令牌与网关地址。
- Language / Appearance 是 DSH 偏好的客户端视图；App 的界面文案与视觉 token 仍是本地资源。
  Font size / Follow system、设备令牌、服务器地址、布局状态与新对话默认项是本机设置，
  不写回 DSH。
- v0.1 的本地语言/外观只在首次成功读取 DSH 后迁移一次（DSH 已有显式值优先），随后删除；
  旧网关或无共享 namespace 时继续本地回退。
- 会话列表的 `Group by`（工作区 / 工作区树 / 单一列表）、`Order by`（手动 / 最近更新）
  和 `Filter sessions`（隐藏已归档 / 全部 / 仅已归档）沿用 DSH 视图语义，是本机视图设置；
  新对话的默认工作区、预设模式、权限与模型由设置的“新对话默认”决定（未设置或失效时
  回退 DSH 默认），也可在输入区为当前新对话临时覆盖。
  侧栏以文件夹行显示全部已注册工作区（含空工作区），并把删除工作区后或无归属的会话
  归入“未分组”；
  归档工作区及其会话由网关从列表排除。归档、置顶集合和工作区父子关系由网关从
  `workspaceRegistry` 读取；归档会话只读，可在 App 内取消归档后重新打开。
- **工作区是真正的文件夹**：`工作区` 模式点击文件夹行展开/收起它的会话；`工作区树`
  模式子工作区相对父工作区逐级缩进；每个工作区下的会话文字与该工作区文字起点对齐，
  不再额外右移。折叠父节点会隐藏整棵子树。`单一列表` 不显示工作区行但全部会话保留
  同一个 24vp 缩进槽。会话行的状态圆点位于这个槽内，不在标题前插入/消失。折叠状态
  保存在 LocalStore。
- **添加工作区**：顶行右侧 folder-plus 直接进入图形化文件夹浏览器（不再先显示路径
  表单）。选择“选择此文件夹”后才打开确认弹窗填写可选标题并提交；编辑工作区里的
  “浏览”仍可从当前输入路径打开浏览器。添加走 `POST /v1/workspaces` → DSH
  `workspaceRegistry.create(path, title?)`。目录必须已在电脑存在；网关不创建目录、
  不写文件内容，重复目录返回已有 DSH 工作区。添加成功后刷新 bootstrap，两端可见。
- **浏览电脑文件夹**：`GET /v1/fs/directories` 返回当前目录的绝对路径、父目录、根快捷项
  和子文件夹名（不含文件内容与文件读取），单次最多 500 项；仅接受绝对路径。浏览器从
  主目录打开，上一级/根/子文件夹逐级导航；**顶部路径可点击**进入直接输入模式，输入
  绝对路径后按“前往”/回车打开目标目录，失败时保留原目录并显示错误。打开浏览器时清除
  输入焦点以收起键盘。
- **编辑工作区**：工作区长按菜单的“编辑工作区”弹窗同时编辑标题和文件夹列表。第一个
  文件夹是 DSH 环境主目录；非默认工作区可把其他文件夹设为主文件夹，可添加/移除文件夹。
  保存走 `POST /v1/workspaces/:id/edit` → 环境 `setResources`（有序目录资源）+ 标题
  `setTitle`；标题写入失败时回滚目录。默认“移动对话”工作区的主文件夹固定，避免网关
  重启后找不到默认工作区而另建。
- **对话选项**：`GET /v1/options` 从 DSH 读取 Agent 预设目录、权限预设目录、模型目录和
  默认模型。App 的“新对话默认”将工作区、预设、权限、模型保存在本机并在新对话中优先
  使用；失效项回退 DSH 默认。新对话创建时可传 `agentPreset`、`model`、`permission`，
  网关先按目录校验再
  `sessionController.create`；创建成功后应用会话权限与模型，失败时清理临时会话。
  已有会话可通过 `POST /v1/sessions/:id/model`（`sessionController.selectModel`）和
  `POST /v1/sessions/:id/permission`（`permissionPresets.setPreset`）切换；App 对
  “完全访问 / 自动审查”先要求二次确认。模型选择由 DSH 官方 API 记入会话并按 DSH 约定
  更新默认模型，App 不保存 Key。
- **编辑模式**取代多选：编辑图标进入后顶行显示选择数 + 叉号退出，底部设备栏原地变成细线分隔的
  `置顶/取消置顶` 与 `归档/取消归档` 两个自适应槽位；标题栏和底部栏在原位置先淡出旧内容、
  再延迟淡入新内容，不再横向或纵向滑动。对话行内容整体右移（置顶行保留隐藏的图钉槽位，
  用较小位移与普通行对齐到同一位置），列表行高与位置不变；行首选择圆圈是固定位置的
  叠加层，在内容移动后延迟淡入，不用宽度变化挤开文字。手动排序下编辑模式会切换到可
  拖拽的 `ForEach.onMove` 分支并重建行；行位移、圆圈和隐藏图钉由独立视觉相位驱动，
  在分支切换后的下一帧再翻转，避免动画被重建打断。编辑模式中仍可批量调用
  `/v1/sessions/actions`。
- 工作区手动顺序另存本机 `workspaceManualOrder`，工作区视图与工作区树共用。编辑模式 +
  手动排序 + 工作区/工作区树时，工作区标题行挂 `.draggable(true)` 并写入 UDMF 纯文本；
  长按由系统生成拖拽预览（`WorkspaceDragPreview`），同时用 `.allowDrop([PLAIN_TEXT])`
  接收投放。拖拽源与目标只有 `workspaceParentId` 相同时才高亮和接受，重排时按“移动到
  目标索引”只交换同级工作区在全局顺序中的位置，不修改 DSH 的 `parentId`，也不改变
  会话行已经使用的 `ForEach.onMove` 结构。工作区拖拽没有自动滚动；回到最近更新时同时
  清除会话与工作区手动顺序。
- 手动排序顺序保存在本机（与 DSH 浏览器端本地顺序一致）。只有编辑模式 + 手动排序时，
  原生 `ForEach.onMove` 才挂载。侧栏改为外层 `Scroll` + 每个工作区一个独立 `List`：
  工作区行在该 `List` 外作为父级，对话行只在所属 `List` 的 `ForEach` 中，原生拖拽只在
  该 `List` 内生效，所以工作区边界由组件结构保证；`List` 高度按对话行数计算并禁用自身
  滚动，外层 `Scroll` 负责侧栏滚动。工作区行与对话行保持原紧凑行距；组内仍按置顶状态
  夹紧，松手保留在边界行，未松手拖回可继续移动；单一列表视图不挂载 `onMove`。回到最近
  更新即丢弃手动顺序。拖拽反馈由系统动画 + `ItemDragEventHandler` 高亮/缩放/阴影组成，
  不含自定义浮层或触觉。
- 侧栏工作区分组的 `ForEach` key 包含组内会话 key、标题与运行/归档/置顶状态，删除或归档
  会话后不会保留缓存行。
- 侧栏列表上下各有一条 18vp 的固定渐隐遮罩，内容 Column 上下各预留同高留白；遮罩不
  依据滚动状态显隐，停住时首尾行完整可见，滚动时内容自然进入遮罩淡出。
- 普通状态长按会话行或活动行尾三点，或长按工作区文件夹行，打开行右侧 `bindPopup` 菜单。
  会话支持重命名、置顶/取消置顶、永久删除；工作区支持编辑工作区、归档所有会话、
  归档工作区、删除工作区。编辑、重命名与归档/删除全部委托 DSH/Archive Manager，成功后以返回的权威集合
  与刷新结果更新界面，不维护第二套名称或归属。行内状态从 @State 集合实时计算。
- 思考与工具采用 DSH 式轻量 disclosure 行：实时思考显示标题+首行摘要，展开看全文；
  工具行显示名称、参数摘要、状态，展开看参数/结果。历史快照只含 DSH 持久化的工具与
  最终文本，不包含思考正文。消息列表的 `ForEach` key 包含可变展示字段，确保工具从
  进行中更新为完成时立即重绘。
- 助手最终回答和实时文本使用原生 Markdown 渲染，排版/间距/token 对齐 DSH：
  14/24 正文、21/19/18/14 标题、13/22 对齐表格、11/19 代码块与语言栏、复制按钮、
  TS/JS/JSON/Shell/Python 轻量高亮、任务列表、引用和 GFM 自动链接；链接用
  UIAbilityContext.openLink 交给系统，不执行 HTML，图片语法降级为安全链接。
- 对话显示项把连续 `tool` 项聚合为一条“已完成，用时…”过程行；工具 run 后紧跟
  `assistant` 时生效，默认折叠，点击展开原 `ToolTraceRow`，分隔线之后继续显示回答。
  列表滚动离开底部时显示回到底部按钮。
- 侧栏顶行为“工作区”+（仅图标）添加工作区 + 搜索/视图选项/编辑三个图标。搜索框
  按需替换该行并请求焦点；编辑态显示选择数、退出编辑，底部两槽按选择自适应并禁用
  无效动作。新对话的工作区/预设模式入口位于空对话页插画下方，与插画作为一组在
  TopBar 和 Composer 之间的可用区域居中，仅以图标 + 字样呈现，无胶囊背景；已有对话
  不显示这两个草稿入口。输入框下方一行依次为 +、权限图标 + 字样、模型 + 字样、
  发送/停止键：权限贴近 +，模型贴近发送键，同样没有胶囊背景。运行中无草稿时显示停止
  方块；有草稿时同一个按钮切换为发送箭头，点按加入本机排队后变回停止方块。四项点击后打开底部选择
  弹层；已打开的对话只显示当前会话的模型与权限。新对话默认在设置的“新对话默认”页管理。
- 对话选项小图标的 SVG 源在 `DSHA-Image/icons/`（16×16 视口，图形来自电脑端 DSH
  客户端），由 `DSHA-Image/scripts/export-glyphs.py` 生成主仓库的 `ui/DshGlyphs.ets`；
  主项目不手工修改路径。App 用 ArkUI `Shape/Path` 按主题描边或填充：权限四种盾牌（勾、
  铅笔、感叹号、A）、打开的文件夹与预设三节点图标。文件夹图标在所有表示工作区的位置统一使用（侧栏工作区
  标题、工作区拖拽预览、工作区选择器及选项、默认工作区设置项与归档工作区菜单）；模型与
  推理等级入口和预设模式弹层内不显示图标，各入口没有下拉箭头。菜单、搜索、编辑、删除、
  置顶与箭头等系统符号由 HarmonyOS `SymbolGlyph` 提供，不在 DSHA-Image 中重绘。
- 应用图标来自 `DSHA-Image/` 目录的 Light / Dark 矢量源
  （`DSHA-Image/DSHA-Image.light.svg` / `DSHA-Image/DSHA-Image.dark.svg`）；`app.json5` 的 `alternateIcons`
  声明 Light/Dark 两个备用图标，设置页“应用图标”通过 `bundleManager.setAlternateIcon`
  切换桌面/应用列表图标，选择保存在本机。详见 [应用图标](app-icon.md)。
- **空对话页插画**：没有消息、未运行且无实时正文/思考时，对话区可用区域中央显示
  透明底 DSHA-Image 太阳与鲸鱼（160 × 168vp；深色 0.55 / 浅色 0.82 不透明度），替代该
  分支原来的 `BrandMark` 与“想从哪里开始？”标题；`BrandMark` Builder 继续由启动/
  配对页使用。空态新对话草稿在插画下方 8vp 显示 `NewChatSelectors`（工作区/预设），
  插画与入口由同一个居中 `Column` 作为一组布局；仅有 `activeSessionId` 为空的草稿显示
  入口。`dark()` 选择对应主题的 PNG；对话区仍使用原主题画布，不铺整页背景，也不添加
  底板、边框或阴影。有消息或生成中时不渲染插画。详见
  [对话空态插画](chat-artwork.md)。
- **图像素材目录 DSHA-Image**：`DSHA-Image/` 是主仓库内的图像素材目录，负责应用图标、
  空对话插画与后续图像任务的矢量源、预览和版本记录。所有应用图标的源文件与设计迭代都
  集中在 `DSHA-Image/`，其他位置不保留矢量源副本，只在 `app/` 打包运行所需 PNG 并保留
  图标切换/集成代码。更新图像时修改该目录中的源、导出运行 PNG，并随主仓库一起提交。
  文档与设置页说明中的图像品牌统一为 DSHA-Image，应用启动器显示名仍为 DSHA。
- **可调分栏宽度**：宽屏（`viewportWidth ≥ 840vp`）时根 `Stack` 在侧栏与对话页的
  边界叠加 `PaneResizer`：16vp 透明命中区不占布局宽度；空闲时不渲染可见子节点，
  只有 `Sidebar` 原有的 1vp 主题分界线；`resizingPane` 为真时才在中央显示
  4 × 48vp 的 accent 圆角握柄，结束/取消即移除。`PanGesture` 以拖动起始宽度加
  `event.offsetX` 更新侧栏宽度，范围 270–440vp（最小宽度复用默认宽度常量），并按
  `viewportWidth - 420 - 16` 收紧上限，为对话页保留空间。拖动结束时把整数 vp
  保存到 App 本机 `sidebarWidth`；取消恢复起始值；初始化忽略空/非法/非正数并回退
  270vp，窗口尺寸变化只在显示时夹紧（历史低于 270 的保存值按 270 显示，下次拖动
  结束时写回）。已保存宽度重启保留，窄屏抽屉固定 270vp 且不渲染分隔条；宽屏侧栏收放用
  `animateTo` 同步做 320ms 的宽度收放与整栏水平位移，让整个侧栏滑出/滑入；对话区占据
  剩余宽度并保持居中，随分栏宽度平滑伸缩（拖动调宽不经过该动画）。窄屏抽屉用同一动画
  平移整个面板，对话区同时向右推、关闭时拉回，遮罩固定并淡入淡出；
  `PaneResizer` 的辅助功能标签为“调整对话列表宽度”。
- **模型设置页**：设置新增模型页，数据来自 `settingsController.describe()`、
  `llm.listConfigurableProviders()`、`llm.listProviders()`、`credentialsController.describe()`
  与 `modelController.catalog()` 的归一化快照。读取只返回凭据状态与脱敏预览；
  写入使用 `model-channel-key.pem`（RSA-2048，0600）签发的单次挑战，载荷以
  AES-256-GCM 加密、随机密钥由 RSA-OAEP-SHA256 包裹；App 首次见到公钥即固定指纹，
  变化时停止写入。网关只调用 DSH `settings` / `credentials` / `llm` 服务，不直接
  改 profile 文件，也不记录密钥。辅助模型保存 `{ provider, model, reasoningEffort? }`，
  App 先选模型再按模型可用等级选择推理强度（含默认）。

## 协议

完整的 REST + NDJSON 帧定义见 [protocol.md](protocol.md)。原则：

- 用同一台 DSH 的会话与工作区，不另建会话存储；
- 上层是适合手机渲染的归一化时间线，而非直接透传 DSH 内部事件；
- 未知事件忽略，未知工具以通用过程行显示，保持“安装的插件不把流弄崩”；
- 归档/置顶写接口只接受白名单动作与 1–500 个会话 id；管理路由是具名动作，不暴露通用
  注册表或任意方法调用。归档运行中、置顶已归档、归档/删除默认工作区均被拒绝；
  会话删除和工作区归档只在 Archive Manager overlay 存在时可用，固定返回可本地化错误码；
- 每次打开/重连流都先发送完整快照，随后发送带 `seq` 的时间线增量；
- 首版流是 `application/x-ndjson` 长连接（每行一个 JSON 帧），不是浏览器 SSE
  的 `data:` 包装，也不依赖 WebSocket。

## 权限与安全边界

| 边界 | 处理 |
|---|---|
| 设备配对 | 8 位配对码 + 每设备随机 256-bit token；错误次数限流；可在本机管理页撤销 |
| 管理页 | 只有回环地址（127.0.0.1 / ::1）可以打开；不对局域网暴露配对码 |
| 公网 | 首版无公网入口；只支持局域网或本机 |
| 模型凭据 | 只在电脑 DSH 的凭据存储中；App、插件状态文件均不保存 |
| 工具权限 | 仍由 DSH 的预设、沙箱和审批策略决定；移动端并未获得额外工具权限 |
| 工作区 | DSH workspace 是归类与工作目录，不是权限沙箱；学习只读需后续预设约束 |
| 文件夹浏览 | 仅认证设备可调用；只返回绝对目录路径与子文件夹名，上限 500 项；不返回文件内容、不读取文件、不提供写入或删除 |
| 工作区编辑 | 多文件夹/主文件夹仅通过 DSH 环境资源写入；默认工作区主文件夹固定；无权限时 503/400，不直接写 DSH 配置 |
| 对话选项 | 只接受 DSH 目录中当前可用的预设、模型和权限；模型 Key 与凭据始终只在电脑 DSH；危险权限在 App 二次确认 |
| 会话置顶/归档 | `pin/unpin/archive/unarchive` 白名单；归档运行中拒绝，置顶已归档拒绝 |
| 会话删除 | 仅具名 `/v1/sessions/:id/delete`；调用 Archive Manager 的 `deleteSession`，拒绝运行中会话；无插件时 503，绝不直接删文件 |
| 工作区管理 | 重命名用核心 `setTitle`，归档全部会话用原子 `archiveAllSessions`，删除仅移注册并让会话进 Ungrouped；默认工作区受保护。归档工作区依赖 Archive Manager，App 不提供恢复入口 |
| 工具审批 | 电脑端与手机端先到先得；只允许“允许一次”或“拒绝”，不提供永久允许与自动批准；待审批列表与决定接口仅已配对设备可用 |
| 图片 | App 选图后转 base64 经局域网发给网关，再由 DSH attachment 服务持久化 |
| 共享偏好 | App 只能读写白名单内的 `language` / `appearance`；不含其他 namespace、模型凭据或完整配置 |

## 已知边界

- 预设模式仅在新对话创建时选择；已打开且已开始的会话保持 DSH 记录的预设，不能从 App
  中途切换 Agent 预设（DSH 本身也会固定已开始会话的预设）；
- 设置的“新对话默认”是 App 本机偏好，不写入 DSH 的默认配置；但新对话实际创建时，
  模型选择仍经 DSH `selectModel` 并按其约定更新 DSH 默认模型；
- 手机端审批依赖网关在线与 App 前台轮询；网关离线时审批只能在电脑端完成，App 在后台时
  不会显示审批卡片，回到前台后仍挂起的请求会在对应会话中显示；
- 图片历史重新打开时只显示“图片 × N”占位（本轮本地预览正常）；图片读取接口可以在后续加；
- 网关仅使用 Node 内置模块，无第三方依赖；App 只声明 `INTERNET` 权限与相册选择器。
- Markdown 为轻量自研解析器：不支持 LaTeX 公式、原始 HTML、脚注、全语言 Shiki 或自动
  加载远程图片；仅 TS/JS/JSON/Shell/Python 有高亮，其余语言纯文本；表格在横向滚动容器中渲染。
