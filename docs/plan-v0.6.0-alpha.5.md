# v0.6.0-alpha.5 方案：弹窗圆角白边与弹出闪烁

版本：App `0.6.0-alpha.5`（`versionCode: 6000005`）；配套 gateway 保持 `0.6.0-alpha.3`。
仅调整 App 行菜单弹窗，不新增文案或语言 key。

## 问题与修复

1. **深色圆角白边**：`bindPopup` 的自定义弹窗默认带 `BlurStyle.COMPONENT_ULTRA_THICK`
   背景模糊材质，深色模式下卡片圆角抗锯齿外沿出现一圈约 `rgb(104,104,104)` 的浅灰边。
   两个行菜单弹窗（工作区行、对话行）补充 `backgroundBlurStyle: BlurStyle.NONE`，
   继续用 `popupColor: this.pal().card` 与 `radius: 18` 提供同色圆角底；菜单卡片保留
   `floatingShadow` 柔和投影。
2. **弹出闪烁**：新增 `rowMenuTransition()`，使用
   `TransitionEffect.asymmetric(OPACITY.combine(scale 0.96→1)).animation(130ms, EaseOut),
   OPACITY.animation(90ms, EaseIn)`，通过 `bindPopup` 的 `transition` 字段让弹窗
   极短地淡入+轻微放大、淡出消失，避免瞬间跳变。

## 验证

- hvigor 重新构建并安装，真机深色模式下打开工作区行菜单，放大检查圆角：修复前
  左上角 30×30 区域有 32 个 >60 亮度像素，修复后为 0；菜单边框干净、阴影仍在。
- 弹出/关闭与目标行灰色背景指示正常；过渡动画 130ms/90ms 已编译生效。
- 网关未改动，沿用 40 passed / 0 failed。
