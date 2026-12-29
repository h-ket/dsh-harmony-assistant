# v0.6.0-alpha.9 验证记录

验证日期：2026-12-30

版本：App `0.6.0-alpha.9`（`versionCode: 6000009`）；gateway 保持 `0.6.0-alpha.3`。
环境：HarmonyOS API 26 平板（2800 × 1840）；设备保持唤醒。

## 构建

- hvigor `assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug
  --no-daemon`：**BUILD SUCCESSFUL**；签名 HAP 安装并启动。

## 真机核对

- **帮助图标**：设置页“帮助与引导”左侧为无圆圈的“?”文本图标，与其它图标对齐。
- **新对话默认**：设置 → 新对话默认，四行（默认工作区 / 默认预设模式 / 默认权限 / 默认模型）
  保持统一列表样式。
  - 默认工作区：弹出 300vp 紧凑弹窗，列出移动对话 / WSL-workspace / Windows-workspace，
    当前项有强调底色与对勾。
  - 默认预设模式：弹出预设列表弹窗；点击当前 `standard` 后弹窗关闭并保存。
  - 默认权限：弹出只读 / 工作区内写入 / 完全访问 / 自动审查弹窗并带说明。
  - 默认模型：保持两行摘要弹窗（模型 / 推理等级），点“模型”进入模型列表。
- 未新增语言 key；网关未改动（沿用 40 passed / 0 failed）；临时文件已删除。
