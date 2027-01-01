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
function New-TestButton($Name, $ClassName, $X, $Width, $Expandable) {
    $button = [pscustomobject]@{ Expandable = $Expandable; Current = @{
        Name = $Name; IsEnabled = $true; ClassName = $ClassName
        BoundingRectangle = [Windows.Rect]::new($X,1115,$Width,27)
    }}
    $button | Add-Member ScriptMethod GetCurrentPropertyValue { return $this.Expandable }
    return $button
}
$send = New-TestButton '发送' 'size-8' 1782 36 $false
$send.Current.IsEnabled = $false
$model = New-TestButton 'Model, Codex' 'h-6 gap-1 text-xs max-w-72' 1573 156 $true
$buttons = @(
    New-TestButton '附加文件' 'size-8' 1026 36 $false
    $model
    New-TestButton '权限' 'gap-2 size-7' 1064 31 $true
    New-TestButton '上下文' 'size-7' 1731 32 $true
    $send
)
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
foreach ($label in 'Grok 4.7 High, Grok','Claude','Other agent') {
    $model.Current.Name = $label
    Assert-Guard prepare ok
    Assert-Guard completed ok
}
$model.Current.Name = 'Model, Codex'
$model.Expandable = $false
Assert-Guard prepare unsupportedChat
$model.Expandable = $true
$model.Current.BoundingRectangle = [Windows.Rect]::new(1573,1158,156,27)
Assert-Guard prepare unsupportedChat
$model.Current.BoundingRectangle = [Windows.Rect]::new(1573,1115,156,27)
$buttons += New-TestButton 'Duplicate' 'text-xs max-w-72' 1300 100 $true
Assert-Guard completed unsupportedChat
