# 开发环境与命令

## 图像素材目录

- `DSHA-Image/` 是主仓库内的图像素材目录，保存应用图标、空对话插画与权限/工作区/预设等
  自定义小图标的矢量源、预览、导出脚本和版本记录；仓库其他位置只保留运行用 PNG、生成的
  `app/entry/src/main/ets/ui/DshGlyphs.ets` 与集成代码，不保留矢量源副本。
- 更新应用图标或插画时修改 `DSHA-Image/` 中的源并导出运行 PNG；更新小图标时修改
  `DSHA-Image/icons/*.svg`，在主仓库根目录执行
  `python DSHA-Image/scripts/export-glyphs.py` 重新生成 `DshGlyphs.ets`，然后与主仓库
  其余改动一起提交。

## 已验证环境（2026-12-27）

| 组件 | 版本 / 位置 |
|---|---|
| DSH | 0.4.0-rc.1，Desktop profile `desktop` |
| Node.js | v26.13.1（系统）；DSH 内置 Electron Node v24.22.3 |
| DevEco Studio | 26.0.0.865 |
| HarmonyOS SDK | 26.0.0.105 / API 26 Release |
| hvigor / ohpm | 6.26.9 / 26.0.0.630 |
| Node 测试运行器 | Node 内置 `node:test` |
| App 目标 | targetSdkVersion `6.1.1(24)`，compatibleSdkVersion `5.0.0(12)`，设备实测 API 26 |

2026-12-26～27 真机验证设备：HarmonyOS API 26 平板（型号、设备序列号、局域网地址与本机
路径均不记录）。通过 `hdc install -r entry-default-signed.hap` 安装，完成了对话、共享偏好、
编辑模式、手动长按拖拽、会话/工作区管理菜单、DSH 式 Markdown 和图标验证；当前真机证据与遗留限制见
[verification-v0.3.0-alpha.1.md](verification-v0.3.0-alpha.1.md)；历史记录见
[v0.2.0-alpha.2](verification-v0.2.0-alpha.2.md)、
[v0.2.0-alpha.1](verification-v0.2.0-alpha.1.md) 与
[v0.1.0](verification-v0.1.0.md)。

当前 App 为 `0.7.0-alpha.17`，配套网关为 `0.7.0-alpha.17`。DSH 0.4 的适配过程与实测记录见
[gateway-dsh-0.4.md](../gateway/docs/gateway-dsh-0.4.md)，v0.5 的图形化目录选择、工作区
编辑、对话选项和图标验证见 [v0.5.0-alpha.1 验证记录](verification-v0.5.0-alpha.1.md)；
输入区与默认设置调整见 [v0.5.0-alpha.2 验证记录](verification-v0.5.0-alpha.2.md)；
空对话页的 DSHA-Image 插画、素材与 Light / Dark 真机核对见
[v0.5.0-alpha.3 验证记录](verification-v0.5.0-alpha.3.md) 与 [对话空态插画](chat-artwork.md)；
alpha.4 把工作区/预设入口移到插画下方并与插画整组居中，见
[v0.5.0-alpha.4 验证记录](verification-v0.5.0-alpha.4.md)；宽屏对话列表与对话页的
可拖动分隔条、220–440vp 范围与重启持久化见
[v0.5.0-alpha.5 验证记录](verification-v0.5.0-alpha.5.md)；alpha.6 将握柄限制为仅拖动
时显示，并把最小宽度设为默认 270vp（范围 270–440vp），见
[v0.5.0-alpha.6 验证记录](verification-v0.5.0-alpha.6.md)；模型设置页、加密写入
通道与安全边界见 [v0.6.0-alpha.1 验证记录](verification-v0.6.0-alpha.1.md)。
归档状态读取降级与平板连接恢复见 [v0.6.0-alpha.2 验证记录](verification-v0.6.0-alpha.2.md)；多模型审查与加固见 [v0.6.0-alpha.3 验证记录](verification-v0.6.0-alpha.3.md) 与 [多模型审查](../multi-model-review.md)。
侧栏与模型页界面细节调整见 [v0.6.0-alpha.4 验证记录](verification-v0.6.0-alpha.4.md)。
弹窗圆角白边修复与短过渡动画见 [v0.6.0-alpha.5 验证记录](verification-v0.6.0-alpha.5.md)。
设置外观弹窗与对话区小弹窗、模型/推理等级二级弹窗的淡出切换见
[v0.6.0-alpha.6 验证记录](verification-v0.6.0-alpha.6.md)。
弹窗重复点击、侧栏行样式、拖动边框与编辑工作区弹窗调整见
[v0.6.0-alpha.7 验证记录](verification-v0.6.0-alpha.7.md)。
编辑工作区文件夹组、默认/辅助模型弹窗、标题预设与侧栏细节见
[v0.6.0-alpha.8 验证记录](verification-v0.6.0-alpha.8.md)。
设置“新对话默认”四项统一为紧凑弹窗与无圆圈问号图标见
[v0.6.0-alpha.9 验证记录](verification-v0.6.0-alpha.9.md)。
设置插件管理页（bundle 列表与启停）见
[v0.7.0-alpha.1 验证记录](verification-v0.7.0-alpha.1.md)。
插件管理页按 DSH 区分官方 / 实验性 / 社区插件见
[v0.7.0-alpha.2 验证记录](verification-v0.7.0-alpha.2.md)。

