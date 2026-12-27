# 多模型代码审查记录：v0.3.0-alpha.1

日期：2026-12-27  
范围：`dsh-harmony-assistant` 的未提交 v0.3.0-alpha.1 diff（App + gateway + docs）  
审查模型：GLM-5.3、Hy4 flash（分别独立只读审查，不共享发现）。两者均重跑网关测试，
确认无 `state.json`、令牌、签名材料或测试专用代码进入 diff。

## 已采纳并修复

| 发现 | 处置 |
|---|---|
| 外部在 DSH/另一设备归档或删除当前会话后，手机刷新仍保持可发送 | `refreshBootstrap()` 成功后调用活动会话一致性检查并关闭失效对话；`POST /v1/sessions/:id/prompts` 增加归档只读 409 `sessions/archived-readonly`；新增回归测试 |
| `archivedWorkspacesReadOnly()` 读取失败时 fail-open，暴露本应归档的工作区/会话 | 改为 503 `workspaces/archive-state-unavailable` 失败关闭，并记录错误；新增回归测试 |
| 新增的管理错误码没有 App 映射，非中文界面会显示中文服务端文案 | 补齐改名/归档能力缺失、失败、标题无效、归档只读、归档状态不可用等映射；新增 12 个多语言 key（六语言各 194） |
| 重命名输入框 `maxLength(80)` 会让长标题被静默截断 | 移除该客户端上限，标题由 DSH 的校验与投影作为唯一事实来源 |
| 行菜单、选择态和长按入口缺少无障碍语义 | 活动行三点增加“对话操作”标签，会话行按编辑/普通模式提供选择态与长按描述，工作区行提供长按管理描述；装饰性选择圆圈隐藏，添加工作区图标不再朗读为可操作 |
| 代码块“已复制”只按 block id 判断，两个消息中同 index 的代码块串状态 | 复制状态 key 改为 `消息 id/直播范围 + block id`，Markdown builder 逐层传入 scope |
| 重命名错误一律 400，标题无效被 App 说成“标题为空” | 网关区分 `session/not-found`→404、`session/title-invalid`→400、`gateway/internal`→503、其他→400 `sessions/rename-failed`；App 文案区分空与无效 |
| 确认弹层用 `.replace('{title}', ...)`，标题含 `$$`/`$&` 会被 JS 特殊替换 | 改为 `split('{title}').join(title)` 字面量插入 |
| 归档工作区未检查运行中的会话 | 网关在保留工作区时也检查该工作区内运行中会话并返回 409；归档全部会话继续用 DSH 原子检查 |
| `safeUrl` 只截断空格，可能把制表符/控制字符带入 `openLink` | 改为截断任意 `<=32` 或 127 控制字符，仍只允许 http(s) |
| 刷新后残留菜单锚点、后台计时器、取消的拖拽状态 | 刷新时清理菜单与锚点；`aboutToDisappear` 清理长按/复制计时器；选择操作/开始编辑清理拖拽状态；长按菜单在 `rowActionBusy` 时拒绝重入；删除空的未使用方法 |

## 接受的设计边界（不阻塞本次）

- `/v1/sessions/actions` 的多 id 逐项调用不是跨 id 事务（alpha.3 已有行为，协议已注明）；
  失败后客户端重新 bootstrap 取权威集合，不把部分成功当全成功。
- 运行中检查依赖 `sessionController.list()` 的摘要，与 DSH/Archive Manager 调用之间仍有
  很窄的检查后使用竞态；Archive Manager 的 `deleteSession` 没有原子活动检查。网关已做
  可用的前置拒绝，未尝试绕过 DSH 私有活动探测接口。
- 工作区重名检查覆盖全部已注册工作区（包括已归档），遵循 DSH 注册表标题唯一语义；
  已归档工作区对 App 不可见，但直接调用配对 API 仍可能按 id 操作——未扩大暴露面，
  后续可加 archived-id 404 守卫。
- 长按菜单是 420ms 计时器，不是系统可发现上下文菜单；屏幕阅读器已补标签/描述，但未用
  TalkBack 真机走读。拖拽/取消回弹/边缘滚动由 ArkUI 原生 `.onMove` 负责，未加触觉。
- Markdown 仍是原生 GFM 子集；未追平 KaTeX/脚注/全语言 Shiki，转义竖线表格与 fence
  长度等细边界按文档边界接受；图片语法仍为安全可点击链接。
- 活动行三点菜单的 320ms 点击抑制计时器仍存在，极端快速点按可能吞掉一次行点击；
  不影响菜单动作本身，后续可改为更精确的事件路由。

## 审查后验证

- 网关测试：**28 passed / 0 failed**（含新增归档提示拒绝与失败关闭回归）。
- App：应用审查修复后 hvigor 再构建成功，签名 HAP 安装成功。
- 因平板在最终构建安装后自动锁屏，审查后的最终二进制没有再次真机 UI 冒烟；此前同功能
  集的真机结果与这一限制已写入 `docs/verification-v0.3.0-alpha.1.md`。
