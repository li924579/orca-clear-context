# 更新日志 / Changelog

## 0.2.4

### 简体中文

- 修复 Grok 原生会话中不显示「清空上下文」按钮、无法执行清空操作的问题。旧版只识别几个预设的智能体名称，遗漏了 Grok。
- 按钮定位和执行前检查现在都根据工具栏布局和下拉控件特征识别模型选择器。如果找不到唯一匹配项，插件会隐藏按钮并阻止执行。
- 在 Windows 上分别使用 Grok 和 Codex 实测。每次点击后，输入框中的测试草稿被清除，当前会话新增一条上下文清除记录。

### English

- Fixed a missing Clear Context button that prevented clearing native Grok chats. The previous list of recognized agent names omitted Grok.
- Button placement and preflight checks now identify the model selector by its dropdown properties and toolbar position. If exactly one selector cannot be identified, the plugin hides the button and blocks the operation.
- Verified on Windows with Grok and Codex. In each test, one click removed the sample draft and added one context-cleared divider to the same chat.
