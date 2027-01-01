#Requires -Version 5.1
[CmdletBinding()]
param([switch]$Execute, [string]$Anchor)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class ClearInput {
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
    [DllImport("user32.dll")] static extern uint SendInput(uint count, Input[] inputs, int size);

    // INPUT contains a union sized for MOUSEINPUT as well as KEYBDINPUT.
    [StructLayout(LayoutKind.Sequential)]
    struct Keyboard { public ushort key, scan; public uint flags, time; public UIntPtr extra; }
    [StructLayout(LayoutKind.Sequential)]
    struct Mouse { public int x,y; public uint data, flags, time; public UIntPtr extra; }
    [StructLayout(LayoutKind.Explicit)]
    struct Payload {
        [FieldOffset(0)] public Keyboard keyboard;
        [FieldOffset(0)] public Mouse mouse;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct Input { public uint type; public Payload data; }

    public static bool DeleteSelection(IntPtr window) {
        Input[] events = new Input[2];
        events[0].type = events[1].type = 1;
        events[0].data.keyboard.key = events[1].data.keyboard.key = 8; // VK_BACK
        events[1].data.keyboard.flags = 2;
        return Send(window, events);
    }

    public static bool TypeCommand(IntPtr window) {
        const string command = "/clear";
        Input[] events = new Input[command.Length * 2];
        for (int i = 0; i < events.Length; i++) {
            events[i].type = 1;
            events[i].data.keyboard.scan = command[i/2];
            events[i].data.keyboard.flags = (uint)(4 | (i % 2) * 2); // UNICODE, KEYUP
        }
        return Send(window, events);
    }
    static bool Send(IntPtr window, Input[] events) {
        foreach (int key in new int[] {1, 2, 13, 16, 17, 18, 91, 92})
            if (GetAsyncKeyState(key) < 0) return false;
        return GetForegroundWindow() == window &&
            SendInput((uint)events.Length, events, Marshal.SizeOf(typeof(Input))) == events.Length;
    }
}
'@

$UI = [Windows.Automation.AutomationElement]
$tree = [Windows.Automation.TreeWalker]::RawViewWalker
$any = [Windows.Automation.Condition]::TrueCondition

function Find-Controls($Parent, $Kind) {
    $condition = [Windows.Automation.PropertyCondition]::new(
        $UI::ControlTypeProperty, [Windows.Automation.ControlType]::$Kind)
    $Parent.FindAll('Descendants', $condition)
}

function Test-Visible($Element) {
    $state = $Element.Current
    return !$state.IsOffscreen -and !$state.BoundingRectangle.IsEmpty -and
        $state.BoundingRectangle.Width -gt 0 -and $state.BoundingRectangle.Height -gt 0
}

function Assert-Window {
    if ([ClearInput]::GetForegroundWindow() -ne $window) { throw 'changed' }
}

function Get-Target {
    Assert-Window
    $edits = @(Find-Controls $root Edit | Where-Object {
        $_.Current.ClassName -match '\b(tiptap|ProseMirror|xterm-helper-textarea)\b' -and (Test-Visible $_)
    })
    if (!$edits.Count) { throw 'missing' }
    if ($edits.Count -ne 1) { throw 'ambiguous' }
    $edit = $edits[0]
    if ($edit.Current.ClassName -notmatch '^tiptap ProseMirror\b') { throw 'missing' }

    # Match the native chat composer, not a different TipTap editor in Orca.
    $suggestion = $tree.GetParent($tree.GetParent($edit))
    $composer = $tree.GetParent($suggestion)
    $chat = $tree.GetParent($composer)
    # Some sessions expose the scrollable composer dock as one extra UIA group.
    if ($chat.Current.ClassName -like 'scrollbar-sleek *') { $chat = $tree.GetParent($chat) }
    if ($suggestion.Current.ClassName -notmatch '\bgroup/suggestion\b' -or
        $composer.Current.ClassName -notlike '*--chat-content-max-width*' -or
        $chat.Current.ClassName -notmatch '\bnative-chat-appearance\b') { throw 'missing' }
    # Orca may reuse the same editor across tabs. Include the selected tab in the identity.
    $cache = [Windows.Automation.CacheRequest]::new()
    $cache.Add($UI::ClassNameProperty)
    $cache.Add($UI::IsOffscreenProperty)
    $cache.Push()
    try {
        $tabs = @(Find-Controls $root Button | Where-Object {
            !$_.Cached.IsOffscreen -and $_.Cached.ClassName -match ' bg-pill-active-bg '
        })
    } finally { $cache.Pop() }
    if ($tabs.Count -ne 1) { throw 'ambiguous' }
    return @{ Edit = $edit; Composer = $composer; Chat = $chat; Tab = $tabs[0] }
}

function Get-ContentState($Edit) {
    $value = $Edit.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).Current
    if ($value.IsReadOnly) { throw 'busy' }
    $text = $Edit.GetCurrentPattern([Windows.Automation.TextPattern]::Pattern).DocumentRange.GetText(8)
    if (![string]::Equals($value.Value, $text, [StringComparison]::Ordinal)) { return 'other' }

    $nodes = $Edit.FindAll('Descendants', $any)
    if ($nodes.Count -eq 1 -and $nodes[0].Current.ControlType -eq [Windows.Automation.ControlType]::Text) {
        if ($text.Equals('/clear')) { return 'typed' }
        if ($text.Equals('/clear ')) { return 'completed' }
    }
    return 'other'
}

