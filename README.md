# dsh-harmony-assistant

DSH 的 HarmonyOS 原生助手。电脑上的 DeepSeek Harness 负责模型、工具、工作区和会话，
手机与平板通过局域网里的窄网关接入，延续 C 端聊天 App 的使用方式。

当前 App 是 **v0.7.0-alpha.17**，配套网关是 **v0.7.0-alpha.17**（DSH `0.4.0-rc.1`）：在 v0.1.0 的局域网配对、共享会话、文字/图片对话、
流式回答、新对话与停止生成之上，语言与外观沿用 DSH 的共享偏好；本版把多选升级为
编辑模式，加入与 DSH 两端同步的会话/工作区管理、文件夹式工作区、按 DSH 样式重做的
原生 Markdown 渲染，并让工作区真正成为可逐级展开/收起的文件夹。v0.5 增加图形化文件夹
浏览、可挂多个文件夹的“编辑工作区”、新对话的工作区/预设模式选择与对话权限/模型管理，
 以及 DSHA-Image Light / Dark 双图标和设置页切换；alpha.2 把输入区改为无胶囊的图标/字样布局，
 并把工作区、预设模式、权限、模型的默认值收进设置页；alpha.3 将空对话页原来的方框标志与
  “想从哪里开始？”替换为透明底 DSHA-Image 太阳与鲸鱼插画，随 Light / Dark 主题切换并柔化融入
  界面，不铺整页背景；alpha.4 将新对话的工作区与预设模式入口移到插画下方，让插画和入口
  作为整体在对话页居中，输入区不再保留这一行；alpha.5 为宽屏的对话列表与对话页增加
  可拖动分隔条，侧栏默认 270vp、可在 220–440vp 内调整并保存到本机；alpha.6 让握柄
  只在拖动时出现，并把侧栏最小宽度改为与默认值相同的 270vp，仍可加宽至 440vp；
  v0.6.0-alpha.1 在设置中加入对标 DSH Models 的模型页，可管理提供商、模型、端点、
  推理等级、重试策略与辅助模型，密钥经端到端加密只写不读；alpha.2 在归档状态异常时
  让列表读取降级并给出提示（写操作仍失败关闭），不再让 App 误判电脑离线；alpha.3
  加固了模型通道公钥校验、管理页 CSRF 与写入归档守卫；alpha.4 细化侧栏与模型页：
  添加工作区图标移到视图选项与编辑模式之间，长按菜单去掉箭头、改用目标行灰色圆角
  背景与柔和投影，侧栏列表上下边缘淡出，去掉列表与设置行分界线，设置行“模型与提供商”
  更名为“模型”，模型页合并添加入口并给所有提供商统一小箭头；alpha.5 关闭弹窗背景模糊
  材质消除深色圆角白边，并为行菜单加入极短的淡入/缩放与淡出过渡，避免弹出闪烁；alpha.6
  让设置“外观”弹窗也去掉模糊白边并加入同样的短过渡，把对话区的工作区、预设模式、权限
  入口统一为同类小弹窗；模型入口改为“模型 / 推理等级”两行，分别淡出切换到模型列表与
  当前模型可用的推理等级列表，选择后直接回写新对话草稿或当前会话；alpha.7 修复再次点击
  入口会重新弹出小弹窗的问题，统一对话行与工作区行的字号与颜色，去掉编辑模式拖动时的
  蓝色边框，并让“编辑工作区”弹窗去掉“工作区名称”标签、改用淡边缘线代替胶囊底色；alpha.8
  将编辑工作区文件夹改为连体胶囊组（含添加文件夹行、叉号移除、长按拖动排序），默认模型与
  辅助模型改用与对话一致的弹窗，标题旁显示预设模式，并处理拖动回弹、行文字动画、折叠动画、
  三点缩小、去掉设置齿轮与问号帮助图标等细节；alpha.9 把设置“新对话默认”的默认工作区、
  默认预设模式、默认权限也改为紧凑弹窗，与默认模型弹窗一致，并将帮助图标改为无圆圈的纯问号；
  v0.7.0-alpha.1 在设置中加入“插件管理”页，按 DSH 的 `official` 字段区分“官方插件”与“社区插件”，
  可查看电脑 DSH 的插件包并启用或停用（安装、移除、更新与配置仍只在桌面 DSH 完成）；
  alpha.2 进一步按 DSH 的 `EXPERIMENTAL_BUNDLES` 区分“实验性插件”组，并按 DSH 的
  `HIDDEN_BUNDLES` 隐藏内置包；alpha.3 将 App 显示名从 DSH 改为 DSHA；alpha.4 补全自动审查
  的移动端审批状态与结果提示，并新增语音输入网关接口（录音界面后续接入）；alpha.5 支持在手机上
  实时处理审批请求（允许一次 / 拒绝），与电脑端先到先得，并在网关启动时修复归档管理器重载后
  遗留的已关闭域缓存；alpha.6 把审批卡片放进对应会话的对话流，去掉等待提示，审批在各端平等处理；
  alpha.7 支持运行中继续发送：排队发送等待当前回答结束，插话发送加入当前回答处理；alpha.8 按
  DSH 实际插件页分组改为“已安装 / 内置 / 实验性”，辅助模型增加推理等级，编辑模式拖拽把允许
  区域限制在各自工作区并支持边界夹紧与松手回弹；alpha.9 恢复 ArkUI 原生拖拽的平滑手感；
  alpha.11 把侧栏改为每个工作区一个独立 `List`，工作区行在 `List` 外作为父级、对话行只在
  所属 `List` 内挂原生 `ForEach.onMove`，拖拽结构上无法跨工作区；边界处目标夹紧，
  松手停在边界行，未松手拖回可继续移动；alpha.12 调整侧栏列表渐隐、编辑模式切换和窄屏
  抽屉的过渡动画；alpha.13 按验收反馈把编辑模式标题和底部栏改为原位淡出淡入，对话行改为
  明确的右移后出现选择圆圈，修正手动排序下编辑模式切换重建列表导致的动画失效；宽屏
  侧栏整栏滑出/滑入、对话区在剩余区域居中伸缩，窄屏抽屉与对话区一起推拉；alpha.14
  把侧栏列表上下边缘改为固定渐隐遮罩，首尾预留同高留白，不再随滚动淡入淡出；alpha.15
  将对话流工具过程收进“已完成，用时…”折叠块并补回到底部按钮，重做审批卡片样式，
  运行中排队改为本机队列并支持编辑、删除与单条插话，输入框只用同一个按钮在停止与发送间
  切换，同时修复删除会话后侧栏残留缓存行；alpha.16 把拖拽排序扩展到工作区视图与工作区树
  中的同级工作区（不改变父子关系，不重排会话行），并按 DSH 电脑端的原始图形绘制权限盾牌、
  工作区文件夹与预设节点图标（模型与推理等级入口暂不显示图标）；alpha.17 把图像素材
  目录 DSHA-Image 并入主仓库，由它集中负责应用图标、空对话插画、权限/工作区/预设等
  图标，并把图像资源名、设置文案与文档统一为 DSHA-Image。

