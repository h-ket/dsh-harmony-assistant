# v0.7.0-alpha.10 验证记录

验证日期：2026-12-30

App `0.7.0-alpha.10`（versionCode 7000010）；网关 `0.7.0-alpha.10`。

## 构建与测试

- hvigor `assembleHap ... --no-daemon`：**BUILD SUCCESSFUL**；签名 HAP 已安装并启动到
  HarmonyOS API 26 平板。
- 网关健康检查返回 `0.7.0-alpha.10`。
- `node --test --test-isolation=none test/*.test.mjs`：**44 passed / 0 failed**。

## 拖拽结构

- 侧栏按工作区改为 `ListItemGroup` 渲染：工作区行是组头，对话行只在所属工作区组的
  `ForEach.onMove` 中；不再使用统一扁平列表或自绘浮层。
- 组内按置顶状态夹紧；松手保留在边界行，未松手拖回允许区域可继续移动。
- 单一列表视图不启用拖拽排序。
- 按用户要求未做额外真机验证，最终交互由用户验收。

## 文档

- 文档相对链接检查通过；临时脚本与测试文件已清理。
