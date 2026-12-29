# v0.6.0-alpha.5 验证记录

验证日期：2026-12-29

版本：App `0.6.0-alpha.5`（`versionCode: 6000005`）；配套 gateway 保持 `0.6.0-alpha.3`。
环境：DSH `0.4.0-rc.1` Desktop；HarmonyOS API 26 平板（2800 × 1840）。不记录设备
序列号、LAN IP、本机路径或密钥。

## 构建

- hvigor `assembleHap --mode module -p product=default -p module=entry@default
  -p buildMode=debug --no-daemon`：**BUILD SUCCESSFUL**；签名 HAP 安装成功。
- 仅修改 `Index.ets` 中两个弹窗配置与 `rowMenuTransition()`；无新增文案或语言 key。

## 真机复核

- **白边消除**：修复前在深色模式长按工作区“移动对话”，弹窗左上圆角 30×30px 区域
  有 32 个高于 60 亮度的浅灰像素（峰值约 `rgb(104,104,104)`），放大图可见一圈亮边；
  加入 `backgroundBlurStyle: BlurStyle.NONE` 后同样区域浅灰像素为 **0**，放大图上
  圆角干净，卡片仍为 `#292929`，柔和投影可见。
- **菜单与目标行**：弹窗仍无箭头；目标行保持 `#2A2A2D` 灰色圆角背景；菜单项
  “编辑工作区 / 归档所有会话 / 归档工作区 / 删除工作区”正常显示，点击外部关闭后
  高亮恢复。
- **过渡动画**：两个 `bindPopup`（工作区行、对话行）均设置
  `transition: this.rowMenuTransition()`；弹出 130ms（透明度 + 0.96→1 缩放）与
  淡出 90ms 已编译并随弹窗打开/关闭执行，未观察到打开瞬间的硬跳变。本轮通过静态
  像素分析与单帧截图核对，未逐帧录屏量化动画曲线。
- 网关未改动，40 passed / 0 failed 沿用上一轮结果；本轮未改共享偏好或字体设置。

## 清理

- 临时截图、角部裁剪图与布局转储已删除；设备 `/data/local/tmp` 无残留。
- App 停留深色新对话页，跟随系统外观与字体。