## 已经实现

- **DSH Host 插件**：`gateway/` 可直接作为本地 DSH bundle 安装，复用 DSH 的
  `sessionController`、`workspaceRegistry` 和真实模型/工具运行时会话。
- **局域网配对**：电脑本机管理页显示 8 位配对码和局域网地址；App 输入地址和配对码
  换取设备令牌，电脑只保存令牌的 SHA-256 摘要；在 App 里断开连接会同时调用
  `/v1/device/revoke` 撤销该设备令牌。设置中有**多设备管理**：列出所有已配对设备、
  标记当前设备、移除其他设备（带确认），并把刷新连接、断开重配对收在同一页。
- **共享工作区与会话**：从 DSH 动态读取工作区；新对话默认进入设置页配置的工作区
  （未设置时为网关默认“移动对话”），侧栏显示全部工作区（含暂无会话的文件夹）和未分组会话；手机、平板、电脑共用 DSH
  的同一批会话。**会话管理**：长按对话行或点活动对话行尾的普通三点，可从行靠右位置
  打开菜单执行重命名、置顶/取消置顶、删除。**工作区管理**：工作区以文件夹行呈现，
  长按可编辑工作区、归档所有会话、归档工作区、删除工作区。重命名、归档全部会话、删除
  工作区与永久删除会话委托 DSH 核心（0.4 起核心自带会话删除）；归档工作区复用已安装的
  `@michengai/dsh-archive-manager`。两端刷新后一致：删除工作区保留目录与记录，其中
  的会话归入“未分组”；归档工作区在 DSH 的归档管理器中恢复。**编辑工作区**弹窗同时管理
  名称和有序文件夹列表：一个工作区可以挂多个文件夹，第一个是主文件夹；非默认工作区可
  把任一个设为新的主文件夹，默认移动对话工作区的主文件夹固定。文件夹既可直接填路径，
  也可通过图形化文件夹浏览器逐级进入并选择。
