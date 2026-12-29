# dsh-harmony-assistant 开发约定

- 产品形态是 C 端 DeepSeek 式聊天 App 的交互骨架 + 电脑 DSH 的远程能力；
  不要重新引入“学习 / 辅助开发 / 许愿式开发”三个模式作为 App 结构。
- 电脑端只做 DSH Host 插件（`gateway/`）；手机端是薄客户端，不保存模型 Key，
  不本地编排 Agent，不暴露 DSH Web UI、文件浏览器或任意工具入口；插件管理仅限经设备令牌鉴权的插件包列表与
  启停（不暴露安装、移除、更新或配置）。
- 会话、工作区、模型、工具在电脑上的 DSH 中共用。移动端默认新建会话进入独立
  “移动对话”工作区；默认目录必须在 `.dsh` 之外，可由插件配置覆盖。
- 第一优先级是学习链路：图片/截图 + 文字 → 流式回答 → 追问 → 恢复历史。
  远程任务控制和插件专属 UI 兼容属于后续阶段，接口保留扩展位即可。
- 未知 DSH 事件、未知插件贡献必须安全降级，不要让移动端流失败。
- 不提交 `state.json`、设备令牌、签名材料、API Key 或用户图片。
- `app/build-profile.json5` 可能含 DevEco 自动生成的加密签名口令，已被 Git 忽略；
  版本控制里只保留 `app/build-profile.example.json5`，不要强制把本地文件加回 Git。
- 修改网关后运行 `gateway` 的 `node --test --test-isolation=none test/*.test.mjs`；
  修改 App 后必须用 hvigor 实际编译通过，并在设备/模拟器可用时做真实网络验证。
- 网关修改已安装到 profile 的本地 bundle 后，使用 DSH 插件重载/重新启用验证生效，
  不要手工直接编辑 profile 的 `package.json` 或 `cordis.patch.yml`。
