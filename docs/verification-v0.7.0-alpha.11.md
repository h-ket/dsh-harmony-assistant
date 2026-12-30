# v0.7.0-alpha.11 验证记录

验证日期：2026-12-30

App `0.7.0-alpha.11`（versionCode 7000011）；网关 `0.7.0-alpha.11`。

## 构建与测试

- hvigor `assembleHap ... --no-daemon`：**BUILD SUCCESSFUL**；签名 HAP 已安装到
  HarmonyOS API 26 平板。
- 网关健康检查返回 `0.7.0-alpha.11`。
- `node --test --test-isolation=none test/*.test.mjs`：**44 passed / 0 failed**。

## 拖拽结构

- 侧栏按工作区改为独立 `List`：工作区行在 `List` 外作为父级，对话行只在其所属工作区
  `List` 的 `ForEach.onMove` 中；外部 `Scroll` 负责侧栏滚动。
- 保持工作区行与对话行的原紧凑行距；目标位置夹紧到工作区边缘，松手保留在边界行，
  未松手拖回可继续移动。
- 编辑模式内部核对：工作区 `List` 内原生拖拽可重排；拖到其他工作区方向后停在当前
  工作区最后一行。未继续做额外真机验证，最终交互由用户验收。

## 文档

- 文档相对链接检查通过；临时脚本与测试文件已清理。
