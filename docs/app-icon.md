# 应用图标

应用图标来自 DSHA-Image 的双配色矢量稿。**所有应用图标的源文件、设计迭代与版本记录都
集中在项目仓库的 `DSHA-Image/` 目录；其他位置不保存应用图标的 SVG 源副本，**只保留
导出的 PNG 与图标切换/集成代码。

| 版本 | 名称 | 源文件 | 色系 |
|---|---|---|---|
| Light `0.2.0-alpha.7` | 雾蓝柔光 | `DSHA-Image/DSHA-Image.light.svg` | 高明度粉蓝底板与鲸鱼 `#7EC4E7 → #68AFDA`，背景圆 `#A9D9F0` |
| Dark `0.3.0-alpha.5` | 深海夜光 | `DSHA-Image/DSHA-Image.dark.svg` | 夜海底板 `#203C56 → #081827`，冰蓝鲸鱼 `#92D8F3 → #65BCE4`，背景圆 `#3F80A5` |

两份 SVG 都是 1024 × 1024 视口，透明圆角底板、同套鲸鱼轮廓；不含嵌入位图、可见文字、
脚本、滤镜或外链。图稿源头与接缝修复记录在 `DSHA-Image/README.md`。对外发布时仍需按
适用平台和地区要求保留 AI 生成内容的来源说明。

## 资源

| 资源 | 尺寸 | 用途 |
|---|---|---|
| `app/AppScope/resources/base/media/app_icon.png` | 432 × 432 RGBA | 主图标（Light） |
| `app/AppScope/resources/base/media/app_icon_light.png` | 432 × 432 RGBA | 备用图标 `light` |
| `app/AppScope/resources/base/media/app_icon_dark.png` | 432 × 432 RGBA | 备用图标 `dark` |
| `app/entry/src/main/resources/base/media/icon.png` | 216 × 216 RGBA | Ability 图标（Light） |
| `app/entry/src/main/resources/base/media/startIcon.png` | 216 × 216 RGBA | 启动窗口图标（Light） |

PNG 由 `DSHA-Image/` 中对应的 SVG 按目标尺寸直接栅格化（resvg，透明背景），四角 alpha 为 0；不包含参考
原图的 AIGC 元数据。

## Light / Dark 切换

`app/AppScope/app.json5` 声明两个备用图标：

```json5
"alternateIcons": [
  { "name": "light", "icon": "$media:app_icon_light" },
  { "name": "dark", "icon": "$media:app_icon_dark" }
]
```

设置 → **应用图标** 同时展示 Light 与 Dark 的预览和图块名称。选择后 App 调用

```ts
await bundleManager.setAlternateIcon('light' | 'dark')
```

成功后把选择写入本机 LocalStore（`launcherIconStyle`）并提示“已切换到 Light/Dark 图标”；
下次启动会读取该值并重新应用，保证界面选项和系统当前备用图标一致。失败（例如设备不支持
备用图标）时在图标页显示错误，保留当前图标，不写入新选择；主图标仍是 Light。

备用图标 `alternateIcons` / `setAlternateIcon` 从 HarmonyOS API 26.0.0 开始提供；在不支持
该能力的旧设备上，设置页仍可打开，但切换会安全失败并回退到主 Light 图标。

## 真机验证

- API 26 平板安装后，`bm dump -n com.dshharmonyassistant.app` 显示备用图标列表包含
  `$media:app_icon_light` 与 `$media:app_icon_dark`；
- 在设置图标页选择 Dark，界面选中框移动到 Dark、提示“已切换到 Dark 图标”，随后
  `bm dump` 的 `curAlternateIconName` 为 `"dark"`；
- 重新选择 Light 后，界面选中框回到 Light，`curAlternateIconName` 为 `"light"`；
  最终保留 Light 作为测试后的默认外观。
