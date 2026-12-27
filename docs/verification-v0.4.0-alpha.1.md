# v0.4.0-alpha.1 验证记录

验证日期：2026-12-27  
版本：App / gateway `0.4.0-alpha.1`（App `versionCode: 4000001`，protocol v1）  
环境：DSH `0.4.0-rc.1` Desktop（`Runtime.getVersion` 与安装包一致）；依赖
`@michengai/dsh-archive-manager` 1.12.2；HarmonyOS API 26 平板（2800 × 1840）。

## 自动验证

- `node --test --test-isolation=none test/*.test.mjs`：**30 passed / 0 failed**。
  - 继承 v0.3 的 28 项和 DSH 0.4 环境/归属回归；
  - 新增 `POST /v1/workspaces` 测试：已有目录创建、标题留空取目录名、指定标题、
    重复目录返回同一 id 且 `created: false`、空路径 400、不存在目录 400。
- hvigor `assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon`：
  **BUILD SUCCESSFUL**；签名 HAP 成功 `hdc install -r`。
- 六种额外语言表：每种 **206** 个唯一 key；新增 12 个 key 全部存在，旧 194 个不变。
- 版本一致：App `app.json5`、设置/关于页常量、gateway `package.json`、`GATEWAY_VERSION`
  均为 `0.4.0-alpha.1`；`engines.dsh` 保持 `^0.4.0-rc.1`。

## 真实 DSH 0.4 网关验证

网关已通过 DSH 插件管理器重新装载为 `0.4.0-alpha.1`：

- `GET /v1/health` 返回
  `{"ok":true,"service":"dsh-harmony-assistant-gateway","protocol":1,"version":"0.4.0-alpha.1"}`；
- 使用一次性本地验证设备（测试后立即撤销，不保存 token）：
  - `POST /v1/workspaces` 使用已创建临时目录 → `created: true`，标题与路径匹配请求；
  - 同目录再次添加 → `created: false`，`workspaceId` 与第一次相同；
  - `GET /v1/workspaces` 能读到新工作区及其默认环境 `path`；
  - 不存在的目录 → 400 `workspaces/create-failed`；
  - `POST /v1/workspaces/:id/delete` 清理临时工作区 → `deleted: true`，列表中消失；
  - 临时目录与临时设备均已移除/撤销。
- 该请求链全部由真实 DSH 注册表完成；网关未写 `workspace.json`、未创建目录。
- 之前的 DSH 0.4 会话创建/prompt/永久删除/工作区重命名回归在本轮代码下仍由 30 项网关
  测试覆盖；本轮网关只新增 `POST /v1/workspaces` 与版本号变化，没有改既有会话路由。

## 构建与真机边界

- 最终 v0.4.0-alpha.1 HAP 编译成功并已安装到平板；但尝试启动时平板已处于系统自动锁屏，
  `aa start` 返回“设备屏幕已锁定”，因此**本轮的文件夹展开/收起、逐级缩进、状态点槽位、
  添加工作区弹层、编辑图标和叉号没有在最终真机上重新走 UI 回归**。上一轮 UI 验证针对
  v0.3.0-alpha.1（不含本轮新交互）。
- 具体新增的视觉/交互状态只能由 ArkTS 编译和代码走查确认：
  - 工作区行点击切换折叠，`folder_fill`/`folder` 反映展开状态，折叠状态按 key 持久化；
  - 工作区模式会话 `depth=1`；树模式子工作区 `depth=1`、子工作区会话 `depth=2`；
    单一列表和搜索均为 `depth=1` 以保留相同缩进槽；
  - 会话状态槽固定 18vp，正常态运行中的 7vp 圆点位于槽中心；编辑态选择圈在状态槽后
    平滑增加宽度，仍不改变列表纵向位置；
  - 顶栏右侧依次为添加工作区、搜索、视图选项、编辑（铅笔）；编辑态退出为叉号。
- 添加工作区表单目前只接受电脑绝对路径；不提供目录选择器。未做手机竖屏/外接键盘回归。

## 已知边界

- 状态槽只显示当前 App 已有的运行中状态。DSH 0.4 的 `sessionController.list()` 没有
  提供独立的“完成/待审批/未读”权威字段，本轮没有臆造新的未读状态，也没有改动网关
  会话状态协议；后续要区分这些状态需先由网关获得权威数据再接入同一槽位。
- 工作区默认展开；折叠状态保存在本机（key 为工作区 id / `ungrouped`），不会写回 DSH。
- 添加工作区要求目录已存在；不会自动创建文件夹。重复目录由 DSH 返回已有工作区，
  App 只提示“该目录已经是工作区”。
- 本轮未做多模型审查（属于局部 UI 迭代）；上一版本多模型审查记录仍保留。