## 网关开发

```powershell
cd projects/dsh-harmony-assistant/gateway
node --test --test-isolation=none test/*.test.mjs
```

为什么加 `--test-isolation=none`：当前 DSH 的 workspace-write 沙箱不允许 Node 测试运行器
为每个测试文件再 `spawn` 一个带管道子进程；关闭隔离后在本进程运行同一批测试。

代码入口：

- `src/index.js`：DSH 插件 `apply(ctx, config)`，依赖注入和生命周期；
- `src/gateway.js`：HTTP 路由、配对、工作区/会话、NDJSON 流；
- `src/store.js`：配对码/设备令牌摘要持久化；
- `src/timeline.js`：DSH 事件 → 移动时间线归一化。

安装/更新本机 DSH bundle 使用 DSH 的插件管理能力（`plugin_manager install_bundle` 或
桌面 **Plugins → Add plugin**），目标目录为绝对路径 `.../dsh-harmony-assistant/gateway`。
不要手改 `.dsh/profiles/desktop/package.json` 或 `cordis.patch.yml`。

## HarmonyOS App 开发

DevEco Studio 打开 `app/`。命令行构建：

```powershell
$env:JAVA_HOME = 'C:\Program Files\Huawei\DevEco Studio\jbr'
$env:DEVECO_SDK_HOME = 'C:\Program Files\Huawei\DevEco Studio\sdk'
$env:Path = 'C:\Program Files\Huawei\DevEco Studio\tools\node;C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin;' + $env:Path
cd projects/dsh-harmony-assistant/app
hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
```

如果当前会话是 workspace-write 沙箱，hvigor 在 `~/.hvigor` 缓存里创建符号链接/写文件会
得到 EPERM；这次构建通过一次获得审批的提权命令完成。正常在 DevEco Studio 里或普通
PowerShell 中运行不需要该处理。

签名由 DevEco **File → Project Structure → Signing Configs → 自动生成签名** 写入本机
`app/build-profile.json5`（该文件已从 Git 跟踪移除并加入 `.gitignore`，只含本机证书路径
和加密口令）。新环境先执行 `Copy-Item app/build-profile.example.json5 app/build-profile.json5`
再让 DevEco 生成签名。`assembleHap` 的输出：

- 签名成功：`app/entry/build/default/outputs/default/entry-default-signed.hap`；
- 未配置签名：`entry-default-unsigned.hap`（平板会以 9568320 `no signature file` 拒绝安装）。

真机安装/启动命令（替换设备序列号）：

```powershell
hdc -t <设备序列号> install -r app/entry/build/default/outputs/default/entry-default-signed.hap
hdc -t <设备序列号> shell aa start -a EntryAbility -b com.dshharmonyassistant.app
```

### App 配置注意

- `module.json5` 只申请 `ohos.permission.INTERNET` 与系统 Photo Picker，无需存储权限。
- 应用图标在 `AppScope/app.json5` 声明 `alternateIcons`（Light/Dark），运行时切换使用
  API 26 的 `bundleManager.setAlternateIcon`；资源与验证方式见 [应用图标](app-icon.md)。
- `resources/base/profile/network_config.json` 允许明文 HTTP（首版局域网 `http://` 必需）。
- `bundleName` 为开发期占位 `com.dshharmonyassistant.app`，正式发布前请按你拥有的域名调整。
- 不在工程内保存任何签名证书；`.gitignore` 已排除 p12/p7b/cer/csr 和本地 `build-profile.json5`。

