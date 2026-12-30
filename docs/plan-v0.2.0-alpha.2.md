# v0.2.0-alpha.2 方案与实施说明：DSH 视图选项、过程行和图标

状态：已实现并完成真机验证。
日期：2026-12-26。

## 目标

在 `0.2.0-alpha.1` 的共享语言/外观之上，继续缩小与 DSH 的交互差异：

1. 对话区的思考与工具过程行参考 DSH，不引入不可用的移动端能力。
2. 对话列表按 DSH 的 View options 提供分组、排序和归档筛选。
3. 使用 `DSHA-Image/archive/v0.2.0-alpha.2/DSHA-Image.svg` 作为新应用图标，保留透明矢量源与来源说明。

## 对照的 DSH 实现

依据当前安装的 DSH `0.3.0-rc.5` 客户端源码与资源：

- `dsh-client-ui-workspace` 的 View options：
  - Group by：`WorkSpace`、`Workspace Tree`、`In one list`；
  - Order by：`Manual`、`Last updated`；
  - Filter sessions：`Hide archived`、`All conversations (show archived)`、`Archived only`。
  - 置顶会话在两个排序模式下都位于普通会话之前；归档筛选不改变排序位置。
  - DSH 的会话显示顺序与视图选项是浏览器本机状态；从最近更新进入手动时冻结当前顺序。
- `dsh-client-ui-chat`：
  - 思考行是独立 disclosure：思考图标 + 标题 + 首行摘要，点击展开完整内容；
  - 工具行无大卡片底板，使用紧凑图标/名称/摘要/状态/chevron 过程行；
  - 移动端不展示 DSH 桌面端的 Work details 模式选择、审批或工作区管理页面。

## 网关改动

不新增权限，不暴露通用 DSH 设置或工具入口；仍使用 `sessionController` 和
`workspaceRegistry`。

- `GET /v1/bootstrap` 追加：
  - `workspaces[].parentId`：只在该工作区是另一个已注册工作区路径的严格子目录时出现；
  - `archivedSessionIds`、`pinnedSessionIds`：直接读取 `workspaceRegistry` 的权威数组。
- `GET /v1/sessions` 同样返回上述归档/置顶数组。
- 会话列表仍含已归档的普通顶层会话，由 App 视图筛选决定显示；归档状态不猜测，
  不把空列表误当成“未归档”。
- 工作区父级使用与既有映射相同的规范路径比较，只选择最长匹配祖先；
  跨盘符、同级或无关路径不会产生 `parentId`。

## App 改动

### 对话列表

- 侧栏工作区切换只决定新会话的目标工作区；列表显示 DSH 返回的全部工作区会话，
  不再隐式裁成当前工作区。
- 默认：`工作区 · 最近更新 · 隐藏已归档`，与 DSH 默认一致。
- 视图设置保存在 App 本机（`LocalStore`），不写入 DSH 共享设置。
- 分组：
  - 工作区：按 DSH 工作区注册顺序显示含可见会话的工作区组；
  - 工作区树：按 `parentId` 递归排序和缩进，子工作区组在父工作区自身会话之前；
  - 单一列表：跨工作区、无工作区标题。
- 排序：
  - 置顶分区始终在前；
  - 最近更新按 `updatedAt` 降序；
  - 手动在切换时冻结当前顺序；行尾上/下按钮调整同分区、同组内顺序，持久化到本机；
    回到最近更新丢弃手动顺序。触屏替代 DSH 鼠标拖拽。
- 筛选：
  - 隐藏已归档（默认）、全部对话（含已归档）、仅已归档；
  - 归档行灰显并带归档标记，点击提示需在 DSH 恢复，不打开会话。
- 搜索在已选归档过滤的结果内匹配标题和工作区标题，仍为单一列表。

### 过程行

- 实时 reasoning：标题 `思考过程`、灯泡图标、首行摘要、chevron；默认折叠，点击展开全文。
  原 streaming `liveReasoning` 状态保留；历史和断线重载不保留思考正文的既有边界不变。
- 工具消息：无大卡片底板的过程行，工具图标、名称（未知工具回退为“工具”）、首行参数摘要、
  状态文字与加载指示、参数/结果 disclosure；展开后显示 `参数` / `结果` 和可复制正文。
- 工具行默认折叠；整行点击切换。
- 修复流式更新：`ForEach` 使用含状态/文本长度的渲染 key，工具从进行中变为已完成时
  立即重绘，不再停留在“进行中”。

### 图标

- 由 DSHA-Image 1024 视口 SVG 栅格化为透明 PNG：AppScope 432、Ability 216、启动窗口 216；
- 原参考图与 AIGC 元数据不进入图标资源；矢量源保存在
  `docs/assets/dsha-image-app-icon.svg`，来源和渲染规格见 [app-icon.md](app-icon.md)。

### 顺带修复

- 新建空白对话后从工作区选择器切换工作区，发送时原先仍使用旧 `activeWorkspaceId`；
  选择器现在同步更新空白对话的活动工作区，新会话落在用户所选的 DSH 工作区。

## 安全与隐私

- 新字段均来自已注入 DSH 服务的只读投影；未增加写接口、令牌、权限或公网入口。
- 手动顺序、分组/排序/筛选均仅保存在 App 本机，不污染 DSH 共享设置。
- 归档会话不可在 App 打开；不提供绕过 DSH 归档状态的入口。
- DSHA-Image 图标元数据与来源说明保留；公开仓库不提交真机截图、设备标识、个人路径或测试标题。

## 版本

- App `versionName: 0.2.0-alpha.2`、`versionCode: 2000001`；
- gateway 与 `GATEWAY_VERSION: 0.2.0-alpha.2`；协议仍为 v1 的向后兼容加字段。

## 验收与边界

验证结果见 [verification-v0.2.0-alpha.2.md](verification-v0.2.0-alpha.2.md)。