- **可展开的工作区文件夹**：按工作区分组时，点击工作区行展开/收起它的对话，对话
  文字与所属工作区行的文字起点左对齐，前面的状态槽占据工作区图标的缩进位置；按
  工作区树分组时，子工作区相对父工作区逐级缩进，子工作区的对话文字与子工作区文字
  对齐，折叠父工作区会隐藏整棵子树；单一列表不显示工作区行，但所有对话保留同一个
  缩进槽并对齐。工作区行的开/合图标会随状态切换，展开状态保存在本机。
  对话的小圆点状态标记（运行中的对话）位于这段统一缩进槽内。
- **添加工作区**：侧栏右侧 folder-plus 直接打开图形化文件夹浏览器（只列目录名、不读
  文件）；点击顶部显示的路径进入直接编辑模式，输入绝对路径后可前往该目录。选择当前
  文件夹后再填写可选标题，调用 DSH `workspaceRegistry.create(path, title?)`，重复目录
  返回已有的 DSH 工作区，成功后两端同时出现。
- **新对话与对话选项**：新对话的工作区与预设模式入口位于空对话页插画下方，与插画作为
  一组在对话页居中，仅以图标 + 字样显示，没有胶囊背景；已有对话不显示这两个入口。
  输入卡片底部一行由左到右是 +、权限图标 + 字样、模型 + 字样、发送键，权限靠左
  贴近 +，模型靠右贴近发送键，同样没有胶囊背景。四项初始值都在**设置 → 对话 → 新对话
  默认**中配置（保存在 App 本机，失效时回退 DSH 默认）；新对话可在空态切换工作区与
  预设，在输入区切换权限与模型，已打开的对话可切换模型与权限。入口图标直接采用电脑端
  DSH 客户端的 SVG 图形（按 App 主题着色）：权限随当前模式显示对应盾牌——只读为盾牌 +
  勾、工作区内写入为盾牌 + 铅笔、完全访问为盾牌 + 感叹号、自动审查为盾牌 + A，权限弹层
  的每一行也显示同样的盾牌；工作区统一使用同一枚打开的文件夹图标（侧栏工作区标题、拖拽
  预览、工作区选择器及其选项、默认工作区设置项）；预设模式入口为三节点连线图标。
  模型与推理等级入口暂时不显示图标；预设模式弹层内的选项也不显示图标。入口只显示图标
  与字样，没有下拉箭头。选项由 `/v1/options`
  从 DSH 的预设、模型目录和权限目录实时读取；切到“完全访问”或“自动审查”前弹出
  二次确认；改动即时写回 DSH 会话。
- **运行中发送**：DSH 正在回答时仍可输入；输入框右下角的停止方块在出现草稿时切换为发送
  箭头，点按把消息加入输入框上方的本机排队。每条排队可编辑、删除，或用箭头立即插话发送；
  草稿清空后按钮变回停止方块。当前回答结束后队列按顺序逐条发送。插话消息加入当前回答，
  本地气泡显示“插话请求已发送”。排队只属于当前会话，有排队消息时会阻止切换会话或新建对话。
- **DSH 视图选项**：侧栏可按 `工作区 / 工作区树 / 单一列表` 分组，按
  `手动 / 最近更新` 排序，按 `隐藏已归档 / 全部对话（含已归档）/ 仅已归档` 筛选。
  工作区划分优先于置顶，置顶优先于所选时间/手动顺序；会话手动顺序、工作区手动顺序与
  视图选项都保存在本机。
- **编辑模式**：顶部编辑图标进入后，顶行平滑变为“选择对话 / 已选择 N 个对话”
  与右侧叉号退出键，旧标题先原位淡出、新标题随后原位淡入，列表不改变纵向位置；对话行先
  平滑右移让出位置，选择圆圈稍后出现；底部设备栏先原位淡出，编辑操作栏随后淡入，变成
  `置顶 / 取消置顶` 与 `归档 / 取消归档` 两个由细线分隔的自适应选项，未选择时变暗，
  不再增加额外操作区、不使用胶囊。仅在**编辑模式 + 手动排序**下，长按对话可拖拽排序：
  沿用 ArkUI `ForEach.onMove` 的原生浮起、跟随、让位间隙、边界自动滚动与取消回弹，
  并用长按高亮边框、轻微放大与阴影强化反馈；侧栏按工作区渲染为独立 `List`，工作区行在
  `List` 外作为父级，对话行只在所属 `List` 的 `ForEach.onMove` 中，原生拖拽只在该 `List`
  内生效，因此不会越过工作区；组内再按置顶状态限制，目标位置夹紧到边界，松手保留在边界行，
  未松手拖回允许区域可继续移动。工作区行与对话行之间保持原来的紧凑行距。工作区视图与
  工作区树两种侧栏形态下，**编辑模式 + 手动排序**时工作区行本身也可长按拖拽排序：使用
  ArkUI 系统拖拽预览（UDMF 纯文本 + 自定义浮起卡片）与高亮投放目标，只允许同一父级下的
  同级工作区互换位置，不改变父子关系；工作区树中的相对顺序与工作区视图共用本机保存的
  `workspaceManualOrder`，会话行拖拽结构与行为保持原样，工作区树仍只在同一父级的同级之间
  重排。工作区拖拽没有自动滚动，仅能在当前可见的工作区之间投放。单一列表视图不启用
  拖拽排序。已归档会话只读，取消归档后才能重新打开。