function Find-ModelSelector($Buttons, $Action) {
    # The permissions and usage controls can expand too. Only the model
    # selector is a compact text dropdown on the send/stop row.
    $row = $Action.Current.BoundingRectangle
    $matchesInRow = @($Buttons | Where-Object {
        $state = $_.Current
        $box = $state.BoundingRectangle
        $center = $box.Top + $box.Height / 2
        $box.Right -le $row.Left -and $center -ge $row.Top -and $center -le $row.Bottom -and
            $state.ClassName -match '(?:^|\s)text-xs(?:\s|$)' -and
            $state.ClassName -match '(?:^|\s)max-w-\S+' -and
            $_.GetCurrentPropertyValue($UI::IsExpandCollapsePatternAvailableProperty)
    })
    if ($matchesInRow.Count -eq 1) { return $matchesInRow[0] }
}

function Get-ReadyButton($Expected) {
    $current = Get-Target
    if (!$current.Tab.Equals($target.Tab) -or !$current.Edit.Equals($target.Edit) -or !$current.Chat.Equals($target.Chat) -or
        !$current.Composer.Equals($target.Composer)) { throw 'changed' }

    $buttons = @(Find-Controls $target.Composer Button | Where-Object { Test-Visible $_ })
    $names = @($buttons | ForEach-Object { $_.Current.Name })
    if ($names -match '^(停止智能体|Stop agent|Stop generating|停止生成|Queue|排队)') { throw 'busy' }
    if (!$target.Edit.Current.IsEnabled -or !$target.Edit.Current.IsKeyboardFocusable) { throw 'busy' }
    if (!($names -match '^(附加文件|Attach files?)$')) { throw 'unknown' }
    $send = @($buttons | Where-Object { $_.Current.Name -match '^(发送|Send|Send message)$' })
    if ($send.Count -ne 1) { throw 'unknown' }
    if (!(Find-ModelSelector $buttons $send[0])) { throw 'unsupportedChat' }
    if ($Expected -eq 'prepare') {
        Assert-Window
        return $send[0]
    }
    $lists = @(Find-Controls $target.Composer List)
    if ($lists.Count -ne 1) { throw 'unknown' }
    if ($lists[0].FindAll('Children', $any).Count -ne 0 -or
        $names -match '移除|删除附件|取消附加|Remove |Detach ') { throw 'attachment' }

    if ((Get-ContentState $target.Edit) -ne $Expected) {
        throw 'input'
    }
    if (!$send[0].Current.IsEnabled) { throw 'busy' }
    Assert-Window
    return $send[0]
}

function Assert-EditorFocus {
    if (!$target.Edit.Current.HasKeyboardFocus -or !$target.Edit.Equals($UI::FocusedElement)) { throw 'changed' }
    Assert-Window
}

function Get-SelectedCommand {
    $item = $UI::FocusedElement
    if ($item.Equals($target.Edit)) { return $null }
    if ($item.Current.AutomationId -notlike 'native-chat-picker-*-option-*') { throw 'changed' }
    $container = $tree.GetParent($tree.GetParent($item))
    if ($container.Current.ClassName -like 'scrollbar-sleek *') { $container = $tree.GetParent($container) }
    if (!$container.Equals($target.Chat)) { throw 'changed' }
    if ($item.Current.Name -cnotmatch '^/clear (清除对话上下文|清[空除]对话(历史记录|历史)?|Clear conversation context|Clear conversation history|Clear the conversation)$' -or
        !(Test-Visible $item) -or !$item.Current.IsEnabled -or
        !$item.GetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected) {
        throw 'picker'
    }
    return $item
}

function Get-ClearMarkers {
    Find-Controls $target.Chat Separator | Where-Object {
        $_.Current.Name -in '上下文已清除', 'Context cleared'
    } | ForEach-Object { $_.GetRuntimeId() -join ',' }
}

