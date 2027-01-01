<img src="icon.png" alt="" width="72" height="72">

# Orca 一键清空上下文

[English](README.md) · **简体中文**

在 Windows 版 Orca 的本机原生聊天里，点击 **清空上下文**，插件会清空输入框，并在当前窗格执行 Orca 内置的 `/clear` 命令。

![Orca 聊天工具栏，清空上下文按钮位于模型选择器左侧](docs/toolbar.png)

> [!WARNING]
> **请先保存需要保留的草稿。** 点击后，插件会直接清除文字、引用和待发附件，不再询问。即使后续 `/clear` 执行失败，插件也无法恢复这些内容。磁盘上的原文件不受影响。

## 安装

1. 下载或克隆本仓库。如果下载的是 ZIP 压缩包，请先解压。
2. 在 Orca 打开 **设置 → 插件 → 添加插件 → 从文件夹**，选择包含 [orca-plugin.json](orca-plugin.json) 的目录。
3. 阅读[权限与隐私](#权限与隐私)，确认信任来源后批准运行可信工作进程。无需安装 npm 依赖或编译插件。

需要 **Windows 桌面版 Orca 1.4.329 或更高版本**及 Windows PowerShell 5.1。插件仅用于本机原生聊天，不操作终端。

## 使用方法

1. 只保留一个可见的聊天窗格，等待智能体结束当前任务。首次使用建议新建一个测试会话。
2. 点击模型选择器左侧带橡皮擦图标的 **清空上下文**。工具栏空间不足时，按钮会移到输入框下方的空位。
3. 保持 Orca 在前台，等待按钮显示结果。期间请勿输入文字或切换标签页。聊天中出现新的 **上下文已清除** 分隔线，即表示操作成功。

即使输入框只显示灰色的下一句建议，插件也会直接全选清空，不会按 Tab 接受建议。提交前，插件会核对原生命令候选项，确认输入框里只有清空命令、没有待发附件。每次操作最多提交一次。旧消息在历史记录中的显示方式由 Orca 决定。

### 兼容性与常见问题

按钮和状态提示使用中文。[0.2.4 版](CHANGELOG.md)修复了 Grok 会话中不显示清空按钮的问题。如果你使用 Grok，且仍安装着 0.2.3 版，请升级到 0.2.4 或更高版本。

已在 Orca 简体中文界面的 **Grok 和 Codex** 会话中实测清除草稿并执行 `/clear`。Gemini、Antigravity 等其他智能体需要有插件能识别的模型选择器，并提供匹配的原生 `/clear` 命令。这些智能体的完整清空流程尚未实测。

| 现象或提示 | 处理方法 |
| --- | --- |
| 看不到按钮 | 将 Orca 切到前台，只保留一个聊天窗格并适当加宽。如果工具栏和输入框下方都放不下按钮，插件会隐藏它。 |
| 会话忙碌、多个窗格 | 等待当前任务结束，或退出分屏。 |
| 候选项不明、请检查输入框 | 检查是否有残留文字，并确认当前智能体支持 `/clear`，再决定是否手动提交。 |
| 请确认结果、操作超时 | 先查看是否出现了新的分隔线。命令可能已经执行，插件不会自动重试。 |

## 权限与隐私

[Node.js 工作进程](src/main.ts) 以当前 Windows 用户的权限运行，不申请额外的 Orca API 权限。它会启动两个本地 PowerShell 脚本。

- [button.ps1](scripts/button.ps1) 每 400 毫秒检查前台窗口和聊天布局，绘制浮动按钮，并读取按钮旁边一个像素的颜色来匹配主题。插件通过隐藏的全局状态栏项保持工作进程运行。
- [clear.ps1](scripts/clear.ps1) 通过 Windows UI Automation 和模拟按键操作输入框。插件会核对窗口、标签页和编辑器，但两次检查之间仍可能发生焦点切换。Orca 更新或界面语言变化也可能影响控件识别。

插件不使用剪贴板，不记录草稿内容，不修改会话文件或 Orca 安装文件，也不会自行向外部服务发送数据。

## 本地开发与测试

在项目根目录用 Orca CLI 和 Windows PowerShell 执行以下检查。安全测试和布局测试使用模拟控件。最后一条命令只检查前台聊天，不修改输入框。

```powershell
orca plugin validate . --json
orca plugin check . --json
orca plugin test . --json
powershell.exe -NoProfile -NonInteractive -File .\tests\safety.ps1
powershell.exe -NoProfile -NonInteractive -File .\tests\layout.ps1
powershell.exe -NoProfile -NonInteractive -File .\scripts\clear.ps1
```

如需类型检查，先运行 `orca plugin types . --json` 生成本机类型声明。准备好 TypeScript 5.9 和 `@types/node` 22 后，执行 `npx tsc -p .`。

端到端测试请使用独立会话，放入可丢弃的文字和附件。确认点击一次后两者均被清空，且只出现一条新的分隔线。另行测试智能体忙碌、分屏和焦点切换，确认插件检测到这些情况后停止提交。

## 许可证

[MIT](LICENSE) © 2027 li924579