- **极简侧栏顶行**：左侧“工作区”标题，右侧依次为添加工作区 / 搜索 / 视图选项 /
  编辑（铅笔）图标；点搜索后本行变为搜索框并自动弹出键盘，关闭后清空查询并恢复列表。
- **学习对话闭环**：文字、最多 4 张系统相册图片（含截图）、流式回答、停止生成、
  重新打开历史会话；实时思考与工具进度以 DSH 式可折叠过程行显示（思考摘要、工具参数/结果、
  进行中/已完成/失败状态）。已完成的连续工具调用在最终回答前聚合为“已完成，用时…”折叠块，
  展开查看工具行，分隔线下方为回答；对话滚动离开底部时显示回到底部按钮。
- **移动端审批**：需要确认的工具调用会在对应会话的对话流中实时出现审批卡片：橙色“等待审批”
  标题条、工具名与原因、右下角“拒绝 / 允许一次”；电脑端也可同时处理，先到先得。仅对单次
  调用生效，不自动批准；网关必须保持运行。
- **同步与恢复**：流式连接断开后自动重连并读取 DSH 快照；首页显示电脑在线状态；
  配对令牌和服务器地址保存在 App 本地。
- **轻量事件呈现**：最终回答、工具进度/结果、审批等待提示、会话标题变化都会进入
  手机会话界面。未知的插件事件不会让流崩溃。
- **C 端风格的全新界面**：宽屏左侧会话侧栏 + 主对话区、自定义 DSH 品牌标记、
  蓝色用户气泡、无气泡助手正文与圆角输入卡片；输入卡片底部的旧胶囊与声明、空态长说明
  已移除；当前输入区使用无胶囊的图标 + 字样入口，发送键位于 + 号与模型/权限同一行；
  操作方式收进设置的**帮助与引导**页；宽屏侧栏整栏滑出/滑入，对话区在剩余区域平滑
  居中伸缩；窄屏抽屉打开时对话区一起向右推、关闭时拉回。
- **可调分栏宽度**：宽屏（≥840vp）下在对话列表与对话页的分界线上叠加一条透明拖动
  命中区，左右拖动即可同时改变两侧宽度。空闲时分界线只保留原有的细线，没有握柄
  或色块；仅在拖动过程中于边界中央显示强调色小握柄，松手或取消后消失。侧栏默认
  **270vp** 且不能再缩窄，可向右加宽至 **440vp**；视口较窄时上限还会收紧，为对话页
  保留足够空间。宽度保存在 App 本机，重启保持；命中区不占用默认布局宽度、不增加
  背景或文字。窄屏抽屉仍固定 270vp，不显示分隔条。
- **模型设置（对标 DSH Models）**：设置 → 模型 提供提供商列表、密钥状态、模型目录、
  端点、推理等级、重试策略、辅助模型与新增/移除提供商。API 密钥只能写入或清除，
  读取时仅显示 DSH 的脱敏预览；写入使用一次性挑战 + AES-256-GCM + RSA-OAEP-SHA256
  的端到端信封，手机不保存密钥，网关不记录请求体。所有读取与写入都通过 DSH 官方
  settings / credentials / llm / modelController 服务完成，不直接改配置文件。
  辅助模型选择与主模型一致：先选模型，再选推理等级（含“默认”），当前值会显示所选等级。
- **插件管理**：设置 → 插件管理 按 DSH 插件页的真实分组显示“已安装 / 内置 / 实验性”。
  已安装为非官方插件包，实验性为官方插件包，二者可启停；内置为 DSH 客户端插件项的只读镜像。
  安装、移除、更新与配置仍在桌面 DSH 完成。
- **原生 Markdown 渲染**：助手最终回答与实时流都在 ArkUI 内解析并渲染，排版、间距、
  深浅色 token 与交互样式参照 DSH：正文 14/24，标题 21/19/18/14，表格 13/22 且无
  外框、首列左内边距为 0、支持对齐与横向滚动；围栏代码块带语言栏、选中高亮色、
  复制按钮（复制后显示“已复制”）和 TS/JS、JSON、Shell、Python 的轻量词法高亮；
  支持任务列表、嵌套缩进、行内代码底色、引用左边线、分隔线、删除线、显式/GFM 自动链接，
  链接交给系统浏览器且默认无下划线。不执行 HTML、不自动加载远程图片，也不依赖 WebView。
