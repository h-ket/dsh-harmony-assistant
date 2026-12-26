# dsh-harmony-assistant

DSH 的 HarmonyOS 原生助手。电脑上的 DeepSeek Harness 负责模型、工具、工作区和会话，
手机与平板通过局域网里的窄网关接入，延续 C 端聊天 App 的使用方式。

当前是 **v0.2.0-alpha.2**：在 v0.1.0 的局域网配对、共享会话、文字/图片对话、
流式回答、新对话与停止生成之上，语言与外观沿用 DSH 的共享偏好；对话区与列表按 DSH 的
过程行和视图选项调整，并换用 HDSHA 鲸鱼矢量图生成的应用图标。

## 已经实现

- **DSH Host 插件**：`gateway/` 可直接作为本地 DSH bundle 安装，复用 DSH 的
  `sessionController`、`workspaceRegistry` 和真实模型/工具运行时会话。
- **局域网配对**：电脑本机管理页显示 8 位配对码和局域网地址；App 输入地址和配对码
  换取设备令牌，电脑只保存令牌的 SHA-256 摘要；在 App 里断开连接会同时调用
  `/v1/device/revoke` 撤销该设备令牌。设置中有**多设备管理**：列出所有已配对设备、
  标记当前设备、移除其他设备（带确认），并把刷新连接、断开重配对收在同一页。
- **共享工作区与会话**：从 DSH 动态读取工作区；默认把新会话创建在“移动对话”工作区，
  也可在手机上切换其他工作区；手机、平板、电脑共用 DSH 的同一批会话。
- **DSH 视图选项**：侧栏可按 `工作区 / 工作区树 / 单一列表` 分组，按
  `手动 / 最近更新` 排序，按 `隐藏已归档 / 全部对话（含已归档）/ 仅已归档` 筛选。
  置顶会话优先，手动顺序与视图选项保存在本机；已归档会话只读，恢复需在 DSH 操作。
- **学习对话闭环**：文字、最多 4 张系统相册图片（含截图）、流式回答、停止生成、
  重新打开历史会话；实时思考与工具进度以 DSH 式可折叠过程行显示（思考摘要、工具参数/结果、
  进行中/已完成/失败状态）。
- **同步与恢复**：流式连接断开后自动重连并读取 DSH 快照；首页显示电脑在线状态；
  配对令牌和服务器地址保存在 App 本地。
- **轻量事件呈现**：最终回答、工具进度/结果、审批等待提示、会话标题变化都会进入
  手机会话界面。未知的插件事件不会让流崩溃。
- **C 端风格的全新界面**：宽屏左侧会话侧栏 + 主对话区、自定义 DSH 品牌标记、
  蓝色用户气泡、无气泡助手正文、圆角输入卡片与工作区胶囊；
  窄屏时侧栏变抽屉。
- **新应用图标**：采用 [HDSHA 矢量稿](docs/app-icon.md) 的透明浅蓝鲸鱼图标，替换桌面、
  Ability 与启动窗口资源。
- **DSH 共享偏好（v0.2）**：Language 与 Appearance 以 DSH Host 设置为唯一来源
  （`locale.preference`、`ui-theme.preference`），在 App 改也会更新 DSH 的偏好；
  支持跟随系统及 DSH 内置 8 种语言：中文、English、日本語、Español、Français、
  Deutsch、Русский、Português (Brasil)。浅色 / 深色 / 跟随系统；Font size 的 7 档
  滑块与 Follow system 仍只保存在本机（设置页明确标注）。

## 尚未包含在首版里的内容

- 系统分享面板直接接收（当前通过 App 内“＋”从相册/截图选择图片）；
- Markdown 富文本、LaTeX 和代码高亮渲染（当前保留原文显示）；
- 在手机上批准/拒绝审批或回答 DSH 的用户问题（当前提示“等待电脑端确认”）；
- 更复杂的多栏任务布局（当前宽屏为侧栏 + 主对话两栏，手机为单栏）；
- Cloudflare Tunnel、公网域名、推送通知、移动端插件专属界面。