## 代码地图

| 文件 | 作用 |
|---|---|
| `gateway/src/timeline.js` | 事件折叠、live stream 帧转换、标题提取 |
| `gateway/src/gateway.js` | HTTP API、管理员页、流生命周期 |
| `gateway/src/store.js` | 配对码、设备令牌哈希、持久化 |
| `app/.../models/Models.ets` | REST/流类型与 UI 视图项映射 |
| `app/.../service/GatewayClient.ets` | REST 客户端、GatewayError、URL 归一化 |
| `app/.../service/LocalStore.ets` | Preferences 保存服务器地址、设备令牌与本机界面偏好（字体、视图、侧栏宽度等） |
| `app/.../service/SecureChannel.ets` | 模型设置写入的 RSA-OAEP + AES-256-GCM 混合信封 |
| `app/.../pages/Index.ets` | 全部页面、流式解析、状态管理、选图上传 |
| `app/.../ui/Markdown.ets` | 无依赖 Markdown 解析（GFM 子集、任务列表、对齐表格与轻量代码高亮 token） |
| `app/.../ui/DesignSystem.ets` | 主题 palette 与字体档位 |
| `app/.../ui/I18n.ets` | 中/英与六种额外语言的界面词典 |
| `app/.../entryability/EntryAbility.ets` | 入口 Ability |

## 调试建议

- 网关日志：`%USERPROFILE%\.dsh\harmony-assistant-gateway\gateway.log`；
- 状态：同目录 `state.json`（**包含配对码，不要提交或分享**）；
- 停止运行中的 DSH 网关/重载插件后端口释放；再启动后日志出现 `listening on ...`；
- 手机连不上时先确认：插件 `host` 是否为 `0.0.0.0`、Windows 防火墙入站、手机与电脑同网段、
  使用的是管理页列出的局域网 IPv4 地址而不是 `127.0.0.1`；
- 不要将日志中的配对码或设备令牌贴到 issue/聊天记录里。

自动审查状态显示与语音输入网关接口见 [v0.7.0-alpha.4 验证记录](verification-v0.7.0-alpha.4.md)；
移动端审批与归档管理器失效域缓存恢复见 [v0.7.0-alpha.5 验证记录](verification-v0.7.0-alpha.5.md)；
审批卡片移入对话流见 [v0.7.0-alpha.6 验证记录](verification-v0.7.0-alpha.6.md)。
运行中排队发送与插话发送见 [v0.7.0-alpha.7 验证记录](verification-v0.7.0-alpha.7.md)。
插件分组、辅助模型推理等级与拖拽边界见 [v0.7.0-alpha.8 验证记录](verification-v0.7.0-alpha.8.md)。
恢复原生拖拽与外扩一行边界见 [v0.7.0-alpha.9 验证记录](verification-v0.7.0-alpha.9.md)。
工作区分组原生拖拽与边界落位见 [v0.7.0-alpha.10 验证记录](verification-v0.7.0-alpha.10.md)。
每个工作区独立 List 的原生拖拽见 [v0.7.0-alpha.11 验证记录](verification-v0.7.0-alpha.11.md)。
侧栏渐隐、编辑模式切换与抽屉动画见 [v0.7.0-alpha.12 验证记录](verification-v0.7.0-alpha.12.md)。
原位淡出淡入、编辑行动画修正、宽屏分栏侧栏收放与窄屏抽屉推拉见
[v0.7.0-alpha.13 验证记录](verification-v0.7.0-alpha.13.md)。
侧栏列表固定边缘渐隐见 [v0.7.0-alpha.14 验证记录](verification-v0.7.0-alpha.14.md)。
对话流过程聚合、审批卡片样式、本地排队与单按钮切换见
[v0.7.0-alpha.15 验证记录](verification-v0.7.0-alpha.15.md)。
工作区与工作区树中的同级工作区拖拽、DSH 原图权限/工作区/预设图标见
[v0.7.0-alpha.16 验证记录](verification-v0.7.0-alpha.16.md)。
DSHA-Image 图像素材目录接入与图像资源、文案统一改为 DSHA-Image 见
[v0.7.0-alpha.17 验证记录](verification-v0.7.0-alpha.17.md)。
