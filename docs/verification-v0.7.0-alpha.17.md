# v0.7.0-alpha.17 验证记录

验证日期：2026-12-30

App `0.7.0-alpha.17`（versionCode 7000017）；网关 `0.7.0-alpha.17`。

## 构建与测试

- hvigor `assembleHap ... --no-daemon`：**BUILD SUCCESSFUL**；签名 HAP 已安装到
  HarmonyOS API 26 平板并启动。
- 网关已重载，`GET /v1/health` 返回 `0.7.0-alpha.17`。
- `node --test --test-isolation=none test/*.test.mjs`：**44 passed / 0 failed**。

## DSHA-Image 图像素材目录

- `DSHA-Image` 作为主仓库普通目录纳入提交；目录内只有图像素材、说明和导出脚本，没有
  嵌套 `.git`；主仓库也没有 `.gitmodules` 或子模块配置。
- 应用图标、空对话插画、权限/工作区/预设小图标的矢量源、预览、原始参考图与版本记录
  都在 `DSHA-Image/` 中；`docs/assets/` 已移除，仓库其他位置只保留运行用 PNG、生成的
  `DshGlyphs.ets` 与集成代码。
- `DSHA-Image/README.md` 记录应用图标 PNG 的导出目标（AppScope 432 × 432、Ability /
  启动窗口 216 × 216）与小图标生成命令。
- 小图标源 `DSHA-Image/icons/*.svg` 共 8 个（权限 5 个盾牌、工作区文件夹、预设填充
  与节点）。运行 `python DSHA-Image/scripts/export-glyphs.py` 生成
  `app/entry/src/main/ets/ui/DshGlyphs.ets`；生成后的 8 个路径数据与迁移前逐项比较，
  仅多了空白分隔，规范化后完全一致；重新构建成功。
- 菜单、搜索、编辑、删除、置顶、箭头等系统符号仍由 HarmonyOS `SymbolGlyph` 提供，
  未迁入 DSHA-Image（非自绘素材）。

## 图标与品牌

- 真机启动 alpha.17 后空对话页插画、工作区文件夹、预设三节点、权限盾牌均正常显示；
  设置 → 应用图标 页面说明显示“应用图标由 DSHA-Image 提供，可选择 Light 或 Dark。”，
  Light / Dark 预览正常。
- 空对话插画运行资源改名为 `dsha_image_chat_light/dark.png`，对应 `app.media.*`
  引用同步；主仓库不再保留发布用矢量副本，图稿只保存在 `DSHA-Image/` 中。
- 主项目与 `DSHA-Image/` 的受跟踪文本中已检索不到旧图像品牌名（大小写不敏感）；SVG 的
  `<title>` / `<desc>`、设置说明、无障碍文本与六种语言翻译均已改为 `DSHA-Image`。
- App 启动器显示名仍为 `DSHA`；`bundleName`、网关包名、`/v1/health` 的 service 名和
  模型设置加密 AAD 未改。

## 边界与未覆盖

- 应用图标 PNG 未重新栅格化：Light / Dark 矢量母版的几何与配色未变，仅品牌名与存放
  位置调整；原导出 PNG 仍与母版对应。
- 未重新切换系统桌面图标（图标页面仅打开核对），备用图标切换路径本轮未改动。
- 文档相对链接检查通过；临时截图、布局文件与生成临时文件已清理。