- **DSHA-Image Light / Dark 图标**：采用 [DSHA-Image 矢量稿](docs/app-icon.md) 的 Light“雾蓝柔光”
  （`0.2.0-alpha.7`）与 Dark“深海夜光”（`0.3.0-alpha.5`）透明 PNG；`app.json5` 配置备用
  图标，设置页“应用图标”可预览并切换桌面/应用列表图标，选择保存在本机。
- **DSHA-Image 空对话插画**：从同一套 Light / Dark 矢量稿移除圆角底板，只保留太阳与鲸鱼，
  以透明插画替换空对话页原来的方框标志和引导标题；插画 160 × 168vp，深色不透明度
  0.55、浅色 0.82。新对话时与图下方的工作区/预设入口作为一组在对话页可用区域居中；
  不铺满页面、不加额外背景或底板，有消息或生成中时不显示。素材与处理见
  [对话空态插画](docs/chat-artwork.md)。
- **DSHA-Image 图像素材目录**：所有自定义图标——应用图标、空对话插画、权限盾牌、
  工作区文件夹、预设三节点等小图标——的源文件、设计迭代、导出脚本与版本记录集中在
  `DSHA-Image/` 目录。主仓库不保留其他矢量源副本，只保留导出的运行 PNG、由该目录脚本
  生成的 `ui/DshGlyphs.ets` 与图标集成/切换代码。更新图标时修改 `DSHA-Image/` 中的源
  并导出，再提交主仓库即可；小图标运行生成脚本。
- **DSH 共享偏好（v0.2）**：Language 与 Appearance 以 DSH Host 设置为唯一来源
  （`locale.preference`、`ui-theme.preference`），在 App 改也会更新 DSH 的偏好；
  支持跟随系统及 DSH 内置 8 种语言：中文、English、日本語、Español、Français、
  Deutsch、Русский、Português (Brasil)。浅色 / 深色 / 跟随系统；Font size 的 7 档
  滑块与 Follow system 仍只保存在本机（说明收进“帮助与引导”）。

## 尚未包含在首版里的内容

- 系统分享面板直接接收（当前通过 App 内“＋”从相册/截图选择图片）；
- 公式排版（KaTeX/MathJax）、图片语法自动加载与全语言 Shiki 高亮；Markdown 为原生
  轻量解析，公式与未列出的代码语言按纯文本显示，图片语法只作为可点击链接；
- 归档工作区的恢复入口在电脑端 DSH 的归档管理器中；工作区目录只提供“文件夹选择”
  （目录名浏览），不提供文件内容读取、文件编辑或任意文件选择；
- 回答 DSH 的用户问题（审批已在移动端支持）；
- 更复杂的多栏任务布局（当前宽屏为侧栏 + 主对话两栏，手机为单栏）；
- Cloudflare Tunnel、公网域名、推送通知、移动端插件专属界面。

## 目录

```text
dsh-harmony-assistant/
├─ gateway/      DSH Host 插件：局域网窄网关，纯 Node ESM，无第三方运行时依赖
├─ app/          HarmonyOS Stage 模型 ArkTS 原生工程（单个 HAP）
├─ docs/         方案、协议、开发与首版验证记录
├─ DSHA-Image/   图像素材目录：图标与空对话插画的矢量源、预览和版本记录
├─ README.md
└─ AGENTS.md     给后续开发者的项目约束
```

## 快速运行

### 1. 电脑侧

当前机器的 DSH `desktop` profile 已安装并应用本仓库的 `gateway/`。首版为局域网使用，
默认监听 `0.0.0.0:17890`（只需本机使用时把插件配置的 `host` 设回 `127.0.0.1`）。
在电脑浏览器打开：

```text
http://127.0.0.1:17890
```

页面会显示：

- 8 位配对码（可更换）；
- 已配对设备（可撤销）；
- 当前可用的访问地址。

管理页会列出电脑可用的局域网 IPv4 地址，例如 `http://192.168.1.10:17890`；
配对码只在该本机页面显示，局域网访问者打不开管理页。手机/平板需要与电脑在同一局域网，
并确认 Windows 防火墙允许 Node/DSH 在专用网络接入 `17890` 端口。

网关默认把移动端新建会话放入 `<用户目录>\DSH\mobile-chat`，并在 DSH 中注册
为工作区 **移动对话**。该目录不在 `.dsh` 内部；会话本体仍由 DSH 的 `.dsh` 状态管理。

