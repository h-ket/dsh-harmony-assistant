# v0.5.0-alpha.3 验证记录

验证日期：2026-12-28

版本：App `0.5.0-alpha.3`（`versionCode: 5000003`）；配套 gateway 保持
`0.5.0-alpha.1`，协议和代码未变。

环境：DSH `0.4.0-rc.1`；HarmonyOS API 26 平板（2800 × 1840，已解锁）。
文档不记录设备序列号、LAN IP 或本机路径。

## 构建与自动检查

- 版本：`app/AppScope/app.json5` 为 `0.5.0-alpha.3` / `5000003`，`Index.ets`
  版本常量同步；`gateway/package.json` 与 `GATEWAY_VERSION` 保持
  `0.5.0-alpha.1`，本轮没有改动 `gateway/`、协议或网关偏好读写。
- 插画资源：两份 PNG 均为 1280 × 1344 RGBA，四角 alpha 为 0；删除圆角底板后的
  SVG 为 `viewBox="166 132 800 840"`。Light / Dark 源稿版本分别为
  `0.2.0-alpha.7` / `0.3.0-alpha.5`，素材与生成步骤见 [对话空态插画](chat-artwork.md)。
- hvigor：`assembleHap --mode module -p product=default -p module=entry@default
  -p buildMode=debug --no-daemon`，**BUILD SUCCESSFUL**；签名 HAP 经
  `hdc install -r` 安装成功。真机设置页版本行显示 `0.5.0-alpha.3`。
- 网关回归：`node --test --test-isolation=none test/*.test.mjs`，进程退出码 0，
  **35 passed / 0 failed**。
- 本地化：本轮没有新增可见字符串或语言 key，六种额外语言表不变。

## 真机界面验证

- **空态替换**：Light、Dark 两种外观下，空对话页中央均显示 DSHA-Image 太阳与鲸鱼；
  层级中只有图片节点 `chat-empty-art`，不再出现旧空态的 `BrandMark` 或
  “想从哪里开始？”文字。没有整页背景图片、额外底板、面板或叠加背景层。
- **尺寸与透明度**：深色最终空态布局节点为 `[1538,601][1938,1021]`，即
  400 × 420px / 160 × 168vp，节点 `opacity` 为 `0.550000`；浅色截图核对同一尺寸、
  对应 Light 稿，代码中不透明度为 0.82。两种主题都保留 DSHA-Image 原稿颜色。
- **已有对话**：打开已有会话“1加1等于几”，消息正常显示，`chat-empty-art` 节点
  数量为 0；再点新对话回到空态后插画恢复。没有额外背景或覆盖层叠在输入区、侧栏或
  消息上。
- **主题与外观恢复**：测试中通过 App 设置切换 Light / Dark，验证两套资源；结束后在
  外观中选回**跟随系统**，DSH 共享配置 `ui-theme.preference` 为 `system`。系统当前
  为深色，最终 App 停留在深色的新对话空态页。

## 清理与范围

- 临时截图、布局转储、下载的栅格化工具与网关测试日志均已删除；
  设备 `/data/local/tmp` 的 `v053*` 临时文件全部清除，没有提交截图。
- 未创建、删除或编辑任何 DSH 会话或工作区；只为界面核对打开了一个已有会话。除为
  验证主题而更新并在结束时设为 `system` 的共享外观偏好外，没有修改 DSH 数据、
  网关配置或账户信息。
- 已知边界：只核对宽屏平板的空态与已有对话；未新增手机竖屏、字号、其他语言或模型
  行为测试（本次仅替换图片与两个主题透明度）。
