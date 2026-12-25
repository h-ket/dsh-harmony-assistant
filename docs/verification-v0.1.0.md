# v0.1.0 首版验证记录

验证日期：2026-12-25（Asia/Shanghai）

> 公开记录只保留通用结果；不记录设备序列号、局域网 IP、用户名、签名路径、测试会话标题和原始截图。

## 结论

首版在真实 DSH `0.3.0-rc.5` 和 HarmonyOS API 26 平板上完成了局域网配对、
共享会话、文字/图片提问、流式回答、新建对话、停止生成和网关重载恢复。
调试签名 HAP 已安装到平板。

## 1. 网关自动化测试

```powershell
cd projects/dsh-harmony-assistant/gateway
node --test --test-isolation=none test/*.test.mjs
```

最终结果：**10 passed / 0 failed**（包含多设备列表和移除测试）。

覆盖：用户/助手/工具时间线、runtime-context 过滤、未知事件、文本/思考流转换、
packed/raw baseline、配对和鉴权、工作区/会话列表、新建会话、文字和多模态 prompt、
取消、设备自助撤销、多设备列表与移除、NDJSON 快照流、管理页和非法请求。

## 2. 真实 DSH 集成

- 通过 DSH `plugin_manager install_bundle` 安装本地 `gateway`；后续修改通过对
  `include:harmony-assistant-gateway` 重新启用进行重载，均返回 `application: applied`；
- 运行中 DSH 版本：`0.3.0-rc.5`；`GET /v1/health` 返回 HTTP 200：

```json
{"ok":true,"service":"dsh-harmony-assistant-gateway","protocol":1,"version":"0.1.0"}
```

- 真实会话文字链路：创建会话 → 发送短测试消息 → 流式收到
  `snapshot/status/title/assistant/delta` → 显示最终回答；
- 真实图片链路：发送纯色测试图并询问主色，模型回答正确；
- 经 `POST /v1/pair` 配对的临时设备在调用 `POST /v1/device/revoke` 后，
  原令牌访问 `/v1/bootstrap` 返回 HTTP 401；
- 测试结束后临时设备全部撤销，只保留测试平板的已配对记录。

## 3. HarmonyOS 构建与安装

- DevEco Studio 26.0.0.865，HarmonyOS SDK 26.0.0.105 / API 26，hvigor 6.26.9；
- 未签名 HAP 在平板上以 `9568320: no signature file` 被拒；
- 通过 DevEco **Project Structure → Signing Configs** 自动生成调试签名后，
  `hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon`
  返回 **BUILD SUCCESSFUL**，生成 `entry-default-signed.hap`；
- UI 重设计后的最终签名 HAP 大小约 473 KiB
  （`app/entry/build/default/outputs/default/entry-default-signed.hap`），
  `hdc -t <设备序列号> install -r` 返回 `install bundle successfully`；
- 启动 `EntryAbility` 成功，bundleName 为 `com.dshharmonyassistant.app`。

### 签名安全

签名材料保存在本机用户目录，路径未写入仓库，也未记录在公开文档中。
`app/build-profile.json5` 由 DevEco 写入证书路径和加密口令，已从 Git 跟踪移除并忽略；
仓库只保留不含签名的 `app/build-profile.example.json5`。

## 4. 平板真机验证

平板通过 USB 连接，电脑与平板在同一局域网；实际序列号和局域网地址不记录。

| 场景 | 操作要点 | 观察结果 |
|---|---|---|
| 首次配对 | App 填局域网地址与本机管理页配对码 | 首页显示电脑在线；网关管理页出现设备 |
| 工作区 | 在切换面板选择 DSH 工作区 | 能切换并显示对应桌面会话，再切回默认工作区 |
| 共用历史 | 打开已有测试会话 | 历史文字、图片、回答和标题与 DSH 记录一致 |
| 文字提问 | 发送短文字问题 | 显示 Thinking 状态，流式显示最终回答 |
| 新对话 | 新建并发送 | 自动创建 DSH 会话，标题自动更新 |
| 图片 | 系统截图经 PhotoPicker 选图后发送 | 用户气泡显示图片，回答正确描述图片 |
| 停止生成 | 发送长回答请求后点击停止 | 状态停止，中止通知正确显示，发送按钮恢复 |
| 重载恢复 | 重载网关插件 | 页面自动恢复，无失效报错，后续仍可聊天 |
| 自助撤销 | 测试设备执行 `/v1/device/revoke` | 该令牌返回 401，平板当前配对不受影响 |

### 真机阶段发现并修复的问题

1. **工作区标题**：`workspaceRegistry.create()` 不会修改已有标题，重启后可能显示目录名。
   网关启动时只在当前标题等于目录 basename 时设置移动工作区标题；重启后确认正常且不覆盖用户自定义标题。
2. **图片占位背景**：ArkUI 八位颜色是 `#AARRGGBB`，已修正透明占位和阴影色。
3. **新对话首次发送时键盘遮住回答**：发送后调用 `FocusController.clearFocus()` 收起键盘；
   测试后确认发送即看到用户气泡、Thinking 与最终回答。
4. **设备断开只清本地**：增加 `POST /v1/device/revoke`，App“断开并重新配对”先撤销电脑端令牌再清本地。

## 5. 首版仍未做的内容

- 系统分享面板直接接收（当前通过 App 内“＋”调用系统 Photo Picker）；
- Markdown/LaTeX/代码高亮渲染（当前为原文纯文本）；
- 手机端批准/拒绝或回答 DSH 用户问题（当前仅显示审批等待提示）；
- Cloudflare Tunnel/公网访问/推送通知/插件专属界面。

## 6. UI 重设计与 Language/Appearance/Font 回归

详见 [ui-redesign.md](ui-redesign.md)。最终构建在平板上验证：

- 宽屏侧栏默认展开；欢迎态、会话页、设置页、多设备页、字号页、语言弹窗与外观菜单正常渲染；
- English ↔ 中文（含跟随系统）与 Light ↔ Dark（含跟随系统）即时切换；设置标签、当前值、
  欢迎语、输入提示、侧栏分组和通知文案随语言刷新；主题切换后图标/文字颜色正常更新；
- Font size 的 `Follow system` 关闭后可拖动到 `Largest` 并同步放大预览；随后恢复 ON 与 `Default`；
- 键盘打开时发送按钮完全可见（与输入文字同排）；发送短测试消息成功并收到流式回答；
  英文界面中的中止通知显示为 `Run ended (aborted)`；
- 多设备页实测同时列出当前平板和一个临时第二设备；从 App 确认移除后，
  服务端设备列表只剩当前平板；
- 最后恢复默认：Language=跟随系统、Appearance=跟随系统、Follow system=ON、Default 字号。

## 7. 本地测试痕迹

- 测试会话、临时配对的设备与相册测试图片属于本机测试数据，不随仓库发布；
- 当前只保留测试平板的配对记录，临时测试设备已撤销；
- 网关默认绑定局域网端口，配对码只在电脑本机管理页可见；不要在 issue 或聊天中粘贴配对码或令牌。
