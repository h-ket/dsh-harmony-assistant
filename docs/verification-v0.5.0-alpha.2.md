# v0.5.0-alpha.2 验证记录

验证日期：2026-12-28  
版本：App `0.5.0-alpha.2`（`versionCode: 5000002`）；配套 gateway 保持
`0.5.0-alpha.1`，协议不变。  
环境：DSH `0.4.0-rc.1`（上一版本已验证并在本机运行）；HarmonyOS API 26 平板
（2800 × 1840，当前处于系统锁屏）。

## 自动验证

- `gateway` 回归：`node --test --test-isolation=none test/*.test.mjs`，**35 passed /
  0 failed**，进程退出码 0。本轮没有改动 `gateway/`，该结果为无回归确认。
- hvigor：`assembleHap --mode module -p product=default -p module=entry@default
  -p buildMode=debug --no-daemon`，**BUILD SUCCESSFUL**；签名 HAP 生成成功
  （`entry-default-signed.hap`）。
- 版本：`app/AppScope/app.json5` 为 `0.5.0-alpha.2` / `5000002`，页面版本常量为
  `0.5.0-alpha.2`；`gateway/package.json` 与 `GATEWAY_VERSION` 保持 `0.5.0-alpha.1`。
- 六种额外语言表：每种 **295** 个 key（原 282 + 本轮新增 6 + 补齐 7）。
  检查脚本覆盖直接 `t(zh, en)`、`SettingsHeader`、`SettingRow`、`RowMenuItem`、
  `ViewOptionRow`、`AppearanceOption`、`IconChoice`、`HelpSection` 的传参标签，
  共 260 个英文 key，六语言均 **missing=0**；未覆盖的动态 `t(变量)` 文案沿用上一版本
  的已存在 key。

## 真机验证状态（未完成）

- 最终签名 HAP 已通过 `hdc install -r` 成功安装到平板。
- 尝试启动 App 时平板处于系统锁屏，`aa start` 返回错误码 `10106102`：
  “The device screen is locked during the application launch, unlock screen failed.”
- 按安全约束未绕过锁屏、未尝试猜/索要密码，因此 **v0.5.0-alpha.2 的以下真机 UI 回归
  本轮没有完成**，不能把它们记为已通过的设备证据：
  - 输入框上方工作区/预设模式入口的图标 + 字样排版、无胶囊背景、点击与刷新；
  - 底部行 `+ / 权限 / 模型 / 发送` 的布局、模型与权限贴靠位置、发送/停止状态；
  - 设置 → 对话 → 新对话默认四行的选择、持久化、危险权限确认与重新打开后的默认值；
  - 添加工作区是否直接进入目录浏览器、点击路径进入直接输入、回车/前往、无效路径保留
    原目录并报错、选择目录后出现可选标题确认弹窗；
  - 设置页与六个 Builder 新增/补齐的 13 个翻译在真机上的显示。

## 代码级核对

因上述真机限制，以下结论来自编译通过后的代码核对，尚不等同于设备证据：

- 新对话仅在 `activeSessionId === ''` 时显示 `ConversationTopOptions`；其中只调用
  `OptionEntry('workspace', 17)` 与 `OptionEntry('preset', 17)`。`OptionEntry` 只包含
  `AppIcon` 与 `Text`，没有背景、边框、圆角或下拉箭头；已有会话不渲染该行。
- Composer 的输入框单独一行；底部行顺序为 `+`、`OptionEntry('permission', 16)`、
  `Blank()`、`OptionEntry('model', 16)`、发送/停止按钮。发送与停止逻辑仍调用原有
  `sendMessage()`/`stopGeneration()`，`canSend()` 与 `running` 状态未改。
- `OptionEntry` 在 Builder 内调用 `optionEntryLabel(kind)` 读取状态；保留上一版
  “Builder 参数不随状态刷新”问题的修复方式。权限/模型的最大宽度为 Composer 行宽的
  26%/38%，长文本单行省略；工作区/预设为固定 vp 上限。
- 默认值读取 LocalStore 的六个键；`effectiveDefault*` 校验当前列表，失效时回退网关默认
  工作区 / DSH 默认预设 / DSH 默认权限 / DSH 默认模型；`resetNewChatSelections()` 与
  `ensureConversationSelections()` 使用有效默认。默认值保存成功后同步当前新对话
  草稿；保存失败时在页面内显示本地化错误。
- 默认选择页复用 `Options*Page('defaults')` 与 `OptionsChoiceRow` / `ModelChoiceRow`
  的 `defaults` 模式；`onDefaultOptionsChoice` 不调用网关会话接口。默认权限的
  “完全访问/自动审查”走独立 `AlertDialog` 确认；默认模型仍经过思考强度子页。
- 添加工作区入口调用 `openFolderBrowser('add', '')`；选择目录时若添加表单尚未打开则
  打开并聚焦标题输入。浏览器路径显示行可点击进入编辑态，提交通过
  `loadFolderDirectory(path, true)`，失败时保留原列表、仅更新错误；成功后退出编辑态并
  清除焦点。编辑工作区的“浏览”路径保持不变。
- `sys.symbol.lock` 已被 API 26 SDK 资源表识别且 hvigor 编译通过；`EnterKeyType.Go`、
  权限确认及 `SettingsHeader` 新增的 `defaults` 返回分支均通过 ArkTS 编译。

## 清理

- 本轮未创建临时 DSH 会话、工作区或验证设备，未调用真实配对接口；gateway 与 DSH 状态
  未改变。
- 未在真机上完成 UI 操作或创建测试文件；只尝试了安装和启动。

## 待用户解锁后的真机检查清单

1. 打开 App，确认新对话输入框上方是“图标 + 移动对话 / standard”，无胶囊背景；
2. 确认底部一行顺序为 `+`、权限图标+字样、模型图标+字样、发送键，且权限在左、模型在右；
3. 进入设置 → 对话 → 新对话默认，依次设置四项，返回新对话确认标签变化；重启 App 后
   确认本机默认仍生效；把默认权限设为完全访问时确认弹窗出现；
4. 点击侧栏添加工作区，确认直接进入目录浏览器；点击顶部路径，分别输入有效和无效绝对
   路径，确认有效切换目录、无效保留原列表并显示错误；选择一个目录后确认出现标题表单；
5. 点击任一输入区入口确认选择列表仍可打开并更新标签；编辑任意已有对话确认仅显示模型/
   权限两个底部入口。