function Get-AnchorId($Window, $Target) {
    return "$($Window.ToInt64()),$($Target.Edit.GetRuntimeId() -join ','),$($Target.Tab.GetRuntimeId() -join ',')"
}

function Clear-Composer {
    $null = Get-ReadyButton prepare
    # Only invoke Orca's own remove-attachment controls inside this composer.
    # Each removal can also change the inline document and re-render the buttons.
    $previousCount = [int]::MaxValue
    while ($true) {
        $remove = @(Find-Controls $target.Composer Button | Where-Object {
            $_.Current.Name -in '移除附件','Remove attachment' -and
            $_.Current.ClassName -like 'absolute *' -and $_.Current.IsEnabled
        })
        if (!$remove.Count) { break }
        if ($remove.Count -ge $previousCount) { throw 'attachment' }
        $previousCount = $remove.Count
        $null = Get-ReadyButton prepare
        $remove[0].GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
        Start-Sleep -Milliseconds 120
        $null = Get-ReadyButton prepare
    }

    $target.Edit.SetFocus()
    Start-Sleep -Milliseconds 70
    $null = Get-ReadyButton prepare
    # Always select the entire editor, even if Chromium exposes only a hint.
    # Verify the command after typing instead of classifying the original draft.
    $pattern = $target.Edit.GetCurrentPattern([Windows.Automation.TextPattern]::Pattern)
    $pattern.DocumentRange.Select()
    Start-Sleep -Milliseconds 70
    $null = Get-ReadyButton prepare
    Assert-EditorFocus
    if (![ClearInput]::DeleteSelection($window)) { throw 'input' }
    Start-Sleep -Milliseconds 150
    $null = Get-ReadyButton prepare
    Assert-EditorFocus
}

function Invoke-ClearContext {
    $window = [ClearInput]::GetForegroundWindow()
    if (!$window.ToInt64()) { return 'inactive' }
    $root = $UI::FromHandle($window)
    if ($root.Current.ClassName -ne 'Chrome_WidgetWin_1' -or
        (Get-Process -Id $root.Current.ProcessId).ProcessName -ne 'Orca') { return 'inactive' }
    $target = Get-Target
    if ($Anchor -and $Anchor -ne (Get-AnchorId $window $target)) { return 'changed' }
    if (!$Execute) {
        $null = Get-ReadyButton prepare
        return 'ready'
    }

    $previous = @(Get-ClearMarkers)
    Assert-Window
    Clear-Composer
    if (![ClearInput]::TypeCommand($window)) { return 'input' }

    # The slash picker takes accessibility focus. Never send a global Enter key.
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        Start-Sleep -Milliseconds 50
        Assert-Window
        $item = Get-SelectedCommand
        if ($item -and (Get-ContentState $target.Edit) -eq 'typed') { break }
    } while ($timer.ElapsedMilliseconds -lt 1500)
    if (!$item) { return 'picker' }
    $null = Get-ReadyButton typed
    $choose = $item.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern)
    if (!$item.Equals((Get-SelectedCommand))) { return 'changed' }
    Assert-Window
    $choose.Invoke()

    # Only a completed command (including the space inserted by Orca) can be sent.
    $timer.Restart()
    do {
        Start-Sleep -Milliseconds 50
        Assert-Window
        $focus = $UI::FocusedElement
        if ($target.Edit.Equals($focus)) { break }
        if (!$item.Equals($focus)) { return 'changed' }
    } while ($timer.ElapsedMilliseconds -lt 1200)
    Assert-EditorFocus
    $send = Get-ReadyButton completed
    $submit = $send.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern)
    if ((Get-ContentState $target.Edit) -ne 'completed') { return 'input' }
    Assert-EditorFocus
    try {
        $submit.Invoke()
        $timer.Restart()
        do {
            Start-Sleep -Milliseconds 100
            Assert-Window
            if (!$send.Current.IsEnabled) {
                $fresh = @(Get-ClearMarkers | Where-Object { $_ -notin $previous })
                if ($fresh.Count -eq 1) { return 'submitted' }
            }
        } while ($timer.ElapsedMilliseconds -lt 2500)
    } catch { return 'uncertain' }
    return 'uncertain'
}

if ($MyInvocation.InvocationName -eq '.') { return }

# Only fixed status codes cross the process boundary. Never echo Automation exceptions or drafts.
try {
    Invoke-ClearContext
} catch {
    $code = $_.Exception.Message
    if ($code -in 'missing','ambiguous','changed','unknown','busy','attachment','unsupportedChat','input','picker') {
        $code
    } else {
        'failed'
    }
}
