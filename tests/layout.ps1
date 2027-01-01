$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName WindowsBase
. "$PSScriptRoot\..\scripts\layout.ps1"

# Reproduce the Gemini screenshot including the account chip at bottom right.
$area = [Windows.Rect]::new(20,55,806,152)
$send = [Windows.Rect]::new(783,135,36,36)
$model = [Windows.Rect]::new(512,139,176,28)
$account = [Windows.Rect]::new(690,182,124,25)
$workspace = [Windows.Rect]::new(30,182,204,25)
$bounds = @($send, $model, $account, $workspace, [Windows.Rect]::new(27,135,70,36))

function Assert-Layout($Expected) {
    $slot = Find-ButtonSlot $area $send $model $bounds
    if (!$slot) {
        if ($Expected -ne 'hidden') { throw 'Unexpectedly hidden' }
    } else {
        $rect = [Windows.Rect]::new($slot.X,$slot.Y,$slot.W,$slot.H)
        if (!$area.Contains($rect)) { throw 'Outside composer' }
        foreach ($box in $bounds) {
            if ($rect.IntersectsWith($box)) { throw 'Overlapping controls' }
        }
        $row = if ($rect.Top -lt $send.Bottom) { 'toolbar' } else { 'footer' }
        if ($row -ne $Expected) { throw "Expected $Expected, got $row" }
    }
    "PASS $Expected"
}

Assert-Layout toolbar
$bounds += [Windows.Rect]::new(97,135,390,36)
Assert-Layout footer
$bounds += [Windows.Rect]::new(235,182,450,25)
Assert-Layout hidden
