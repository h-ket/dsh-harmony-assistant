# 架构

```text
HarmonyOS App (ArkTS / ArkUI)
  │  HTTP/1.1 REST + NDJSON 流（局域网 http://电脑IP:17890）
  ▼
dsh-harmony-assistant-gateway
  DSH Host 插件，运行在 DSH 进程内
  ├─ 设备配对、令牌鉴权、本机管理页
  ├─ 工作区树/归档/置顶元数据、会话列表/新建、prompt/cancel、会话批量操作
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
- 状态目录默认 `~/.dsh/harmony-assistant-gateway/`，只保存配对码、设备名称、
  令牌的 SHA-256 摘要和最后活动时间；不保存明文设备令牌。
- 移动工作区默认 `~/DSH/mobile-chat`，启动时若不存在则创建并调用
  `workspaceRegistry.create(path, '移动对话')` 注册到 DSH。它不是 `.dsh` 的子目录，
  也不会与会话日志/凭据混在同一目录。

## 手机侧：原生 App

- 单模块 ArkTS Stage 工程 `app/entry`，bundleName 暂定
  `com.dshharmonyassistant.app`，显示名 `DSH`。
- 页面：首次配对/连接页、宽屏侧栏 + 对话区（窄屏抽屉）、全屏设置（多设备、
  Language / Appearance / Font size、关于、帮助与引导）和视图选项/外观等弹层。
- 业务状态集中在 `pages/Index.ets`；网络客户端在 `service/GatewayClient.ets`；
  偏好存储 `service/LocalStore.ets`；协议/视图模型 `model/Models.ets`；
  原生 Markdown 解析在 `ui/Markdown.ets`。
- App 不包含任何模型 API 地址或 Key；只持有一个设备令牌与网关地址。
- Language / Appearance 是 DSH 偏好的客户端视图；App 的界面文案与视觉 token 仍是本地资源。
  Font size / Follow system、设备令牌、服务器地址与布局状态是本机设置，不写回 DSH。
- v0.1 的本地语言/外观只在首次成功读取 DSH 后迁移一次（DSH 已有显式值优先），随后删除；
  旧网关或无共享 namespace 时继续本地回退。
- 会话列表的 `Group by`（工作区 / 工作区树 / 单一列表）、`Order by`（手动 / 最近更新）
  和 `Filter sessions`（隐藏已归档 / 全部 / 仅已归档）沿用 DSH 视图语义，是本机视图设置；
  新会话固定进入默认的移动对话工作区，侧栏显示全部工作区会话，不再提供工作区选择器。
  归档、置顶集合和工作区父子关系由网关从 `workspaceRegistry` 读取；归档会话只读，
  可在 App 内取消归档后重新打开。
- 手动排序在进入模式时冻结当前顺序并保存在本机（与 DSH 浏览器端本地顺序一致），
  通过长按对话后的系统拖拽（`ForEach.onMove`）调整，只在同工作区分组/同置顶分区内移动；
  回到最近更新即丢弃手动顺序。应用内同时显示置顶标记、运行点和归档标记。
- 多选模式可批量调用 `/v1/sessions/actions` 置顶/取消置顶、归档/取消归档。动作只委托
  `workspaceRegistry` 的既有会话方法；已归档不能置顶，进行中不能归档且不会被强制停止；
  成功以返回的权威 id 集合更新界面，失败重新 bootstrap 同步。行内状态从 @State 集合
  实时计算，避免 ForEach 保留子项时继续显示旧的置顶/归档/标题。
- 思考与工具采用 DSH 式轻量 disclosure 行：实时思考显示标题+首行摘要，展开看全文；
  工具行显示名称、参数摘要、状态，展开看参数/结果。历史快照只含 DSH 持久化的工具与
  最终文本，不包含思考正文。消息列表的 `ForEach` key 包含可变展示字段，确保工具从
  进行中更新为完成时立即重绘。
- 助手最终回答和实时文本使用原生 Markdown 渲染：标题、强调/删除线、行内代码、
  围栏代码块（语言标签）、列表、引用、分隔线、表格和 http(s) 链接；链接用
  UIAbilityContext.openLink 交给系统，不执行 HTML，图片语法降级为安全链接。
- 侧栏顶行为“工作区”+ 搜索/视图选项/多选三个图标。搜索框按需替换该行并请求焦点；
  多选时行首显示圆形勾选，底部按所选集合动态显示可用动作。原工作区选择器、输入区
  工作区胶囊与各处长说明已移除，说明集中在设置的“帮助与引导”。
- 应用图标由 [HDSHA 矢量源](assets/hdsha-app-icon.svg) 渲染；矢量文件与来源说明见
  [应用图标](app-icon.md)。

## 协议

完整的 REST + NDJSON 帧定义见 [protocol.md](protocol.md)。原则：

- 用同一台 DSH 的会话与工作区，不另建会话存储；
- 上层是适合手机渲染的归一化时间线，而非直接透传 DSH 内部事件；
- 未知事件忽略，未知工具以通用过程行显示，保持“安装的插件不把流弄崩”；
- 归档/置顶写接口只接受白名单动作与 1–500 个会话 id，拒绝归档运行中会话与置顶已归档会话，
  不暴露通用注册表或任意方法调用；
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
| 会话置顶/归档 | 仅 App 多选操作使用：`pin/unpin/archive/unarchive` 白名单；归档运行中拒绝，置顶已归档拒绝；不提供删除 |
| 图片 | App 选图后转 base64 经局域网发给网关，再由 DSH attachment 服务持久化 |
| 共享偏好 | App 只能读写白名单内的 `language` / `appearance`；不含其他 namespace、模型凭据或完整配置 |

## 已知边界

- 首版移动工作区使用 DSH 默认预设/默认模型，App 不展示或修改预设；
- 手机端审批仍是只读提示；
- 图片历史重新打开时只显示“图片 × N”占位（本轮本地预览正常）；图片读取接口可以在后续加；
- 网关仅使用 Node 内置模块，无第三方依赖；App 只声明 `INTERNET` 权限与相册选择器。
- Markdown 为轻量自研解析器：不支持 LaTeX、代码语法高亮、原始 HTML、脚注或自动加载
  远程图片；表格在横向滚动容器中渲染。
