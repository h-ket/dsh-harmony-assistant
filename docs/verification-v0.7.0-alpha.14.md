# v0.7.0-alpha.14 验证记录

验证日期：2026-12-30

App `0.7.0-alpha.14`（versionCode 7000014）；网关 `0.7.0-alpha.14`。

## 构建与测试

- hvigor `assembleHap ... --no-daemon`：**BUILD SUCCESSFUL**；签名 HAP 已安装到
  HarmonyOS API 26 平板并启动。
- 网关已重载，`GET /v1/health` 返回 `0.7.0-alpha.14`。
- `node --test --test-isolation=none test/*.test.mjs`：**44 passed / 0 failed**。

## 渐隐结构与真机核对

- 顶部/底部 18vp 渐隐层改为固定遮罩，不再使用 `opacity` 或 `.animation`，也不再读取
  滚动状态；删除 `sidebarCanScrollUp / sidebarCanScrollDown` 及仅服务于它们的滚动位置、
  内容高度、视口高度字段与 `updateSidebarScrollState()`。
- 列表内容 Column 上下各留 18vp（与 `SIDEBAR_FADE_HEIGHT` 同高）；Scroll 只保留
  `sidebarListTop / sidebarListBottom` 用于行菜单位置。
- 真机截图核对：
  - 顶部停住时，首行（“移动对话”工作区标题）完整显示在留白下方，没有遮罩色带；
  - 滚动后，顶部内容稳定隐藏进固定渐隐层，不再有遮罩本身的淡入/淡出状态；
  - 滚动到底部时，末行（“wechat-knowledge”）完整可见，底部留白位于遮罩下方。
- 渐隐的最终视觉观感由用户真机验收。

## 文档

- 文档相对链接检查通过；临时脚本与测试文件已清理。
