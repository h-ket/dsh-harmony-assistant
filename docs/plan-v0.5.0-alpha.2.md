# v0.5.0-alpha.2 方案：无胶囊输入区、默认设置与路径直改

版本：App `0.5.0-alpha.2`（`versionCode: 5000002`），配套 gateway 保持
`0.5.0-alpha.1`（协议不变）。本次为 App 交互细化，不新增网关能力。

## 目标

1. 新对话的工作区、预设模式入口放在输入框上方，只显示图标与当前名称，无胶囊背景；
   当前名称来自设置页配置的默认值，点击打开选择列表。
2. 发送键移到 `+` 号所在行；权限图标+字样贴近 `+`，模型图标+字样贴近发送键，均无
   胶囊背景；权限和模型也使用设置页配置的默认值。
3. 点击添加工作区直接进入图形化目录选择；点击浏览器顶部显示的路径进入直接路径输入，
   可输入绝对路径并前往。

## 输入区

- 新对话（`activeSessionId === ''`）在 Composer 外卡片上方渲染
  `ConversationTopOptions`：横向可滚动一行，仅包含 `folder` + 工作区名、`workspace` +
  预设模式名两个 `OptionEntry`；`OptionEntry` 只有图标与 `13fp Medium` 字样及点击留白，
  不设置背景色、边框、圆角或下拉箭头。已有会话不渲染该行。
- Composer 内部拆为两行：第一行只有多行/单行输入框；第二行是
  `+`、`permission` OptionEntry、`Blank()`、`model` OptionEntry、发送/停止圆钮。
  权限条目靠左贴近 `+`，模型条目靠右贴近发送键；两者仍只有图标+字样，无胶囊背景。
  `+` 与发送/停止保留原有圆形按钮样式。
- `OptionEntry` 的标签在 Builder 内通过 `optionEntryLabel()` 读取状态，避免 ArkUI 按值
  传入字符串后不随状态刷新的旧问题。可选宽度按种类限制（工作区/预设绝对上限，权限/
  模型按 Composer 行宽百分比），长名称省略显示，点击打开对应选择列表。
- 已有对话在底部行显示该会话投影的权限/模型并可直接切换；新对话显示草稿值，发送首条
  消息时随创建请求提交。

## 设置页中的新对话默认

- 设置主页面增加“对话”分组与“新对话默认”入口；`SettingsDefaultsPage` 包含主列表
  （默认工作区、默认预设模式、默认权限、默认模型四行）和对应选择子页；模型沿用按
  provider 分组 + 思考强度子页的现有列表，权限仍对“完全访问/自动审查”二次确认。
- 默认值保存在 App 本机 LocalStore：
  `defaultWorkspaceChoice`、`defaultPresetChoice`、`defaultPermissionChoice`、
  `defaultModelProvider` / `defaultModelId` / `defaultModelEffort`。
  `effectiveDefault*` 解析当前有效默认：保存值仍在目录/工作区/模型列表中才使用，否则
  回退到网关默认工作区、DSH 默认预设、DSH 默认权限、DSH 默认模型（模型 effort 做同样
  校验）。`resetNewChatSelections()` 与 `ensureConversationSelections()` 用有效默认填充
  新对话草稿；在设置页改默认时同步当前新对话草稿。
- 复用对话选项的行/列表 Builder：`OptionsChoiceRow` 与 `ModelChoiceRow` 增加
  `mode = chat | defaults`，各行在两种模式下分别显示选中状态并调用会话/默认设置动作；
  `OptionsWorkspacePage` / `OptionsPresetPage` / `OptionsModelPage` /
  `OptionsEffortPage` / `OptionsPermissionPage` 接受 `mode`。对话弹层传 `chat`，
  默认设置页传 `defaults`；默认值变化和列表重绘由状态驱动。
- 默认模型设置不会直接改 DSH 配置文件；但按新对话创建流程，模型最终通过 DSH
  `sessionController.selectModel()` 应用并按 DSH 约定更新 DSH 默认模型。其他三项是本机
  偏好，不写回 DSH 全局默认。

## 添加工作区与路径直改

- `openAddWorkspaceDialog()` 不再先打开路径表单，而是重置草稿后直接
  `openFolderBrowser('add', '')`。在浏览器里选择当前文件夹后，如果添加表单尚未打开，
  则打开 `AddWorkspaceDialog`、回填路径并聚焦可选标题；若浏览器是由表单内“浏览”按钮
  打开，则选择后直接回到原表单。
- 浏览器顶部路径行可点击（带轻微编辑图标提示），进入
  `folderBrowserEditingPath` 模式：替换为 TextInput（`folder-browser-path-input`），
  预填当前物理路径，带“前往”按钮和取消叉号；回车（`EnterKeyType.Go`）同样提交。
  `submitFolderBrowserPath()` 校验非空后调用
  `loadFolderDirectory(path, keepOnFailure = true)`。
- 路径读取成功：更新路径、父目录、根快捷项、子目录列表并退出编辑态、清除焦点。
  路径读取失败：保留原目录列表/父目录/路径，只更新错误信息，编辑框保留用户输入，便于
  直接修改。无效初始路径回退 Home 的逻辑保持不变。浏览器的上一级、根、子目录导航和
  编辑工作区“浏览”按钮行为保持兼容。
- “添加确认表单”保留原手工路径输入和可选标题，方便从浏览器选择后再微调。

## 本地化与版本

- 新增 6 个界面文案 key：“Conversation”“New chat defaults”“Default workspace”
  “Default preset mode”“Go”“Could not save defaults: ”，六种额外语言补齐；同时修复
  3 个通道性遗漏（App icon、菜单里的 Rename/Delete/Archive、Light/Dark 图标说明），
  每语言表由 282 增至 295 个 key。中英文由 `t()` 直接维护。
- App 版本升至 `0.5.0-alpha.2`，`versionCode` 为 `5000002`；gateway 不改代码与版本。

## 验证计划

- hvigor 签名构建并安装；真机（解锁时）验证：
  输入框上方两个无胶囊入口、底部一行位置与点击切换；
  设置→新对话默认四行设置与持久化、删除/失效回退；添加工作区直接进入浏览器、路径输入
  有效/无效/取消、选择后出现可选标题确认表单；编辑工作区浏览仍可用。
- 因无网关改动，仍运行 35 项网关单测作为回归；检查六语言表不存在新缺失 key。
- 若平板仍处于系统锁屏，不绕过锁屏、不索取密码；如实记录未完成的真机项。