> 网关 `0.5.0-alpha.1` 适配 DSH `0.4.0-rc.1`：工作区目录从默认环境读取，成员归属只按
> `sessionIds` 记账，工作区允许同名。网关的要求是 `engines.dsh: ^0.4.0-rc.1`；DSH 0.3
> 继续使用网关 `0.3.0-alpha.1`。永久删除会话由 DSH 0.4 核心提供；安装了
> `@michengai/dsh-archive-manager` 1.12.2 时，其兼容 overlay 仍接管删除清理。
> “归档工作区”没有核心等价能力，仍需该插件，未启用时返回 503。

### 2. 手机 / 平板侧

用 DevEco Studio 26 打开 `app/` 并连接 HarmonyOS 7 / API 26 设备。首次构建先在
**File → Project Structure → Signing Configs** 自动生成调试签名，然后运行 `entry`。
签名后的手机安装包已在本机平板上验证。首次启动填写上一步的局域网地址与配对码即可。
对应的调试签名只保存在本机 `~/.ohos/config` 中，**不会进入 Git**：
`app/build-profile.json5` 已从版本控制中移除并由 `.gitignore` 忽略；新环境先复制
`app/build-profile.example.json5` 为 `app/build-profile.json5`，再让 DevEco 写入自动签名。

```powershell
cd projects/dsh-harmony-assistant/app
hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
```

带自动签名构建：`hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon`
（需要签名配置，否则只生成 unsigned 包）。构建产物：
`app/entry/build/default/outputs/default/entry-default-signed.hap`。

## 网关测试

```powershell
cd projects/dsh-harmony-assistant/gateway
node --test --test-isolation=none test/*.test.mjs
```

当前 **44 passed / 0 failed**。覆盖时间线整理、工具/标题/错误事件、配对鉴权、工作区/会话、
文字与图片 prompt、取消、设备自助撤销、多设备列表与移除、DSH 语言/外观偏好读写与
revision 冲突、HMR 上下文写入、工作区父级与归档/置顶元数据、会话批量置顶/归档操作
（含进行中归档拒绝与非法输入）、会话重命名/删除、工作区重命名/归档/删除/归档全部会话、
归档工作区过滤与未分组映射、归档管理插件缺失时的 503 降级、DSH 0.4 默认环境目录与
按会话记账的归属、允许同名工作区、NDJSON 流和历史快照；alpha.5 覆盖待审批转发（仅允许一次 /
拒绝）、非法结果与不存在请求、归档域失效缓存恢复；alpha.7 覆盖 prompt 的 `queue` / `steer`
模式透传与响应；alpha.8 覆盖 DSH 插件页同款的 `listedByDefault` 过滤、隐藏包过滤与内置项列表。
新增的 `POST /v1/workspaces` 覆盖使用已有目录创建、默认/指定标题、重复目录返回已有
工作区、空路径与无效目录拒绝；v0.5 又覆盖文件夹浏览、工作区多文件夹/主目录保护、
`/v1/options`，新对话的预设/模型/权限应用、失败清理和旧对话选项切换；v0.6 覆盖
模型设置快照的密钥脱敏、一次性加密信封、篡改/跨设备/重放拒绝、提供商增删改校验、
辅助模型与只读拒绝。
真实 DSH 集成与平板真机验证见
[v0.7.0-alpha.11 验证记录](docs/verification-v0.7.0-alpha.11.md)，历史记录保留
[v0.7.0-alpha.10 验证](docs/verification-v0.7.0-alpha.10.md)、
[v0.7.0-alpha.9 验证](docs/verification-v0.7.0-alpha.9.md)、
[v0.7.0-alpha.8 验证](docs/verification-v0.7.0-alpha.8.md)、
[v0.7.0-alpha.7 验证](docs/verification-v0.7.0-alpha.7.md)、
[v0.7.0-alpha.6 验证](docs/verification-v0.7.0-alpha.6.md)、
[v0.7.0-alpha.5 验证](docs/verification-v0.7.0-alpha.5.md)、
[v0.7.0-alpha.4 验证](docs/verification-v0.7.0-alpha.4.md)、
[v0.7.0-alpha.1 验证](docs/verification-v0.7.0-alpha.1.md)、
[v0.6.0-alpha.9 验证](docs/verification-v0.6.0-alpha.9.md)、
[v0.6.0-alpha.8 验证](docs/verification-v0.6.0-alpha.8.md)、
[v0.6.0-alpha.7 验证](docs/verification-v0.6.0-alpha.7.md)、
[v0.6.0-alpha.6 验证](docs/verification-v0.6.0-alpha.6.md)、
[v0.6.0-alpha.5 验证](docs/verification-v0.6.0-alpha.5.md)、
[v0.6.0-alpha.4 验证](docs/verification-v0.6.0-alpha.4.md)、
[v0.6.0-alpha.3 验证](docs/verification-v0.6.0-alpha.3.md)、
[v0.6.0-alpha.2 验证](docs/verification-v0.6.0-alpha.2.md)、
[v0.6.0-alpha.1 验证](docs/verification-v0.6.0-alpha.1.md)、
[v0.5.0-alpha.6 验证](docs/verification-v0.5.0-alpha.6.md)、
[v0.5.0-alpha.5 验证](docs/verification-v0.5.0-alpha.5.md)、
[v0.5.0-alpha.4 验证](docs/verification-v0.5.0-alpha.4.md)、
[v0.5.0-alpha.3 验证](docs/verification-v0.5.0-alpha.3.md)、
[v0.5.0-alpha.2 验证](docs/verification-v0.5.0-alpha.2.md) 与
[v0.5.0-alpha.1 验证](docs/verification-v0.5.0-alpha.1.md)；
DSH 0.4 的网关适配记录见
[gateway DSH 0.4 兼容更新](gateway/docs/gateway-dsh-0.4.md)。

