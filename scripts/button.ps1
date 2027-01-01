#Requires -Version 5.1
param([Parameter(Mandatory)][int]$WorkerId)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\clear.ps1"
. "$PSScriptRoot\layout.ps1"
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms,System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using System.Threading;
using System.Collections.Concurrent;

public class FooterAction : Button {
    bool hover, pressed;
    public FooterAction() {
        SetStyle(ControlStyles.OptimizedDoubleBuffer, true);
        SetStyle(ControlStyles.Selectable, false);
    }
    // A normal WinForms button focuses its own window on mouse down. Preserve
    // Orca as the foreground window through the entire click, including release.
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x21) { m.Result = new IntPtr(3); return; }
        if (m.Msg == 0x201) {
            Capture = true;
            pressed = true;
            Invalidate();
            return;
        }
        if (m.Msg == 0x202) {
            bool click = Capture && pressed && ClientRectangle.Contains(PointToClient(Cursor.Position));
            Capture = pressed = false;
            Invalidate();
            if (click) OnClick(EventArgs.Empty);
            return;
        }
        base.WndProc(ref m);
    }
    protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { hover = pressed = false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnPaint(PaintEventArgs e) {
        Graphics g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        bool light = BackColor.GetBrightness() > 0.5;
        Color ink = light ? Color.FromArgb(91,103,122) : Color.FromArgb(179,189,202);
        g.Clear(BackColor);
        if (hover) {
            using (var b = new SolidBrush(Color.FromArgb(pressed ? 36 : 18, ink)))
                g.FillRectangle(b,ClientRectangle);
            ink = light ? Color.FromArgb(33,45,65) : Color.White;
        }
        const TextFormatFlags flags = TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix |
            TextFormatFlags.SingleLine | TextFormatFlags.VerticalCenter;
        int label = TextRenderer.MeasureText(g, Text, Font, Size.Empty, flags).Width;
        int icon = (int)Math.Round(Height * 0.73);
        int gap = Math.Max(3, Height / 5);
        int left = (Width - label - icon - gap) / 2;
        if (left >= 2) {
            var state = g.Save();
            g.TranslateTransform(left, (Height-icon)/2f);
            g.ScaleTransform(icon/20f, icon/20f);
            using (var pen = new Pen(ink,1.55f)) {
                pen.StartCap = pen.EndCap = LineCap.Round;
                pen.LineJoin = LineJoin.Round;
                g.DrawLines(pen, new PointF[] {
                    new PointF(6,16), new PointF(2.7f,12.7f), new PointF(2.7f,11.3f),
                    new PointF(11.5f,2.5f), new PointF(13,2.5f), new PointF(17.5f,7),
                    new PointF(17.5f,8.5f), new PointF(10,16), new PointF(6,16)
                });
                g.DrawLine(pen,6,8,12,14);
                g.DrawLine(pen,10,16,18,16);
            }
            g.Restore(state);
            left += icon + gap;
        } else { left = Math.Max(0, (Width-label)/2); }
        TextRenderer.DrawText(g, Text, Font, new Rectangle(left,0,Width-left,Height),
            ink, flags | TextFormatFlags.EndEllipsis);
    }
}

public class ComposerButton : Form {
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr hwnd);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr hwnd, IntPtr dc);
    [DllImport("gdi32.dll")] static extern uint GetPixel(IntPtr dc, int x, int y);
    // Read only the blank margin beside the control to match Orca's theme.
    static Color MarginColor(int x, int y) {
        IntPtr dc = GetDC(IntPtr.Zero);
        try {
            uint c = GetPixel(dc, x, y);
            return Color.FromArgb((int)(c & 255), (int)(c >> 8 & 255), (int)(c >> 16 & 255));
        } finally { ReleaseDC(IntPtr.Zero,dc); }
    }
    Font labelFont;
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr value);
    public static void UsePixels() { SetThreadDpiAwarenessContext(new IntPtr(-4)); }
    public readonly FooterAction Action = new FooterAction();
    public readonly ConcurrentQueue<string> Responses = new ConcurrentQueue<string>();
    public volatile bool Disconnected;
    public IntPtr ChatWindow;
    class OwnerWindow : IWin32Window {
        public IntPtr Handle { get; set; }
    }

    public ComposerButton() {
        ShowInTaskbar = false;
        FormBorderStyle = FormBorderStyle.None;
        AutoScaleMode = AutoScaleMode.None;
        StartPosition = FormStartPosition.Manual;
        Action.Dock = DockStyle.Fill;
        Action.FlatStyle = FlatStyle.Flat;
        Action.FlatAppearance.BorderSize = 0;
        Action.Cursor = Cursors.Hand;
        Action.AccessibleRole = AccessibleRole.PushButton;
        Action.TabStop = false;
        Action.UseMnemonic = false;
        Controls.Add(Action);
        // Blocking pipe reads must stay off the UI thread.
        var reader = new Thread(() => {
            try {
                string line;
                while ((line = Console.ReadLine()) != null) Responses.Enqueue(line);
            } catch (System.IO.IOException) { }
            finally { Disconnected = true; }
        });
        reader.IsBackground = true;
        reader.Start();
    }
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override CreateParams CreateParams {
        get {
            var cp = base.CreateParams;
            cp.ExStyle |= 0x08000080; // NOACTIVATE | TOOLWINDOW
            return cp;
        }
    }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x21) { m.Result = new IntPtr(3); return; } // MA_NOACTIVATE
        base.WndProc(ref m);
    }
    public void Place(IntPtr hwnd, int x, int y, int w, int h) {
        if (ChatWindow != hwnd) Hide();
        if (Width != w || Height != h) {
            using (var path = new GraphicsPath()) {
                int d = Math.Max(6, h / 2);
                path.AddArc(0,0,d,d,180,90);
                path.AddArc(w-d,0,d,d,270,90);
                path.AddArc(w-d,h-d,d,d,0,90);
                path.AddArc(0,h-d,d,d,90,90);
                path.CloseFigure();
                var old = Region;
                Region = new Region(path);
                if (old != null) old.Dispose();
            }
            var oldFont = labelFont;
            labelFont = new Font("Microsoft YaHei UI", h * 0.57f, FontStyle.Regular, GraphicsUnit.Pixel);
            Action.Font = labelFont;
            if (oldFont != null) oldFont.Dispose();
        }
        if (!Visible || Environment.TickCount / 400 % 5 == 0)
            Action.BackColor = MarginColor(x - 2, y + h/2);
        var rect = new Rectangle(x,y,w,h);
        if (Bounds != rect) Bounds = rect;
        if (!Visible) {
            ChatWindow = hwnd;
            Show(new OwnerWindow { Handle = hwnd });
        }
    }
}
'@

