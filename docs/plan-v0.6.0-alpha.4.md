# v0.6.0-alpha.4 方案：侧栏与模型页界面细节

版本：App `0.6.0-alpha.4`（`versionCode: 6000004`）；配套 gateway 保持 `0.6.0-alpha.3`
（协议与后端不变）。本次仅调整 App 界面细节，不新增文案或语言 key。

## 改动

1. **添加工作区入口位置**：`SidebarHeader` 正常态图标顺序调整为
   搜索 → 视图选项 → 添加工作区 → 编辑模式。
2. **长按行菜单**：
   - 两个 `bindPopup`（工作区行、对话行）设置 `enableArrow: false`，移除箭头与
     `arrowWidth` / `arrowHeight`。
   - 弹窗底色使用 `this.pal().card`、`radius: 18`，由 builder 卡片与系统底同色同圆角，
     去掉深色模式圆角外的白边；菜单 builder 改用新增的 `floatingShadow` 语义 token
     （更柔和的投影），不再使用通用 `shadow`。
   - 新增 `rowMenuTargetBg` token（浅色 `#ECECEF`、深色 `#2A2A2D`）与
     `isRowMenuTarget(rowKey)`；工作区行与对话行在 `rowMenuKey === row.key` 时显示
     灰色圆角背景作为指示，关闭菜单后恢复原背景。
3. **工作区列表上下边缘淡出**：`Sidebar` 的 `List` 外包一层 `Stack`，上下各放置
   18vp 的 `linearGradient` 遮罩（`sidebarBg` 与同色透明之间过渡），通过
   `onScrollIndex(first, last)` 仅在还有上方/下方内容时显示，遮罩
   `.hitTestBehavior(HitTestMode.None)` 不拦截滚动与点击。
4. **去掉列表与设置行分界线**：删除侧栏底部设备/设置行原有的 `border top`。
5. **设置行更名**：`SettingsMain` 的 `SettingRow` 标签由“模型与提供商 / Models &
   providers”改为“模型 / Models”。
6. **模型页**：
   - `ModelProviderRow` 对所有行都显示 `chevron_right`（DeepSeek Account 不再例外）；
     Account 图标从错误别名 `person` 修正为 `user`。
   - `ModelsListPage` 删除独立“添加”分组标题和独立卡片，把“添加模型提供商”行并入
     提供商 `Column` 末尾；有添加行时最后一行提供商保留底部分隔线。新行图标由
     `plus_circle` 改为 `plus`；抽 `canAddModelProvider()` 统一控制显示条件。

## 主题 token

`DesignSystem.ets` 的 `Palette` 新增 `floatingShadow` 与 `rowMenuTargetBg`，浅深色
分别给出值；其余颜色不变。

## 验证

- hvigor 构建 `assembleHap`（debug）成功，安装到 API 26 平板。
- 真机核对深色/浅色两种主题：侧栏标题图标顺序、长按菜单外观与目标行高亮、
  弹窗圆角无白边、侧栏底部无分界线、设置页“模型”行、模型页箭头与合并后的添加行。
- 网关未改动，沿用 40 passed / 0 failed 的既有回归结果。
