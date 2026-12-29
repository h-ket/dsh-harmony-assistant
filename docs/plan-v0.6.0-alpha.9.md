# v0.6.0-alpha.9 方案：新对话默认统一弹窗与无圆圈问号

版本：App `0.6.0-alpha.9`（`versionCode: 6000009`）；gateway 保持 `0.6.0-alpha.3`。

## 改动

1. 新增 `SettingsDefaultsChoiceRow()` 与 `SettingsDefaultsPopup()`：默认工作区、默认预设模式、
   默认权限三行通过 `bindPopup` 打开 300vp 紧凑弹窗，含滚动列表与选中项强调；选中调用既有
   `onDefaultOptionsChoice` 保存，成功后关闭弹窗。设置“新对话默认”四项现全部为弹窗式。
2. 弹窗入口加入与对话选项一致的“按下快照”保护，再次点击同一入口不会重新打开；
   默认模型行也补上该保护。
3. 设置页“帮助与引导”图标改用纯文本“?”，因为系统符号中没有无圆圈的 questionmark。