## 目录

```text
dsh-harmony-assistant/
├─ gateway/      DSH Host 插件：局域网窄网关，纯 Node ESM，无第三方运行时依赖
├─ app/          HarmonyOS Stage 模型 ArkTS 原生工程（单个 HAP）
├─ docs/         方案、协议、开发与首版验证记录
├─ README.md
└─ AGENTS.md     给后续开发者的项目约束
```

## 快速运行

### 1. 电脑侧

当前机器的 DSH `desktop` profile 已安装并应用本仓库的 `gateway/`。首版为局域网使用，
默认监听 `0.0.0.0:17890`（只需本机使用时把插件配置的 `host` 设回 `127.0.0.1`）。
在电脑浏览器打开：

```text
http://127.0.0.1:17890
```

页面会显示：

- 8 位配对码（可更换）；
- 已配对设备（可撤销）；
- 当前可用的访问地址。

管理页会列出电脑可用的局域网 IPv4 地址，例如 `http://192.168.1.10:17890`；
配对码只在该本机页面显示，局域网访问者打不开管理页。手机/平板需要与电脑在同一局域网，
并确认 Windows 防火墙允许 Node/DSH 在专用网络接入 `17890` 端口。

网关默认把移动端新建会话放入 `<用户目录>\DSH\mobile-chat`，并在 DSH 中注册
为工作区 **移动对话**。该目录不在 `.dsh` 内部；会话本体仍由 DSH 的 `.dsh` 状态管理。

### 2. 手机 / 平板侧

用 DevEco Studio 26 打开 `app/` 并连接 HarmonyOS 7 / API 26 设备。首次构建先在
**File → Project Structure → Signing Configs** 自动生成调试签名，然后运行 `entry`。
签名后的手机安装包已在本机平板上验证。首次启动填写上一步的局域网地址与配对码即可。
对应的调试签名只保存在本机 `~/.ohos/config` 中，**不会进入 Git**：
`app/build-profile.json5` 已从版本控制中移除并由 `.gitignore` 忽略；新环境先复制
`app/build-profile.example.json5` 为 `app/build-profile.json5`，再让 DevEco 写入自动签名。

```powershell
cd projects/dsh-harmony-assistant/app
hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
```

带自动签名构建：`hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon`
（需要签名配置，否则只生成 unsigned 包）。构建产物：
`app/entry/build/default/outputs/default/entry-default-signed.hap`。

## 网关测试

```powershell
cd projects/dsh-harmony-assistant/gateway
node --test --test-isolation=none test/*.test.mjs
```

当前 **17 passed / 0 failed**。覆盖时间线整理、工具/标题/错误事件、配对鉴权、工作区/会话、
文字与图片 prompt、取消、设备自助撤销、多设备列表与移除、DSH 语言/外观偏好读写与
revision 冲突、HMR 上下文写入、工作区父级与归档/置顶元数据、NDJSON 流和历史快照。
真实 DSH 集成与平板真机验证见
[v0.2.0-alpha.2 验证记录](docs/verification-v0.2.0-alpha.2.md)（历史记录仍保留供追溯）。

## 关键文档

- [产品与首版范围](docs/product.md)
- [架构与安全边界](docs/architecture.md)
- [网关协议 v1](docs/protocol.md)
- [开发环境与命令](docs/development.md)
- [首版验证记录](docs/verification-v0.1.0.md)
- [v0.2.0-alpha.1 验证记录](docs/verification-v0.2.0-alpha.1.md)
- [v0.2.0-alpha.2 验证记录](docs/verification-v0.2.0-alpha.2.md)
- [应用图标](docs/app-icon.md)
- [DeepSeek Android 平板版 UI 调研（复刻参考）](docs/reference-deepseek-android-ui.md)
- [UI 重设计说明](docs/ui-redesign.md)
- [v0.2.0-alpha.2 方案](docs/plan-v0.2.0-alpha.2.md)
- [v0.2.0-alpha.1 方案](docs/plan-v0.2.0-alpha.1.md)