[ComposerButton]::UsePixels()
$worker = Get-Process -Id $WorkerId
$form = [ComposerButton]::new()
$button = $form.Action
$button.Text = '清空上下文'
$button.AccessibleName = '清空上下文'
$script:bound = ''
$script:pending = $false
$script:until = [DateTime]::MinValue

function Get-Placement {
    $window = [ClearInput]::GetForegroundWindow()
    if (!$window.ToInt64()) { return }
    $root = $UI::FromHandle($window)
    if ($root.Current.ClassName -ne 'Chrome_WidgetWin_1' -or
        (Get-Process -Id $root.Current.ProcessId).ProcessName -ne 'Orca') { return }
    $target = Get-Target
    $buttons = @(Find-Controls $target.Composer Button | Where-Object { Test-Visible $_ })
    $names = @($buttons | ForEach-Object { $_.Current.Name })
    if (!($names -match '^(附加文件|Attach files?)$')) { return }
    $actions = @($buttons | Where-Object {
        $_.Current.Name -match '^(发送|Send|Send message|停止智能体|Stop agent|Stop generating|停止生成)$'
    })
    if ($actions.Count -ne 1) { return }

    $area = $target.Composer.Current.BoundingRectangle
    $send = $actions[0].Current.BoundingRectangle
    $models = @($buttons | Where-Object {
        (Test-ChatModel $_.Current.Name) -and $_.Current.BoundingRectangle.IntersectsWith(
            [Windows.Rect]::new($area.Left, $send.Top, $area.Width, $send.Height))
    })
    if ($models.Count -ne 1) { return }
    $bounds = @($target.Composer.FindAll('Children', $any) | ForEach-Object { $_.Current.BoundingRectangle })
    $slot = Find-ButtonSlot $area $send $models[0].Current.BoundingRectangle $bounds
    if (!$slot) { return }
    Assert-Window
    $slot.Window = $window
    $slot.Id = Get-AnchorId $window $target
    return $slot
}

$button.Add_Click({
    if ($script:pending) { return }
    try {
        $place = Get-Placement
        if (!$place -or $place.Id -ne $script:bound -or $place.X -ne $form.Left -or $place.Y -ne $form.Top) {
            $form.Hide()
            return
        }
        $script:pending = $true
        $button.Text = '检查中…'
        [Console]::WriteLine($place.Id)
        [Console]::Out.Flush()
    } catch { $form.Hide() }
})

$tick = [Windows.Forms.Timer]::new()
$tick.Interval = 400
$tick.Add_Tick({
    if ($worker.HasExited -or $form.Disconnected) {
        [Windows.Forms.Application]::ExitThread()
        return
    }
    try {
        $line = ''
        while ($form.Responses.TryDequeue([ref]$line)) {
            $button.Text = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($line))
            $script:pending = $false
            $script:until = [DateTime]::UtcNow.AddSeconds(3)
        }
        if (!$script:pending -and [DateTime]::UtcNow -gt $script:until) { $button.Text = '清空上下文' }
        $place = Get-Placement
        if (!$place) { $form.Hide(); return }
        if ($script:bound -ne $place.Id) {
            if ($script:pending) { $form.Hide(); return }
            $button.Text = '清空上下文'
        }
        $script:bound = $place.Id
        $form.Place($place.Window, $place.X, $place.Y, $place.W, $place.H)
    } catch { $form.Hide() }
})
try {
    $tick.Start()
    [Windows.Forms.Application]::Run()
} finally {
    $tick.Dispose()
    $form.Dispose()
}
