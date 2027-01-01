<img src="icon.png" alt="" width="72" height="72">

# Clear Context for Orca

**English** · [简体中文](README.zh-CN.md)

Clear the current conversation in place with one click. In a local Orca chat on Windows, **清空上下文** (Clear Context) clears the composer and runs Orca’s built-in `/clear` command in the same pane.

![Orca chat toolbar with the eraser button to the left of the model selector](docs/toolbar.png)

> [!WARNING]
> **Save any draft you want to keep before clicking.** The plugin removes text, inline references and pending attachments without confirmation, even if `/clear` later fails. It cannot restore them. Original files on disk are untouched.

## Install

1. Download or clone this repository. If you downloaded a ZIP, extract it first.
2. In Orca, open **Settings → Plugins → Add plugin → From a folder**. Select the folder containing [orca-plugin.json](orca-plugin.json).
3. Review the [permissions](#permissions-and-privacy) and approve the trusted worker if you trust the source. No npm install or build is needed.

Use **Orca Desktop 1.4.329 or later on Windows** with Windows PowerShell 5.1. The plugin targets local native chats. It does not operate in terminals.

## Use the button

1. Keep one chat pane visible and wait for the agent to finish. For your first try, use a disposable chat.
2. Click **清空上下文** next to the eraser icon. Look to the left of the model selector or, in a narrow window, below the composer.
3. Keep Orca in front and avoid typing or switching tabs until the button reports the result. A new **Context cleared** divider confirms success.

The plugin selects and clears the editor even when it only shows a suggested follow-up. It never presses Tab to accept the suggestion. Before submitting, it checks that Orca selected the expected slash command, the editor contains only that command and no attachments remain. It submits at most once per operation. Orca controls how earlier messages appear in history.

### Compatibility and troubleshooting

The button and status messages are in Chinese. [Version 0.2.4](CHANGELOG.md) fixes a missing button in Grok chats. If you use Grok and still have 0.2.3 installed, upgrade to 0.2.4 or later.

We tested draft removal and `/clear` in **Grok and Codex** chats with Orca’s Simplified Chinese interface. Other agents, including Gemini and Antigravity, need a recognizable model selector and a matching native `/clear` command. End-to-end clearing with those agents is unverified.

| What you see | What to do |
| --- | --- |
| No button | Bring Orca to the foreground, use a single chat pane and widen it. The button hides if neither row has room. |
| 会话忙碌 or 多个窗格 | Wait for the current turn to finish or close the split view. |
| 候选项不明 or 请检查输入框 | Check the composer for leftover text and verify that the agent offers `/clear` before submitting anything manually. |
| 请确认结果 or 操作超时 | Check for a new divider before trying again. The command may already have run. The plugin never retries automatically. |

## Permissions and privacy

The [Node.js worker](src/main.ts) runs with your Windows account’s privileges. It requests no additional Orca API capabilities. It launches two local PowerShell scripts.

- [button.ps1](scripts/button.ps1) checks the foreground window and chat layout every 400 ms. It draws a floating button and samples one adjacent pixel to match the theme. The plugin hides its global status bar item, which keeps the worker active.
- [clear.ps1](scripts/clear.ps1) uses Windows UI Automation and simulated keystrokes. It checks the window, tab and editor before acting. Focus can still change between checks. Orca updates or different interface languages may change the controls it recognizes.

The plugin does not use the clipboard, log draft text, edit conversation files or send data to an external service. It does not modify Orca’s installation.

## Development

From the repository root, run these checks with the Orca CLI and Windows PowerShell. The safety and layout tests use simulated controls. The final command checks the foreground chat without changing it.

```powershell
orca plugin validate . --json
orca plugin check . --json
orca plugin test . --json
powershell.exe -NoProfile -NonInteractive -File .\tests\safety.ps1
powershell.exe -NoProfile -NonInteractive -File .\tests\layout.ps1
powershell.exe -NoProfile -NonInteractive -File .\scripts\clear.ps1
```

For type checking, run `orca plugin types . --json` to generate local declarations. With TypeScript 5.9 and `@types/node` 22 installed, run `npx tsc -p .`.

For an end-to-end test, use a disposable chat with sample text and an attachment. Verify that one click clears both and produces exactly one new divider. Also test a busy agent, split panes and a focus change. None should trigger a submission after the plugin detects the condition.

## License

[MIT](LICENSE) © 2027 li924579
