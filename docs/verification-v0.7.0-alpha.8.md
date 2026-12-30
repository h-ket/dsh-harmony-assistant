# v0.7.0-alpha.8 验证记录

验证日期：2026-12-30

App `0.7.0-alpha.8`（versionCode 7000008）；网关 `0.7.0-alpha.8`。

## 构建与测试

- hvigor `assembleHap ... --no-daemon`：**BUILD SUCCESSFUL**；签名 HAP 安装并启动到
  HarmonyOS API 26 平板。
- 网关经 DSH 插件管理器重载，健康检查返回 `0.7.0-alpha.8`。
- `node --test --test-isolation=none test/*.test.mjs`：**44 passed / 0 failed**；新增断言覆盖
  `listedByDefault` 可选包过滤、隐藏包过滤与 `builtin` 内置项列表。

## 插件分组

- 插件管理页实际显示：**已安装 · 9**、**内置 · 6**、**实验性 · 16**，页首说明内置组只读。
- 已安装组列出 dsh-obsidian、DS Harness Remote、dsh-zotero、dsh-codearts、DSH 插件市场 Pro、
  DSH Mnemon、WSL 执行环境、Archive Manager、DSH Harmony Assistant 网关等非官方包。
- 内置组只读列出子智能体、网页搜索与获取、Agent 循环、终端、自动电脑操作、会话标题。
- 实验性组列出官方包（自动授权审查、语音输入、语音朗读、思考过程机器翻译、Codex / Claude
  Code 子智能体等）。
- 依据：DSH 插件页源码把 `installedMine`（`!official`）放在“已安装”，把 `official` 包放在
  “实验性”，把客户端 `plugins.item` slot 的 `ledger.items` 放在“内置”。网关无法通过
  `pluginManager` 枚举客户端 slot，因此内置组是 DSH 0.4.0-rc.2 的只读镜像。

## 辅助模型推理等级

- 打开设置 → 模型 → 辅助模型，选择 DeepSeek-V4.1-Flash 后进入第二级“选择这个辅助模型使用的
  思考强度。”，实际显示“默认 / Low / High / Max”。
- 选择 High 保存成功，辅助模型当前值显示为
  `deepseek-official · DeepSeek-V4.1-Flash · High`。
- 验证后把辅助模型恢复为原来的 `codearts · OpenPangu-2.1-Pro · x0.07`，恢复保存成功。

## 编辑模式拖拽

测试对象为“移动对话”工作区内的 9 个对话，允许区域从第一个对话行到最后一个对话行。

1. **工作区内重排**：编辑模式手动排序下，长按第一行拖到第二行位置，松手后两行顺序交换。
2. **越界夹紧与松手回位**：用连续触摸事件从第一行拖到 WSL 工作区标题下方；拖动中的截图
   显示浮起行停在移动对话的最后一个对话行位置（WSL 标题上方），没有跟随手指进入下一个
   工作区；在该位置松手后，列表恢复拖拽前的原顺序，浮起行平滑回到原位。
3. **越界后回拉续拖**：同一手势先拖到 WSL 工作区下方，再拖回移动对话第二行位置后松手；
   行落到第二行，说明触点回到允许区域后可以继续拖动并提交。
4. 测试结束后已恢复测试前的原始顺序并退出编辑模式。

拖拽实现已从 ArkUI 原生 `ForEach.onMove` 改为 App 自绘浮起行：列表内被拖行隐藏并保留占位，
目标位置实时让位，浮起行位置按允许区域边界夹紧，松手后按落点提交或回弹。拖拽期间禁用侧栏
滚动，未实现拖拽到边缘时自动滚动。

## 文档

- 文档相对链接检查通过；临时脚本与测试文件已清理，保留必要验证截图在工作区 `.scratch/`
  （不纳入仓库）。
