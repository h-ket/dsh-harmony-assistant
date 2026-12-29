# v0.6.0-alpha.6 方案：外观与对话区小弹窗、模型/推理等级两级选择

版本：App `0.6.0-alpha.6`（`versionCode: 6000006`）；配套 gateway 保持 `0.6.0-alpha.3`。
仅改 App 界面与交互，不新增语言 key。设置里的“新对话默认”保留原全屏选择页与草稿流程。

## 1. 设置“外观”弹窗

- `bindPopup` 补齐 `backgroundBlurStyle: BlurStyle.NONE`、`radius: 16` 与
  `transition: this.rowMenuTransition()`，与长按行菜单同一处理，去掉深色圆角外的
  背景模糊亮边并加入极短弹出/退出过渡。
- `AppearanceMenu()` 投影改用 `floatingShadow`（半径 28、下移 10），与行菜单一致；
  底色仍为 `pal().card`，选项、宽度与选中对勾不变。

## 2. 对话区入口改为小弹窗

- `OptionEntry` 的四个入口（新对话工作区、预设模式；输入区权限、模型）不再调用底部
  整宽弹层，而是各自通过 `bindPopup` 打开同一个 `ChatOptionPopup()` builder：
  300vp 宽、无箭头、无遮罩、16vp 圆角、卡片底色、无背景模糊、`floatingShadow`、
  130ms 淡入 + 0.96→1 缩放 / 90ms 淡出。工作区与预设向下弹出，权限与模型向上弹出。
- 列表内容沿用 `OptionsChoiceRow` / `ModelChoiceRow`（传入 `chat` 模式）：选中项
  `accentSoft` 圆角底 + accent 对勾；列表超过 380vp 时在弹窗内滚动；首次加载显示
  已有“读取对话选项…”提示；失败信息在弹窗顶部显示。
- 移除只服务于旧弹层的 `ConversationOptionsSheet`、`OptionsSheetHeader`、
  `OptionsSummaryRow`、`OptionsMainPage`、`optionsSheetTitle`、`optionsMainNote`、
  `optionsPageBack` 以及 `showConversationOptions` / `conversationOptionsPage` 等状态。
  原 `optionsSheetBusy` / `optionsSheetError` 更名为 `chatOptionBusy` /
  `chatOptionError`。`OptionsWorkspacePage('defaults')` 等默认值页面继续复用。

## 3. 模型入口：模型 / 推理等级两行

- 模型入口弹窗主页面为两行摘要（`ChatOptionSummaryRow`），分别显示“模型”与
  “推理等级”，值来自当前选择（新对话草稿或当前会话的模型，无则为默认模型）。
  推理等级未指定时显示“默认”。
- 点击“模型”切到 `ChatOptionModelList()`：按提供商分组列出模型。选中后直接提交：
  新对话写入 `newChatModelProvider` / `newChatModelId` 与模型默认档位；已有会话调用
  `updateSessionModel`。重新点击当前模型只关闭弹窗，不重置已选档位。
- 点击“推理等级”切到 `ChatOptionEffortList()`：标题为当前模型名，选项包含“默认”
  （提交空档位，由 DSH 使用模型默认）与当前模型 `reasoning.efforts` 中的实际档位；
  档位与说明来自模型目录，因此随模型变化。已有会话调用 `updateSessionModel` 并带上
  新的 `reasoningEffort`；新对话写入 `newChatReasoningEffort`。无可用档位的模型仍可
  查看并选择“默认”。
- 移除仅用于旧流程的 `modelDraftProvider/Id/Name/Effort` 与 `modelDraftEfforts()`；
  `settingsModelDraft*`（新对话默认页）保持不变。

## 4. 淡出后淡入的页面切换

- `switchChatOptionPage(page)` 不直接替换内容，而是记录 `chatOptionPendingPage` 并把
  `chatOptionPopupVisible` 置为 false，让当前页面以 90ms 淡出。
- 在 `OptionEntry` 的 `bindPopup.onStateChange` 中，收到旧弹窗 `isVisible === false`
  后，若存在待切换页，则在同一锚点更新 `chatOptionPopupPage` 并重新设为可见，新页面以
  130ms 淡入 + 轻微缩放出现。页面切换由隐藏事件驱动，不使用定时器，不受动画时长影响。
- 点击外部仍由 `autoCancel` 关闭并清理状态；选择项的异步写回期间 `chatOptionBusy`
  禁用行点击，成功后才关闭弹窗，失败时保留弹窗并显示错误。关闭清空待切换页，避免残留。
- 权限“完全访问 / 自动审查”仍先弹出二次确认；确认后按当前是新对话还是已有会话写回。
  浮层移除了原来的“发送第一条消息时生效 / 立即应用到当前对话”说明文字，该语义不变。

## 5. 验证

- hvigor 重建并在 API 26 平板真机核对深色与浅色：外观弹窗圆角无亮边、过渡生效；
  对话区四类入口及模型两行弹窗的布局、滚动、选中、切换、写回与外部关闭。
- 为观察 130ms/90ms 的中间帧，临时将 `rowMenuTransition()` 放慢到 1800ms/1400ms
  构建验证包，按 ~0.6s 间隔抓帧确认淡出、空档、淡入与缩放；期间发现并修复了最初
  定时器方案与隐藏事件的竞态（改为上述事件驱动），随后恢复 130ms/90ms 构建最终包。
- 详见 [验证记录](verification-v0.6.0-alpha.6.md)。
