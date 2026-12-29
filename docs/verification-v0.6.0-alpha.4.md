# v0.6.0-alpha.4 验证记录

验证日期：2026-12-29

版本：App `0.6.0-alpha.4`（`versionCode: 6000004`）；配套 gateway 保持
`0.6.0-alpha.3`，协议与后端代码未改。环境：DSH `0.4.0-rc.1` Desktop；
HarmonyOS API 26 平板（2800 × 1840）。不记录设备序列号、LAN IP、本机路径或密钥。

## 构建

- hvigor：`assembleHap --mode module -p product=default -p module=entry@default
  -p buildMode=debug --no-daemon`，**BUILD SUCCESSFUL**；签名 HAP 经
  `hdc install -r` 安装成功并启动。
- 本轮只改 UI 与两个主题 token，无新增 `t()` key；六语言表保持各 403 个唯一 key。
- 版本：App `app.json5` 为 `0.6.0-alpha.4` / `6000004`，页面版本常量同步；
  网关 `package.json` / `GATEWAY_VERSION` 保持 `0.6.0-alpha.3`。

## 真机 UI 核对

- **侧栏顶行**：从左到右为 搜索 → 视图选项 → 添加工作区（folder-plus）→ 编辑模式。
- **长按目标行高亮**：长按工作区“移动对话”后，该行布局背景为 `#FF2A2A2D`（深色）/
  `#FFECECEF`（浅色），带 14vp 圆角；关闭弹窗后恢复透明。长按对话“1加1等于几”
  同样出现灰色圆角背景。
- **长按菜单**：无箭头；菜单卡片保持“编辑工作区 / 归档所有会话 / 归档工作区 /
  删除工作区”或“重命名 / 置顶 / 删除”；深色模式下圆角外像素为暗色
  （`rgb(14,14,14)` 等）不再有白色边缘；浅色模式下圆角为柔和阴影过渡。
  菜单内容使用 `floatingShadow` 柔和投影。
- **侧栏列表淡出**：列表外包 `Stack` 后点击、长按与行菜单均正常。当前列表内容未
  超出视口（含临时调大字号验证），因此 `sidebarCanScrollUp/Down` 均为 false，未显示
  多余遮罩；上下 18vp 渐变遮罩与 `onScrollIndex` 判定逻辑已编译通过，需在会话更多、
  列表溢出时出现（本轮未在真机制造溢出数据）。
- **分界线**：工作区列表与底部“HarmonyOS 设备 / 电脑在线”设置入口之间直接衔接，
  无顶部横线。
- **设置页**：分组仍为“模型”，其下入口行文本由“模型与提供商”改为“模型”。
- **模型页**：DeepSeek Account 显示右侧小箭头且图标为账号轮廓；DeepSeek API、
  opencode-go、CodeArts、WorkBuddy 等行保持箭头；模型列表末尾的“+ 添加模型提供商”
  与提供商行同处一张卡片内，加号为无外圆的 `plus`，不再有独立“添加”标题与卡片。

## 外观恢复与清理

- 验证中曾切到浅色主题；结束后通过设置→外观恢复“跟随系统”，共享配置
  `ui-theme.preference` 为 `system`（系统当前深色），App 停留深色新对话页。
- 临时截图与布局转储均已删除；设备 `/data/local/tmp` 与 `.scratch` 无本轮残留。
- 网关回归本次未重跑（未改网关；此前为 40 passed / 0 failed，健康检查返回
  `0.6.0-alpha.3`）。