## 关键文档

- [产品与首版范围](docs/product.md)
- [架构与安全边界](docs/architecture.md)
- [网关协议 v1](docs/protocol.md)
- [开发环境与命令](docs/development.md)
- [首版验证记录](docs/verification-v0.1.0.md)
- [v0.2.0-alpha.1 验证记录](docs/verification-v0.2.0-alpha.1.md)
- [v0.2.0-alpha.2 验证记录](docs/verification-v0.2.0-alpha.2.md)
- [v0.2.0-alpha.3 验证记录](docs/verification-v0.2.0-alpha.3.md)
- [v0.3.0-alpha.1 验证记录](docs/verification-v0.3.0-alpha.1.md)
- [v0.4.0-alpha.1 验证记录](docs/verification-v0.4.0-alpha.1.md)
- [v0.5.0-alpha.1 验证记录](docs/verification-v0.5.0-alpha.1.md)
- [v0.5.0-alpha.2 验证记录](docs/verification-v0.5.0-alpha.2.md)
- [v0.5.0-alpha.3 验证记录](docs/verification-v0.5.0-alpha.3.md)
- [v0.5.0-alpha.4 验证记录](docs/verification-v0.5.0-alpha.4.md)
- [v0.5.0-alpha.5 验证记录](docs/verification-v0.5.0-alpha.5.md)
- [v0.5.0-alpha.6 验证记录](docs/verification-v0.5.0-alpha.6.md)
- [v0.6.0-alpha.1 验证记录](docs/verification-v0.6.0-alpha.1.md)
- [v0.6.0-alpha.2 验证记录](docs/verification-v0.6.0-alpha.2.md)
- [v0.6.0-alpha.3 验证记录](docs/verification-v0.6.0-alpha.3.md)
- [v0.6.0-alpha.4 验证记录](docs/verification-v0.6.0-alpha.4.md)
- [v0.6.0-alpha.5 验证记录](docs/verification-v0.6.0-alpha.5.md)
- [v0.6.0-alpha.6 验证记录](docs/verification-v0.6.0-alpha.6.md)
- [v0.6.0-alpha.7 验证记录](docs/verification-v0.6.0-alpha.7.md)
- [v0.6.0-alpha.8 验证记录](docs/verification-v0.6.0-alpha.8.md)
- [v0.6.0-alpha.9 验证记录](docs/verification-v0.6.0-alpha.9.md)
- [v0.7.0-alpha.1 验证记录](docs/verification-v0.7.0-alpha.1.md)
- [v0.7.0-alpha.2 验证记录](docs/verification-v0.7.0-alpha.2.md)
- [v0.7.0-alpha.3 验证记录](docs/verification-v0.7.0-alpha.3.md)
- [v0.7.0-alpha.4 验证记录](docs/verification-v0.7.0-alpha.4.md)
- [v0.7.0-alpha.5 验证记录](docs/verification-v0.7.0-alpha.5.md)
- [v0.7.0-alpha.6 验证记录](docs/verification-v0.7.0-alpha.6.md)
- [v0.7.0-alpha.7 验证记录](docs/verification-v0.7.0-alpha.7.md)
- [v0.7.0-alpha.8 验证记录](docs/verification-v0.7.0-alpha.8.md)
- [v0.7.0-alpha.9 验证记录](docs/verification-v0.7.0-alpha.9.md)
- [v0.7.0-alpha.10 验证记录](docs/verification-v0.7.0-alpha.10.md)
- [v0.7.0-alpha.11 验证记录](docs/verification-v0.7.0-alpha.11.md)
- [v0.7.0-alpha.12 验证记录](docs/verification-v0.7.0-alpha.12.md)
- [v0.7.0-alpha.13 验证记录](docs/verification-v0.7.0-alpha.13.md)
- [v0.7.0-alpha.14 验证记录](docs/verification-v0.7.0-alpha.14.md)
- [v0.7.0-alpha.15 验证记录](docs/verification-v0.7.0-alpha.15.md)
- [v0.7.0-alpha.16 验证记录](docs/verification-v0.7.0-alpha.16.md)
- [v0.7.0-alpha.17 验证记录](docs/verification-v0.7.0-alpha.17.md)
- [应用图标](docs/app-icon.md)
- [对话空态插画](docs/chat-artwork.md)
- [v0.6.0 深度审查](docs/review-v0.6.0-alpha.1.md)
- [多模型审查记录](multi-model-review.md)
- [DeepSeek Android 平板版 UI 调研（复刻参考）](docs/reference-deepseek-android-ui.md)
- [UI 重设计说明](docs/ui-redesign.md)
- [v0.2.0-alpha.3 方案](docs/plan-v0.2.0-alpha.3.md)
- [v0.3.0-alpha.1 方案](docs/plan-v0.3.0-alpha.1.md)
- [v0.4.0-alpha.1 方案](docs/plan-v0.4.0-alpha.1.md)
- [v0.5.0-alpha.1 方案](docs/plan-v0.5.0-alpha.1.md)
- [v0.5.0-alpha.2 方案](docs/plan-v0.5.0-alpha.2.md)
- [v0.5.0-alpha.3 方案](docs/plan-v0.5.0-alpha.3.md)
- [v0.5.0-alpha.4 方案](docs/plan-v0.5.0-alpha.4.md)
- [v0.5.0-alpha.5 方案](docs/plan-v0.5.0-alpha.5.md)
- [v0.5.0-alpha.6 方案](docs/plan-v0.5.0-alpha.6.md)
- [v0.6.0-alpha.1 方案](docs/plan-v0.6.0-alpha.1.md)
- [v0.6.0-alpha.4 方案](docs/plan-v0.6.0-alpha.4.md)
- [v0.6.0-alpha.5 方案](docs/plan-v0.6.0-alpha.5.md)
- [v0.6.0-alpha.6 方案](docs/plan-v0.6.0-alpha.6.md)
- [v0.6.0-alpha.7 方案](docs/plan-v0.6.0-alpha.7.md)
- [v0.6.0-alpha.8 方案](docs/plan-v0.6.0-alpha.8.md)
- [v0.6.0-alpha.9 方案](docs/plan-v0.6.0-alpha.9.md)
- [v0.7.0-alpha.1 方案](docs/plan-v0.7.0-alpha.1.md)
- [v0.7.0-alpha.2 方案](docs/plan-v0.7.0-alpha.2.md)
- [v0.7.0-alpha.3 方案](docs/plan-v0.7.0-alpha.3.md)
- [v0.7.0-alpha.4 方案](docs/plan-v0.7.0-alpha.4.md)
- [v0.7.0-alpha.5 方案](docs/plan-v0.7.0-alpha.5.md)
- [v0.7.0-alpha.6 方案](docs/plan-v0.7.0-alpha.6.md)
- [v0.7.0-alpha.7 方案](docs/plan-v0.7.0-alpha.7.md)
- [v0.7.0-alpha.8 方案](docs/plan-v0.7.0-alpha.8.md)
- [v0.7.0-alpha.9 方案](docs/plan-v0.7.0-alpha.9.md)
- [v0.7.0-alpha.10 方案](docs/plan-v0.7.0-alpha.10.md)
- [v0.7.0-alpha.11 方案](docs/plan-v0.7.0-alpha.11.md)
- [v0.7.0-alpha.12 方案](docs/plan-v0.7.0-alpha.12.md)
- [v0.7.0-alpha.13 方案](docs/plan-v0.7.0-alpha.13.md)
- [v0.7.0-alpha.14 方案](docs/plan-v0.7.0-alpha.14.md)
- [v0.7.0-alpha.15 方案](docs/plan-v0.7.0-alpha.15.md)
- [v0.7.0-alpha.16 方案](docs/plan-v0.7.0-alpha.16.md)
- [v0.7.0-alpha.17 方案](docs/plan-v0.7.0-alpha.17.md)
- [v0.2.0-alpha.2 方案](docs/plan-v0.2.0-alpha.2.md)
- [v0.2.0-alpha.1 方案](docs/plan-v0.2.0-alpha.1.md)

- [gateway v0.3.0-alpha.2 · DSH 0.4 兼容更新](gateway/docs/gateway-dsh-0.4.md)
