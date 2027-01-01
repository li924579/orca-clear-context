function Find-ButtonSlot($Area, $Send, $Model, $Bounds) {
    $height = [int][Math]::Max(18, $Send.Height * 0.58)
    $width = [int]($height * 4.65)
    $gap = [int]($height * 0.4)
    # Prefer the free space immediately before the model selector. When the
    # toolbar is crowded, try the footer, stepping left past any account chip.
    $rows = @(
        @{ Right = $Model.Left - $gap; Top = $Send.Top + ($Send.Height - $height) / 2 }
        @{ Right = $Send.Right; Top = $Area.Bottom - $height - 1 }
    )
    foreach ($row in $rows) {
        $y = [int]$row.Top
        if ($y -lt $Area.Top -or $y + $height -gt $Area.Bottom) { continue }
        $right = [Math]::Floor([Math]::Min($row.Right, $Area.Right - $gap))
        $occupied = $Bounds | Where-Object {
            !$_.IsEmpty -and $_.Bottom -gt $y - 2 -and $_.Top -lt $y + $height + 2
        } | Sort-Object Right -Descending
        foreach ($box in $occupied) {
            if ($box.Right + $gap -le $right - $width) { break }
            if ($box.Left -lt $right + $gap) { $right = [Math]::Floor($box.Left - $gap) }
        }
        if ($right - $width -ge $Area.Left + $gap) {
            return @{ X = [int]($right - $width); Y = $y; W = $width; H = $height }
        }
    }
}
