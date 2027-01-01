# Run with Windows PowerShell 5.1. No real window, keyboard or mouse is used.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\scripts\clear.ps1"

function Assert-Content($Hint, $Content, $Break, $Expected) {
    $text = $Content
    $nodes = @()
    if ($Content.Length) {
        $nodes += @{ Current = @{ ControlType = [Windows.Automation.ControlType]::Text; Name = $Content; ClassName = '' } }
    }
    if ($Break) {
        $text += [char]10
        $nodes += @{ Current = @{ ControlType = [Windows.Automation.ControlType]::Text; ClassName = 'ProseMirror-trailingBreak' } }
    }
    $range = [pscustomobject]@{ Text = $text }
    $range | Add-Member ScriptMethod GetText {
        param($limit)
        if ($limit -lt 0) { return $this.Text }
        return $this.Text.Substring(0, [Math]::Min($limit, $this.Text.Length))
    }
    $edit = [pscustomobject]@{ Current = @{ Name = $Hint }; Nodes = $nodes; Range = $range }
    $edit | Add-Member ScriptMethod FindAll { return ,$this.Nodes }
    $edit | Add-Member ScriptMethod GetCurrentPattern {
        param($kind)
        if ($kind -eq [Windows.Automation.ValuePattern]::Pattern) {
            return @{ Current = @{ IsReadOnly = $false; Value = $this.Range.Text } }
        }
        return @{ DocumentRange = $this.Range }
    }
    $actual = Get-ContentState $edit
    if ($actual -ne $Expected) { throw "Expected $Expected, got $actual" }
    Write-Output "PASS editor -> $Expected"
}

$suggestion = '帮我补一下单元测试'
$longHint = '建议继续检查边界条件' * 12
Assert-Content '输入 @ 或 /' '输入 @ 或 /' $true other
Assert-Content $suggestion $suggestion $true other
Assert-Content $longHint $longHint $true other
Assert-Content $suggestion '' $true other
Assert-Content $suggestion $suggestion $false other
Assert-Content $suggestion '用户草稿' $true other
Assert-Content $suggestion '/clear' $false typed
Assert-Content $suggestion '/clear ' $false completed

$target = @{
    Tab = 'tab-a'; Chat = 'chat'; Composer = 'composer'
    Edit = @{ Current = @{ IsEnabled = $true; IsKeyboardFocusable = $true } }
}
$send = @{ Current = @{ Name = '发送'; IsEnabled = $false } }
$buttons = @(@{ Current = @{ Name = '附加文件' } }, @{ Current = @{ Name = 'Model, Codex' } }, $send)
$attachments = [pscustomobject]@{ Items = @() }
$attachments | Add-Member ScriptMethod FindAll { return ,$this.Items }
$state = 'empty'
$currentTab = 'tab-a'
$foreground = $true

function Get-Target { $copy = $target.Clone(); $copy.Tab = $currentTab; return $copy }
function Assert-Window { if (!$foreground) { throw 'changed' } }
function Find-Controls($Parent, $Kind) {
    if ($Kind -eq 'Button') { return $buttons }
    if ($Kind -eq 'List') { return $attachments }
    throw 'unexpected query'
}
function Test-Visible { return $true }
function Get-ContentState { return $state }

function Assert-Guard($Expected, $Result) {
    try {
        $found = Get-ReadyButton $Expected
        if ($found -ne $send) { throw 'wrong button' }
        $actual = 'ok'
    } catch { $actual = $_.Exception.Message }
    if ($actual -ne $Result) { throw "Expected $Result, got $actual" }
    Write-Output "PASS $Expected -> $Result"
}

Assert-Guard prepare ok
$state = 'other'
Assert-Guard prepare ok
Assert-Guard typed input
$state = 'typed'
Assert-Guard completed input
$state = 'empty'
$attachments.Items = @('image')
Assert-Guard prepare ok
Assert-Guard typed attachment
$attachments.Items = @()
$send.Current.IsEnabled = $true
Assert-Guard prepare ok
$send.Current.Name = '停止智能体'
Assert-Guard prepare busy
Assert-Guard typed busy
$send.Current.Name = '发送'
$state = 'typed'
Assert-Guard completed input
$state = 'completed'
Assert-Guard completed ok
$currentTab = 'tab-b'
Assert-Guard prepare changed
Assert-Guard completed changed
$currentTab = 'tab-a'
$foreground = $false
Assert-Guard prepare changed
Assert-Guard completed changed
$foreground = $true
$buttons[1].Current.Name = 'Gemini Neon Med, Antigravity'
Assert-Guard prepare ok
$buttons[1].Current.Name = 'Model, Gemini CLI'
Assert-Guard completed ok
$buttons[1].Current.Name = 'Other agent'
Assert-Guard prepare unsupportedChat
Assert-Guard completed unsupportedChat
