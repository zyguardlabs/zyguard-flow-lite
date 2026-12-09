Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

function Resolve-ToolPath {
    param([string]$ExeName)
    $local = Join-Path $PSScriptRoot ("scrcpy\" + $ExeName)
    if (Test-Path $local) { return $local }
    $parent = Join-Path (Split-Path $PSScriptRoot -Parent) ("scrcpy\" + $ExeName)
    if (Test-Path $parent) { return $parent }
    $cmd = Get-Command $ExeName -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $parent
}

$adbPath    = Resolve-ToolPath "adb.exe"
$scrcpyPath = Resolve-ToolPath "scrcpy.exe"
$backupRoot = Join-Path $PSScriptRoot "Backup"
$ssRoot     = Join-Path $PSScriptRoot "Screenshot"
$recRoot    = Join-Path $PSScriptRoot "Rekaman"

function Get-DeviceLabel {
    param([string]$Serial)
    if (-not $Serial) { return "Android" }
    $mfg = (& $adbPath -s $Serial shell getprop ro.product.manufacturer 2>$null | Out-String).Trim()
    $mod = (& $adbPath -s $Serial shell getprop ro.product.model 2>$null | Out-String).Trim()
    if ($mfg -and $mod) {
        if ($mod.ToLower().StartsWith($mfg.ToLower())) { return $mod }
        return "$mfg $mod"
    }
    if ($mod) { return $mod }
    return "Android ($Serial)"
}

function Get-DeviceTailscaleIp {
    param([string]$Serial)
    if (-not $Serial) { return $null }
    $ipDump = (& $adbPath -s $Serial shell "ip -f inet addr show 2>/dev/null" 2>$null) -join "`n"
    foreach ($m in [regex]::Matches($ipDump, 'inet\s+(100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.\d+\.\d+)/')) {
        return $m.Groups[1].Value
    }
    return $null
}

function Get-ActiveAdbTarget {
    $lines = & $adbPath devices 2>$null
    foreach ($line in $lines) {
        if ($line -match '^([^\s]+)\s+device$') { return $matches[1] }
    }
    return $null
}

function Invoke-Adb {
    param([string]$Arguments)
    if (-not (Test-Path $adbPath)) {
        [System.Windows.Forms.MessageBox]::Show("adb.exe tidak ditemukan di:`n$adbPath", "Error")
        return
    }
    $target = Get-ActiveAdbTarget
    $fullArgs = if ($target) { "-s $target $Arguments" } else { $Arguments }
    Start-Process -FilePath $adbPath -ArgumentList $fullArgs -WindowStyle Hidden
}

Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing @"
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public class WinApi {
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Auto)]
    public static extern IntPtr FindWindow(string lpClassName, string lpWindowName);
    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")]
    public static extern bool ReleaseCapture();
    [DllImport("user32.dll")]
    public static extern int SendMessage(IntPtr hWnd, int Msg, int wParam, int lParam);
    [DllImport("user32.dll")]
    public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);
    [DllImport("user32.dll")]
    public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("shell32.dll", CharSet = CharSet.Auto)]
    public static extern int ExtractIconEx(string lpszFile, int nIconIndex, IntPtr[] phiconLarge, IntPtr[] phiconSmall, int nIcons);
    [DllImport("user32.dll")]
    public static extern bool DestroyIcon(IntPtr hIcon);
    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
}

[StructLayout(LayoutKind.Sequential)]
public struct RECT { public int Left, Top, Right, Bottom; }

public class ResizableForm : Form {
    private const int HTLEFT = 10, HTRIGHT = 11, HTTOP = 12, HTTOPLEFT = 13,
                      HTTOPRIGHT = 14, HTBOTTOM = 15, HTBOTTOMLEFT = 16, HTBOTTOMRIGHT = 17;
    private const int WM_NCHITTEST = 0x84;
    private const int Grip = 6;

    protected override void WndProc(ref Message m) {
        if (m.Msg == WM_NCHITTEST && this.WindowState == FormWindowState.Normal) {
            Point pos = this.PointToClient(new Point(m.LParam.ToInt32()));
            bool left = pos.X < Grip, right = pos.X >= this.ClientSize.Width - Grip;
            bool top = pos.Y < Grip, bottom = pos.Y >= this.ClientSize.Height - Grip;
            if (top && left) { m.Result = (IntPtr)HTTOPLEFT; return; }
            if (top && right) { m.Result = (IntPtr)HTTOPRIGHT; return; }
            if (bottom && left) { m.Result = (IntPtr)HTBOTTOMLEFT; return; }
            if (bottom && right) { m.Result = (IntPtr)HTBOTTOMRIGHT; return; }
            if (left) { m.Result = (IntPtr)HTLEFT; return; }
            if (right) { m.Result = (IntPtr)HTRIGHT; return; }
            if (top) { m.Result = (IntPtr)HTTOP; return; }
            if (bottom) { m.Result = (IntPtr)HTBOTTOM; return; }
        }
        base.WndProc(ref m);
    }
}
"@

function Get-ScrcpyHwnd {
    $p = Get-Process scrcpy -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
    if ($p) { return $p.MainWindowHandle }
    return [WinApi]::FindWindow($null, "Layar Android (Umum)")
}

function Send-ScrcpyKey {
    param([string]$Keys)
    $hwnd = Get-ScrcpyHwnd
    if ($hwnd -ne [IntPtr]::Zero) {
        [WinApi]::SetForegroundWindow($hwnd) | Out-Null
        Start-Sleep -Milliseconds 120
        [System.Windows.Forms.SendKeys]::SendWait($Keys)
        return $true
    }
    [System.Windows.Forms.MessageBox]::Show("Jendela layar mirroring (scrcpy) belum terbuka.", "Info")
    return $false
}

# --- PALET WARNA DARK FLUENT ---
$cBg        = [System.Drawing.Color]::FromArgb(24, 24, 27)
$cBar       = [System.Drawing.Color]::FromArgb(18, 18, 21)
$cTabBg     = [System.Drawing.Color]::FromArgb(30, 30, 35)
$cBtn       = [System.Drawing.Color]::FromArgb(44, 44, 50)
$cBtnHover  = [System.Drawing.Color]::FromArgb(63, 63, 70)
$cAccent    = [System.Drawing.Color]::FromArgb(37, 99, 235)
$cTeal      = [System.Drawing.Color]::FromArgb(13, 148, 136)
$cGreen     = [System.Drawing.Color]::FromArgb(22, 163, 74)
$cAmber     = [System.Drawing.Color]::FromArgb(180, 83, 9)
$cDanger    = [System.Drawing.Color]::FromArgb(153, 27, 27)
$cCloseRed  = [System.Drawing.Color]::FromArgb(196, 43, 28)
$cPinActive = [System.Drawing.Color]::FromArgb(45, 55, 72)
$cMuted     = [System.Drawing.Color]::FromArgb(161, 161, 170)

$fontBtn   = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
$fontSec   = New-Object System.Drawing.Font("Segoe UI", 8, [System.Drawing.FontStyle]::Bold)
$fontTitle = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)
$fontBar   = New-Object System.Drawing.Font("Segoe MDL2 Assets", 10)
$fontTab   = New-Object System.Drawing.Font("Segoe UI", 8.5, [System.Drawing.FontStyle]::Bold)

# --- FORM UTAMA (KOMPAK & RESPONSIF) ---
$form = New-Object ResizableForm
$form.Text = "Panel Kontrol Android (Umum)"
$form.Size = New-Object System.Drawing.Size(370, 505)
$form.MinimumSize = New-Object System.Drawing.Size(320, 440)
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
$form.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
$form.Location = New-Object System.Drawing.Point(40, 60)
$form.BackColor = $cBg
$form.ForeColor = [System.Drawing.Color]::White
$form.TopMost = $true
$form.Padding = New-Object System.Windows.Forms.Padding(1)

# --- CUSTOM TITLE BAR ---
$titleBar = New-Object System.Windows.Forms.Panel
$titleBar.Dock = [System.Windows.Forms.DockStyle]::Top
$titleBar.Height = 34
$titleBar.BackColor = $cBar

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = "   Panel Kontrol Android (Umum)"
$lblTitle.UseMnemonic = $false
$lblTitle.Dock = [System.Windows.Forms.DockStyle]::Fill
$lblTitle.Font = $fontTitle
$lblTitle.ForeColor = [System.Drawing.Color]::White
$lblTitle.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft

$dragScript = {
    if ($_.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
        [WinApi]::ReleaseCapture() | Out-Null
        [WinApi]::SendMessage($form.Handle, 0xA1, 2, 0) | Out-Null
    }
}
$dblClickScript = {
    if ($form.WindowState -eq [System.Windows.Forms.FormWindowState]::Normal) {
        $form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized
        $btnMax.Text = [char]0xE923
    } else {
        $form.WindowState = [System.Windows.Forms.FormWindowState]::Normal
        $btnMax.Text = [char]0xE922
    }
}
$lblTitle.Add_MouseDown($dragScript)
$lblTitle.Add_DoubleClick($dblClickScript)
$titleBar.Add_MouseDown($dragScript)

function New-BarBtn {
    param([string]$Glyph, [System.Drawing.Color]$HoverColor, [scriptblock]$OnClick)
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $Glyph
    $b.Dock = [System.Windows.Forms.DockStyle]::Right
    $b.Width = 44
    $b.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $b.FlatAppearance.BorderSize = 0
    $b.FlatAppearance.MouseOverBackColor = $HoverColor
    $b.BackColor = $cBar
    $b.ForeColor = [System.Drawing.Color]::White
    $b.Font = $fontBar
    $b.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $b.TabStop = $false
    $b.Add_Click($OnClick)
    return $b
}

$btnClose = New-BarBtn ([char]0xE8BB) $cCloseRed { $form.Close() }
$btnMax   = $null
$btnMax   = New-BarBtn ([char]0xE922) $cBtnHover {
    if ($form.WindowState -eq [System.Windows.Forms.FormWindowState]::Normal) {
        $form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized
        $btnMax.Text = [char]0xE923
    } else {
        $form.WindowState = [System.Windows.Forms.FormWindowState]::Normal
        $btnMax.Text = [char]0xE922
    }
}
$btnMin   = New-BarBtn ([char]0xE921) $cBtnHover { $form.WindowState = [System.Windows.Forms.FormWindowState]::Minimized }
$btnPin   = $null
$btnPin   = New-BarBtn ([char]0xE840) $cBtnHover {
    $form.TopMost = -not $form.TopMost
    if ($form.TopMost) {
        $btnPin.Text = [char]0xE840
        $btnPin.ForeColor = [System.Drawing.Color]::FromArgb(96, 165, 250)
        $btnPin.BackColor = $cPinActive
    } else {
        $btnPin.Text = [char]0xE718
        $btnPin.ForeColor = $cMuted
        $btnPin.BackColor = $cBar
    }
}
$btnPin.ForeColor = [System.Drawing.Color]::FromArgb(96, 165, 250)
$btnPin.BackColor = $cPinActive

$tt = New-Object System.Windows.Forms.ToolTip
$tt.SetToolTip($btnPin, "Selalu di Atas (Pin / Unpin)")
$tt.SetToolTip($btnMin, "Minimize")
$tt.SetToolTip($btnMax, "Maximize / Restore")
$tt.SetToolTip($btnClose, "Tutup")

$titleBar.Controls.Add($lblTitle)
$titleBar.Controls.Add($btnPin)
$titleBar.Controls.Add($btnMin)
$titleBar.Controls.Add($btnMax)
$titleBar.Controls.Add($btnClose)

# --- HELPERS UI ---
function New-Btn {
    param([string]$Text, [System.Drawing.Color]$BgColor, [scriptblock]$OnClick)
    $btn = New-Object System.Windows.Forms.Button
    $btn.Text = $Text
    $btn.UseMnemonic = $false
    $btn.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btn.FlatAppearance.BorderSize = 0
    $btn.FlatAppearance.MouseOverBackColor = if ($BgColor -eq $cBtn) { $cBtnHover } else { $BgColor }
    $btn.BackColor = $BgColor
    $btn.ForeColor = [System.Drawing.Color]::White
    $btn.Font = $fontBtn
    $btn.Cursor = [System.Windows.Forms.Cursors]::Hand
    $btn.Dock = [System.Windows.Forms.DockStyle]::Fill
    $btn.Margin = New-Object System.Windows.Forms.Padding(3)
    $btn.TabStop = $false
    $btn.Add_Click($OnClick)
    return $btn
}

function New-SectionLabel {
    param([string]$Text)
    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = $Text
    $lbl.UseMnemonic = $false
    $lbl.Font = $fontSec
    $lbl.ForeColor = $cMuted
    $lbl.Dock = [System.Windows.Forms.DockStyle]::Fill
    $lbl.TextAlign = [System.Drawing.ContentAlignment]::BottomLeft
    $lbl.Margin = New-Object System.Windows.Forms.Padding(4, 2, 4, 2)
    return $lbl
}

function New-RowGrid {
    param([array]$Buttons)
    $grid = New-Object System.Windows.Forms.TableLayoutPanel
    $grid.ColumnCount = $Buttons.Count
    $grid.RowCount = 1
    $grid.Dock = [System.Windows.Forms.DockStyle]::Fill
    $grid.Margin = New-Object System.Windows.Forms.Padding(0)
    [void]$grid.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, 100)))
    $pct = 100.0 / $Buttons.Count
    foreach ($b in $Buttons) {
        [void]$grid.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, $pct)))
        $grid.Controls.Add($b)
    }
    return $grid
}

function New-TabGrid {
    param([int]$Rows)
    $t = New-Object System.Windows.Forms.TableLayoutPanel
    $t.Dock = [System.Windows.Forms.DockStyle]::Fill
    $t.ColumnCount = 1
    $t.RowCount = $Rows
    $t.Padding = New-Object System.Windows.Forms.Padding(10, 6, 10, 8)
    [void]$t.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 100)))
    return $t
}

function Add-TabRow {
    param([System.Windows.Forms.TableLayoutPanel]$Grid, [System.Windows.Forms.Control]$Ctrl, [float]$Pct, [int]$AbsPx = 0)
    $Ctrl.Dock = [System.Windows.Forms.DockStyle]::Fill
    if ($AbsPx -gt 0) {
        [void]$Grid.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, $AbsPx)))
    } else {
        [void]$Grid.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, $Pct)))
    }
    $Grid.Controls.Add($Ctrl)
}

# --- HELPER BACKUP MODERN ---
function Start-ModernBackup {
    param([string]$Title, [string]$Target, [string[]]$RemotePaths, [string[]]$LocalPaths)
    $progForm = New-Object System.Windows.Forms.Form
    $progForm.Text = $Title
    $progForm.Size = New-Object System.Drawing.Size(540, 360)
    $progForm.MinimumSize = New-Object System.Drawing.Size(420, 280)
    $progForm.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent
    $progForm.BackColor = $cBg
    $progForm.ForeColor = [System.Drawing.Color]::White
    $progForm.TopMost = $form.TopMost
    $progForm.Padding = New-Object System.Windows.Forms.Padding(12)

    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.Text = "Memindai daftar file di HP..."
    $lblStatus.Dock = [System.Windows.Forms.DockStyle]::Top
    $lblStatus.Height = 26
    $lblStatus.Font = $fontTitle

    $lblDetail = New-Object System.Windows.Forms.Label
    $lblDetail.Text = "Mohon tunggu..."
    $lblDetail.Dock = [System.Windows.Forms.DockStyle]::Top
    $lblDetail.Height = 22
    $lblDetail.Font = New-Object System.Drawing.Font("Segoe UI", 8.5)
    $lblDetail.ForeColor = $cMuted

    $pBar = New-Object System.Windows.Forms.ProgressBar
    $pBar.Dock = [System.Windows.Forms.DockStyle]::Top
    $pBar.Height = 20
    $pBar.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
    $pBar.MarqueeAnimationSpeed = 25

    $txtLog = New-Object System.Windows.Forms.TextBox
    $txtLog.Multiline = $true
    $txtLog.ReadOnly = $true
    $txtLog.ScrollBars = [System.Windows.Forms.ScrollBars]::Vertical
    $txtLog.Dock = [System.Windows.Forms.DockStyle]::Fill
    $txtLog.BackColor = $cBar
    $txtLog.ForeColor = [System.Drawing.Color]::FromArgb(209, 213, 219)
    $txtLog.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $txtLog.Font = New-Object System.Drawing.Font("Consolas", 8.5)

    $spacer = New-Object System.Windows.Forms.Panel
    $spacer.Dock = [System.Windows.Forms.DockStyle]::Top
    $spacer.Height = 8

    $btnPanel = New-Object System.Windows.Forms.Panel
    $btnPanel.Dock = [System.Windows.Forms.DockStyle]::Bottom
    $btnPanel.Height = 40
    $btnPanel.Padding = New-Object System.Windows.Forms.Padding(0, 6, 0, 0)

    $btnCancel = New-Btn "Batal" $cCloseRed {}
    $btnCancel.Dock = [System.Windows.Forms.DockStyle]::Right
    $btnCancel.Width = 110

    $btnOpenDest = New-Btn "Buka Folder" $cAccent {}
    $btnOpenDest.Dock = [System.Windows.Forms.DockStyle]::Left
    $btnOpenDest.Width = 130
    $btnOpenDest.Visible = $false

    $btnPanel.Controls.Add($btnOpenDest)
    $btnPanel.Controls.Add($btnCancel)

    $progForm.Controls.Add($txtLog)
    $progForm.Controls.Add($spacer)
    $progForm.Controls.Add($pBar)
    $progForm.Controls.Add($lblDetail)
    $progForm.Controls.Add($lblStatus)
    $progForm.Controls.Add($btnPanel)

    $script:bkQueue = New-Object System.Collections.Generic.List[object]
    $script:bkIdx = 0
    $script:bkProc = $null
    $script:bkCancelled = $false
    $script:bkStart = Get-Date

    $pollTimer = New-Object System.Windows.Forms.Timer
    $pollTimer.Interval = 60

    $startNextFile = {
        if ($script:bkIdx -ge $script:bkQueue.Count) {
            $pollTimer.Stop()
            $pBar.Style = [System.Windows.Forms.ProgressBarStyle]::Blocks
            $pBar.Value = 100
            $elapsed = [int]((Get-Date) - $script:bkStart).TotalSeconds
            $lblStatus.Text = "Selesai! ($($script:bkQueue.Count) file tersalin)"
            $lblStatus.ForeColor = [System.Drawing.Color]::FromArgb(134, 239, 172)
            $lblDetail.Text = "Total waktu: $elapsed detik"
            $txtLog.AppendText("`r`n=== SELESAI ($($script:bkQueue.Count) file, $elapsed detik) ===`r`n")
            $btnCancel.Text = "Tutup"
            $btnCancel.BackColor = $cGreen
            $btnOpenDest.Visible = $true
            return
        }
        $item = $script:bkQueue[$script:bkIdx]
        $pct = [int](($script:bkIdx * 100) / [Math]::Max(1, $script:bkQueue.Count))
        $pBar.Value = [Math]::Min(100, $pct)
        $lblStatus.Text = "Menyalin $($script:bkIdx + 1) / $($script:bkQueue.Count) file ($pct%)"
        $lblDetail.Text = "File: $($item.Remote)"
        $txtLog.AppendText("[$($script:bkIdx + 1)/$($script:bkQueue.Count)] $($item.Remote)`r`n")

        $parentDir = Split-Path $item.Local -Parent
        if (-not (Test-Path $parentDir)) { New-Item -ItemType Directory -Path $parentDir -Force | Out-Null }

        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $adbPath
        $psi.Arguments = "-s $Target pull `"$($item.Remote)`" `"$($item.Local)`""
        $psi.CreateNoWindow = $true
        $psi.UseShellExecute = $false
        $script:bkProc = [System.Diagnostics.Process]::Start($psi)
    }

    $pollTimer.Add_Tick({
        if ($script:bkCancelled) { $pollTimer.Stop(); return }
        if ($script:bkProc -and $script:bkProc.HasExited) { $script:bkIdx++; & $startNextFile }
    })

    $btnCancel.Add_Click({
        if ($script:bkIdx -lt $script:bkQueue.Count -and -not $script:bkCancelled) {
            $script:bkCancelled = $true
            if ($script:bkProc -and -not $script:bkProc.HasExited) { try { $script:bkProc.Kill() } catch {} }
        }
        $progForm.Close()
    })

    $btnOpenDest.Add_Click({
        $openTarget = if ($LocalPaths.Count -eq 1) { $LocalPaths[0] } else { Split-Path $LocalPaths[0] }
        Start-Process explorer.exe -ArgumentList "`"$openTarget`""
    })

    $progForm.Add_Shown({
        $progForm.Refresh()
        for ($i = 0; $i -lt $RemotePaths.Count; $i++) {
            $rRoot = $RemotePaths[$i].TrimEnd('/')
            $lRoot = $LocalPaths[$i]
            $lblDetail.Text = "Memindai $rRoot ..."
            $progForm.Refresh()
            $found = & $adbPath -s $Target shell "find `"$rRoot`" -type f 2>/dev/null" 2>$null
            foreach ($f in $found) {
                $fTrim = $f.Trim()
                if (-not $fTrim) { continue }
                $rel = $fTrim.Substring($rRoot.Length).TrimStart('/').Replace('/', '\')
                $script:bkQueue.Add([PSCustomObject]@{ Remote = $fTrim; Local = Join-Path $lRoot $rel })
            }
        }
        if ($script:bkQueue.Count -eq 0) {
            $pBar.Style = [System.Windows.Forms.ProgressBarStyle]::Blocks
            $pBar.Value = 100
            $lblStatus.Text = "Tidak ada file ditemukan."
            $lblDetail.Text = "Folder di HP kosong atau tidak ditemukan."
            $btnCancel.Text = "Tutup"
            return
        }
        $pBar.Style = [System.Windows.Forms.ProgressBarStyle]::Blocks
        $pBar.Maximum = 100; $pBar.Value = 0
        $script:bkStart = Get-Date
        & $startNextFile
        $pollTimer.Start()
    })

    $progForm.Add_FormClosed({
        $pollTimer.Stop(); $pollTimer.Dispose()
        if ($script:bkProc -and -not $script:bkProc.HasExited) { try { $script:bkProc.Kill() } catch {} }
    })

    [void]$progForm.ShowDialog($form)
}

# --- HELPER MINI FILE EXPLORER + PREVIEW ---
function Show-PhoneExplorer {
    param([ValidateSet("Pull","Push")][string]$Mode)
    $target = Get-ActiveAdbTarget
    if (-not $target) {
        [System.Windows.Forms.MessageBox]::Show("HP belum terhubung di ADB.", "Info")
        return
    }

    $roots = New-Object System.Collections.Generic.List[object]
    $roots.Add([PSCustomObject]@{ Name = "Penyimpanan Internal (/sdcard)"; Path = "/sdcard" })
    $storages = & $adbPath -s $target shell "ls -1 /storage 2>/dev/null" 2>$null
    foreach ($s in $storages) {
        $sTrim = $s.Trim()
        if ($sTrim -and $sTrim -notin @("emulated", "self", "enc_emulated")) {
            $roots.Add([PSCustomObject]@{ Name = "Kartu SD (/storage/$sTrim)"; Path = "/storage/$sTrim" })
        }
    }

    $pickForm = New-Object System.Windows.Forms.Form
    $pickForm.Text = if ($Mode -eq "Push") { "Pilih Folder Tujuan di HP (Internal & Kartu SD)" } else { "Jelajah File HP (Internal & Kartu SD)" }
    $pickForm.Size = New-Object System.Drawing.Size(840, 540)
    $pickForm.MinimumSize = New-Object System.Drawing.Size(640, 420)
    $pickForm.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent
    $pickForm.BackColor = $cBg
    $pickForm.ForeColor = [System.Drawing.Color]::White
    $pickForm.TopMost = $form.TopMost
    $pickForm.Padding = New-Object System.Windows.Forms.Padding(8)

    $topBar = New-Object System.Windows.Forms.Panel
    $topBar.Dock = [System.Windows.Forms.DockStyle]::Top
    $topBar.Height = 34

    $cmbRoot = New-Object System.Windows.Forms.ComboBox
    $cmbRoot.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
    $cmbRoot.Dock = [System.Windows.Forms.DockStyle]::Left
    $cmbRoot.Width = 240
    $cmbRoot.BackColor = $cBtn
    $cmbRoot.ForeColor = [System.Drawing.Color]::White
    $cmbRoot.Font = New-Object System.Drawing.Font("Segoe UI", 9)
    foreach ($r in $roots) { [void]$cmbRoot.Items.Add($r.Name) }
    $cmbRoot.SelectedIndex = 0

    $btnUp = New-Btn "Naik Folder" $cBtn {}
    $btnUp.Dock = [System.Windows.Forms.DockStyle]::Right
    $btnUp.Width = 95

    $lblPath = New-Object System.Windows.Forms.Label
    $lblPath.Dock = [System.Windows.Forms.DockStyle]::Top
    $lblPath.Height = 24
    $lblPath.ForeColor = $cMuted
    $lblPath.Font = New-Object System.Drawing.Font("Segoe UI", 8.5)
    $lblPath.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft

    $imgList = New-Object System.Windows.Forms.ImageList
    $imgList.ImageSize = New-Object System.Drawing.Size(18, 18)
    $imgList.ColorDepth = [System.Windows.Forms.ColorDepth]::Depth32Bit
    foreach ($pair in @(@("folder", 3), @("file", 0))) {
        $small = New-Object IntPtr[] 1
        [void][WinApi]::ExtractIconEx("$env:SystemRoot\System32\shell32.dll", $pair[1], $null, $small, 1)
        if ($small[0] -ne [IntPtr]::Zero) {
            $ico = [System.Drawing.Icon]::FromHandle($small[0])
            $imgList.Images.Add($pair[0], $ico.ToBitmap())
            [void][WinApi]::DestroyIcon($small[0])
        }
    }

    $lb = New-Object System.Windows.Forms.ListView
    $lb.Dock = [System.Windows.Forms.DockStyle]::Fill
    $lb.View = [System.Windows.Forms.View]::Details
    $lb.HeaderStyle = [System.Windows.Forms.ColumnHeaderStyle]::None
    $lb.FullRowSelect = $true
    $lb.MultiSelect = $true
    $lb.SmallImageList = $imgList
    $lb.BackColor = $cTabBg
    $lb.ForeColor = [System.Drawing.Color]::White
    $lb.Font = New-Object System.Drawing.Font("Segoe UI", 9.5)
    $colName = $lb.Columns.Add("Nama", 480)

    $previewPanel = New-Object System.Windows.Forms.Panel
    $previewPanel.Dock = [System.Windows.Forms.DockStyle]::Right
    $previewPanel.Width = 270
    $previewPanel.Padding = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
    $previewPanel.BackColor = $cBar

    $lblPrevTitle = New-Object System.Windows.Forms.Label
    $lblPrevTitle.Text = "PREVIEW FILE"
    $lblPrevTitle.Dock = [System.Windows.Forms.DockStyle]::Top
    $lblPrevTitle.Height = 24
    $lblPrevTitle.Font = $fontSec
    $lblPrevTitle.ForeColor = $cMuted
    $lblPrevTitle.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter

    $picPreview = New-Object System.Windows.Forms.PictureBox
    $picPreview.Dock = [System.Windows.Forms.DockStyle]::Fill
    $picPreview.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
    $picPreview.BackColor = $cBg

    $lblPrevInfo = New-Object System.Windows.Forms.Label
    $lblPrevInfo.Text = "Klik file gambar/video untuk melihat preview."
    $lblPrevInfo.Dock = [System.Windows.Forms.DockStyle]::Bottom
    $lblPrevInfo.Height = 46
    $lblPrevInfo.Font = New-Object System.Drawing.Font("Segoe UI", 8.5)
    $lblPrevInfo.ForeColor = [System.Drawing.Color]::LightGray
    $lblPrevInfo.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter

    $btnOpenFile = New-Btn "Putar / Buka di Laptop" $cAccent {}
    $btnOpenFile.Dock = [System.Windows.Forms.DockStyle]::Bottom
    $btnOpenFile.Height = 32
    $btnOpenFile.Enabled = $false

    $previewPanel.Controls.Add($picPreview)
    $previewPanel.Controls.Add($lblPrevTitle)
    $previewPanel.Controls.Add($lblPrevInfo)
    $previewPanel.Controls.Add($btnOpenFile)

    $splitBody = New-Object System.Windows.Forms.Panel
    $splitBody.Dock = [System.Windows.Forms.DockStyle]::Fill
    $splitBody.Controls.Add($lb)
    $splitBody.Controls.Add($previewPanel)
    $pickForm.Add_Resize({ $colName.Width = [Math]::Max(180, $lb.ClientSize.Width - 22) })

    $btnAction = New-Btn $(if ($Mode -eq "Push") { "Pilih File & Kirim ke Folder Ini" } else { "Salin Item Terpilih ke Laptop (Folder 'Dari HP')" }) $(if ($Mode -eq "Push") { $cTeal } else { $cGreen }) {}
    $btnAction.Dock = [System.Windows.Forms.DockStyle]::Bottom
    $btnAction.Height = 38

    $script:currentRoot = $roots[0].Path
    $script:currentDir  = $roots[0].Path
    $script:previewCache = Join-Path $env:TEMP "ZyguardFlowLite_Preview"
    New-Item -ItemType Directory -Path $script:previewCache -Force | Out-Null
    $script:lastPreviewLocal = $null

    $loadDir = {
        param([string]$dirPath)
        $script:currentDir = $dirPath
        $lblPath.Text = "Lokasi: $dirPath   (Klik 2x ikon folder untuk membuka)"
        $lb.BeginUpdate(); $lb.Items.Clear()
        $raw = & $adbPath -s $target shell "ls -1p `"$dirPath`" 2>/dev/null" 2>$null
        $dirs = @(); $fls = @()
        foreach ($entry in $raw) {
            $e = $entry.Trim()
            if (-not $e) { continue }
            if ($e.EndsWith("/")) { $dirs += $e.TrimEnd("/") } else { $fls += $e }
        }
        foreach ($d in ($dirs | Sort-Object)) { $lvi = New-Object System.Windows.Forms.ListViewItem($d, "folder"); $lvi.Tag = "dir"; [void]$lb.Items.Add($lvi) }
        foreach ($f in ($fls  | Sort-Object)) { $lvi = New-Object System.Windows.Forms.ListViewItem($f, "file");   $lvi.Tag = "file"; [void]$lb.Items.Add($lvi) }
        $lb.EndUpdate()
    }

    $cmbRoot.Add_SelectedIndexChanged({
        $idx = $cmbRoot.SelectedIndex
        if ($idx -ge 0) { $script:currentRoot = $roots[$idx].Path; & $loadDir $script:currentRoot }
    })
    $btnUp.Add_Click({
        if ($script:currentDir -ne $script:currentRoot) {
            $parent = $script:currentDir -replace '/[^/]+$', ''
            if (-not $parent) { $parent = $script:currentRoot }
            & $loadDir $parent
        }
    })
    $lb.Add_DoubleClick({
        if ($lb.SelectedItems.Count -gt 0 -and $lb.SelectedItems[0].Tag -eq "dir") {
            & $loadDir ($script:currentDir.TrimEnd('/') + "/" + $lb.SelectedItems[0].Text)
        }
    })
    $lb.Add_SelectedIndexChanged({
        if ($lb.SelectedItems.Count -ne 1) { return }
        $sel = $lb.SelectedItems[0]
        if ($sel.Tag -eq "dir") {
            if ($picPreview.Image) { $picPreview.Image.Dispose(); $picPreview.Image = $null }
            $btnOpenFile.Enabled = $false; $lblPrevInfo.Text = "Folder: $($sel.Text)"; return
        }
        $fileName = $sel.Text
        $remote = $script:currentDir.TrimEnd('/') + "/" + $fileName
        $ext = [System.IO.Path]::GetExtension($fileName).ToLower()
        $localTemp = Join-Path $script:previewCache $fileName
        if (@(".jpg", ".jpeg", ".png", ".bmp", ".gif", ".webp") -contains $ext) {
            $lblPrevInfo.Text = "Memuat gambar..."; $pickForm.Refresh()
            if (-not (Test-Path $localTemp)) { Start-Process -FilePath $adbPath -ArgumentList "-s $target pull `"$remote`" `"$localTemp`"" -WindowStyle Hidden -Wait }
            if (Test-Path $localTemp) {
                if ($picPreview.Image) { $picPreview.Image.Dispose(); $picPreview.Image = $null }
                try {
                    $bytes = [System.IO.File]::ReadAllBytes($localTemp)
                    $ms = New-Object System.IO.MemoryStream(,$bytes)
                    $picPreview.Image = [System.Drawing.Image]::FromStream($ms)
                    $lblPrevInfo.Text = "$fileName"
                } catch { $lblPrevInfo.Text = "Preview tidak didukung ($ext)" }
                $script:lastPreviewLocal = $localTemp; $btnOpenFile.Enabled = $true
            }
        } elseif (@(".mp4", ".mkv", ".3gp", ".mov", ".avi", ".webm") -contains $ext) {
            if ($picPreview.Image) { $picPreview.Image.Dispose(); $picPreview.Image = $null }
            $lblPrevInfo.Text = "Video: $fileName`nKlik tombol di bawah untuk memutar."
            $script:lastPreviewLocal = $remote; $btnOpenFile.Enabled = $true
        } else {
            if ($picPreview.Image) { $picPreview.Image.Dispose(); $picPreview.Image = $null }
            $lblPrevInfo.Text = "File: $fileName"; $script:lastPreviewLocal = $remote; $btnOpenFile.Enabled = $true
        }
    })
    $btnOpenFile.Add_Click({
        if (-not $script:lastPreviewLocal) { return }
        $tf = $script:lastPreviewLocal
        if ($tf.StartsWith("/")) {
            $fnm = [System.IO.Path]::GetFileName($tf)
            $lt = Join-Path $script:previewCache $fnm
            $lblPrevInfo.Text = "Mengunduh untuk dibuka..."; $pickForm.Refresh()
            if (-not (Test-Path $lt)) { Start-Process -FilePath $adbPath -ArgumentList "-s $target pull `"$tf`" `"$lt`"" -WindowStyle Hidden -Wait }
            $tf = $lt; $lblPrevInfo.Text = "$fnm"
        }
        if (Test-Path $tf) { Start-Process $tf }
    })
    $btnAction.Add_Click({
        if ($Mode -eq "Push") {
            $dlg = New-Object System.Windows.Forms.OpenFileDialog
            $dlg.Title = "Pilih file untuk dikirim ke $($script:currentDir)"
            $dlg.Multiselect = $true
            if ($dlg.ShowDialog($pickForm) -eq [System.Windows.Forms.DialogResult]::OK) {
                $df = $script:currentDir.TrimEnd('/')
                $tot = $dlg.FileNames.Count; $i = 0
                foreach ($f in $dlg.FileNames) {
                    $i++; $nm = [System.IO.Path]::GetFileName($f)
                    $lblPath.Text = "Mengirim ($i/$tot): $nm -> $df/"; $pickForm.Refresh()
                    Start-Process -FilePath $adbPath -ArgumentList "-s $target push `"$f`" `"$df/$nm`"" -WindowStyle Hidden -Wait
                }
                [System.Windows.Forms.MessageBox]::Show("$tot file berhasil dikirim ke:`n$df/", "Selesai")
                & $loadDir $script:currentDir
            }
        } else {
            if ($lb.SelectedItems.Count -eq 0) { [System.Windows.Forms.MessageBox]::Show("Pilih minimal 1 file atau folder terlebih dahulu.", "Info"); return }
            $destDir = Join-Path $PSScriptRoot "Dari HP"
            New-Item -ItemType Directory -Path $destDir -Force | Out-Null
            $tot = $lb.SelectedItems.Count; $i = 0
            foreach ($sel in $lb.SelectedItems) {
                $i++; $nm = $sel.Text
                $lblPath.Text = "Menyalin ($i/$tot): $nm -> Dari HP"; $pickForm.Refresh()
                Start-Process -FilePath $adbPath -ArgumentList "-s $target pull `"$($script:currentDir.TrimEnd('/') + "/" + $nm)`" `"$destDir`"" -WindowStyle Hidden -Wait
            }
            [System.Windows.Forms.MessageBox]::Show("$tot item selesai disalin ke:`n$destDir", "Selesai")
            Start-Process explorer.exe -ArgumentList "`"$destDir`""
            & $loadDir $script:currentDir
        }
    })

    $topBar.Controls.Add($cmbRoot); $topBar.Controls.Add($btnUp)
    $pickForm.Controls.Add($splitBody); $pickForm.Controls.Add($lblPath); $pickForm.Controls.Add($topBar); $pickForm.Controls.Add($btnAction)
    & $loadDir $script:currentRoot
    [void]$pickForm.ShowDialog($form)
}

# --- BAR TAB NAVIGASI MODERN ---
$tabBar = New-Object System.Windows.Forms.TableLayoutPanel
$tabBar.Dock = [System.Windows.Forms.DockStyle]::Top
$tabBar.Height = 36
$tabBar.ColumnCount = 4
$tabBar.RowCount = 1
$tabBar.BackColor = $cTabBg
$tabBar.Margin = New-Object System.Windows.Forms.Padding(0)
[void]$tabBar.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, 100)))
for ($i = 0; $i -lt 4; $i++) {
    [void]$tabBar.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 25)))
}

$tabContent = New-Object System.Windows.Forms.Panel
$tabContent.Dock = [System.Windows.Forms.DockStyle]::Fill

$pKontrol  = New-TabGrid 8
$pFile     = New-TabGrid 7
$pAlat     = New-TabGrid 5
$pKoneksi  = New-TabGrid 6

$pages = @($pKontrol, $pFile, $pAlat, $pKoneksi)
$tabButtons = @()
$tabIndicators = @()

function Select-Tab {
    param([int]$Index)
    for ($i = 0; $i -lt 4; $i++) {
        $pages[$i].Visible = ($i -eq $Index)
        if ($i -eq $Index) {
            $tabButtons[$i].ForeColor = [System.Drawing.Color]::White
            $tabButtons[$i].BackColor = $cBg
            $tabIndicators[$i].BackColor = $cAccent
        } else {
            $tabButtons[$i].ForeColor = $cMuted
            $tabButtons[$i].BackColor = $cTabBg
            $tabIndicators[$i].BackColor = $cTabBg
        }
    }
}

$tabNames = @("Kontrol", "File & Backup", "Alat & Info", "Koneksi")
for ($i = 0; $i -lt 4; $i++) {
    $idxCopy = $i
    $wrap = New-Object System.Windows.Forms.Panel
    $wrap.Dock = [System.Windows.Forms.DockStyle]::Fill
    $wrap.Margin = New-Object System.Windows.Forms.Padding(0)

    $tb = New-Object System.Windows.Forms.Button
    $tb.Text = $tabNames[$i]
    $tb.UseMnemonic = $false
    $tb.Dock = [System.Windows.Forms.DockStyle]::Fill
    $tb.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $tb.FlatAppearance.BorderSize = 0
    $tb.Font = $fontTab
    $tb.Cursor = [System.Windows.Forms.Cursors]::Hand
    $tb.TabStop = $false
    $tb.Add_Click({ Select-Tab $idxCopy }.GetNewClosure())

    $ind = New-Object System.Windows.Forms.Panel
    $ind.Dock = [System.Windows.Forms.DockStyle]::Bottom
    $ind.Height = 3

    $wrap.Controls.Add($tb)
    $wrap.Controls.Add($ind)
    $tabBar.Controls.Add($wrap)
    $tabButtons += $tb
    $tabIndicators += $ind
    $tabContent.Controls.Add($pages[$i])
}

# =========================================================
# TAB 1: KONTROL (NAVIGASI + LAYAR SCRCPY)
# =========================================================
$script:floatNavForm = $null
$btnFloatNav = $null
$toggleFloatNav = {
    if ($script:floatNavForm -and -not $script:floatNavForm.IsDisposed) {
        $script:floatNavForm.Close(); $script:floatNavForm = $null
        $btnFloatNav.Text = "Melayang: OFF"; $btnFloatNav.BackColor = $cBtn; return
    }
    $fn = New-Object System.Windows.Forms.Form
    $fn.Text = "Navigasi Android"; $fn.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
    $fn.Size = New-Object System.Drawing.Size(268, 42); $fn.TopMost = $true; $fn.ShowInTaskbar = $false
    $fn.BackColor = $cBar; $fn.Padding = New-Object System.Windows.Forms.Padding(4)

    $scHwnd = Get-ScrcpyHwnd
    if ($scHwnd -ne [IntPtr]::Zero) {
        $r = New-Object RECT
        if ([WinApi]::GetWindowRect($scHwnd, [ref]$r)) {
            $fn.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
            $xPos = $r.Left + [int]((($r.Right - $r.Left) - $fn.Width) / 2)
            $fn.Location = New-Object System.Drawing.Point([Math]::Max(0, $xPos), [Math]::Max(0, $r.Bottom + 4))
        }
    } else { $fn.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen }

    $grid = New-Object System.Windows.Forms.TableLayoutPanel
    $grid.Dock = [System.Windows.Forms.DockStyle]::Fill; $grid.ColumnCount = 5; $grid.RowCount = 1
    [void]$grid.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, 100)))
    [void]$grid.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute, 26)))
    [void]$grid.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 33.3)))
    [void]$grid.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 33.4)))
    [void]$grid.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 33.3)))
    [void]$grid.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute, 28)))

    $dragGrip = New-Object System.Windows.Forms.Label
    $dragGrip.Text = "::"; $dragGrip.Dock = [System.Windows.Forms.DockStyle]::Fill
    $dragGrip.ForeColor = $cMuted; $dragGrip.Font = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
    $dragGrip.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter; $dragGrip.Cursor = [System.Windows.Forms.Cursors]::SizeAll
    $script:fnDragging = $false
    $dragGrip.Add_MouseDown({
        if ($_.Button -eq [System.Windows.Forms.MouseButtons]::Left -and $script:floatNavForm) {
            $script:fnDragging = $true; $script:fnStartCursor = [System.Windows.Forms.Cursor]::Position; $script:fnStartForm = $script:floatNavForm.Location
        }
    })
    $dragGrip.Add_MouseMove({
        if ($script:fnDragging -and $script:floatNavForm) {
            $cur = [System.Windows.Forms.Cursor]::Position
            $script:floatNavForm.Location = New-Object System.Drawing.Point(($script:fnStartForm.X + ($cur.X - $script:fnStartCursor.X)), ($script:fnStartForm.Y + ($cur.Y - $script:fnStartCursor.Y)))
        }
    })
    $dragGrip.Add_MouseUp({ $script:fnDragging = $false })

    $fontNavIcon = New-Object System.Drawing.Font("Segoe MDL2 Assets", 12)
    $bBack   = New-Btn ([char]0xE72B) $cBtn { Invoke-Adb "shell input keyevent 4" }; $bBack.Font = $fontNavIcon
    $bHome   = New-Btn ([char]0xE80F) $cAccent { Invoke-Adb "shell input keyevent 3" }; $bHome.Font = $fontNavIcon
    $bRecent = New-Btn ([char]0xE739) $cBtn { Invoke-Adb "shell input keyevent 187" }; $bRecent.Font = $fontNavIcon
    $bHide   = New-Btn ([char]0xE8BB) $cCloseRed { if ($script:floatNavForm -and -not $script:floatNavForm.IsDisposed) { $script:floatNavForm.Close() } }
    $bHide.Font = New-Object System.Drawing.Font("Segoe MDL2 Assets", 8.5)
    $tt.SetToolTip($bBack, "Back")
    $tt.SetToolTip($bHome, "Home")
    $tt.SetToolTip($bRecent, "Recent Apps")
    $grid.Controls.Add($dragGrip)
    $grid.Controls.Add($bRecent)
    $grid.Controls.Add($bHome)
    $grid.Controls.Add($bBack)
    $grid.Controls.Add($bHide)
    $fn.Controls.Add($grid)
    $fn.Add_FormClosed({
        $script:floatNavForm = $null
        if ($btnFloatNav -and -not $btnFloatNav.IsDisposed) { $btnFloatNav.Text = "Melayang: OFF"; $btnFloatNav.BackColor = $cBtn }
    })
    $script:floatNavForm = $fn; $btnFloatNav.Text = "Melayang: ON"; $btnFloatNav.BackColor = $cTeal; $fn.Show()
}

$fontNavMain = New-Object System.Drawing.Font("Segoe MDL2 Assets", 13)
$btnMainBack   = New-Btn ([char]0xE72B) $cBtn { Invoke-Adb "shell input keyevent 4" }; $btnMainBack.Font = $fontNavMain
$btnMainHome   = New-Btn ([char]0xE80F) $cAccent { Invoke-Adb "shell input keyevent 3" }; $btnMainHome.Font = $fontNavMain
$btnMainRecent = New-Btn ([char]0xE739) $cBtn { Invoke-Adb "shell input keyevent 187" }; $btnMainRecent.Font = $fontNavMain
$tt.SetToolTip($btnMainBack, "Back")
$tt.SetToolTip($btnMainHome, "Home")
$tt.SetToolTip($btnMainRecent, "Recent Apps")

$btnFloatNav = New-Btn "Melayang: OFF" $cBtn $toggleFloatNav
Add-TabRow $pKontrol (New-SectionLabel "NAVIGASI & TOMBOL HP") 0 22
Add-TabRow $pKontrol (New-RowGrid @($btnMainRecent, $btnMainHome, $btnMainBack)) 18
Add-TabRow $pKontrol (New-RowGrid @((New-Btn "Buka Notifikasi" $cBtn { Invoke-Adb "shell cmd statusbar expand-notifications" }), $btnFloatNav)) 16
$btnPowerMenu = New-Btn "Menu Power" $cAmber { Invoke-Adb "shell input keyevent --longpress 26" }
$tt.SetToolTip($btnPowerMenu, "Tahan tombol Power (munculkan menu Matikan / Restart / Darurat)")
Add-TabRow $pKontrol (New-RowGrid @((New-Btn "Vol -" $cBtn { Invoke-Adb "shell input keyevent 25" }), $btnPowerMenu, (New-Btn "Vol +" $cBtn { Invoke-Adb "shell input keyevent 24" }))) 14
Add-TabRow $pKontrol (New-RowGrid @((New-Btn "Kamera" $cBtn { Invoke-Adb "shell am start -a android.media.action.STILL_IMAGE_CAMERA" }), (New-Btn "Kunci Layar" $cBtn { Invoke-Adb "shell input keyevent 223" }))) 14

Add-TabRow $pKontrol (New-SectionLabel "KONTROL LAYAR (SCRCPY)") 0 24
$btnScreenOff = $null; $btnScreenOn = $null; $btnPinScrcpy = $null; $btnFull = $null; $script:isFullscreen = $false
$btnScreenOff = New-Btn "Layar HP Off" $cBtn { if (Send-ScrcpyKey "%o") { $btnScreenOff.BackColor = $cGreen; $btnScreenOff.Text = "Layar Off (ON)"; $btnScreenOn.BackColor = $cBtn; $btnScreenOn.Text = "Layar HP On" } }
$btnScreenOn  = New-Btn "Layar HP On"  $cBtn { if (Send-ScrcpyKey "%+o") { $btnScreenOn.BackColor = $cAmber; $btnScreenOn.Text = "Layar On (ON)"; $btnScreenOff.BackColor = $cBtn; $btnScreenOff.Text = "Layar HP Off" } }
$btnPinScrcpy = New-Btn "Pin Layar: OFF" $cBtn {
    $hwnd = Get-ScrcpyHwnd
    if ($hwnd -eq [IntPtr]::Zero) { [System.Windows.Forms.MessageBox]::Show("Jendela layar mirroring (scrcpy) belum terbuka.", "Info"); return }
    $isTop = ([WinApi]::GetWindowLong($hwnd, -20) -band 0x0008) -ne 0
    $newTop = -not $isTop
    [WinApi]::SetWindowPos($hwnd, $(if ($newTop) { [IntPtr](-1) } else { [IntPtr](-2) }), 0, 0, 0, 0, 0x0003) | Out-Null
    $btnPinScrcpy.Text = if ($newTop) { "Pin Layar: ON" } else { "Pin Layar: OFF" }
    $btnPinScrcpy.BackColor = if ($newTop) { $cAccent } else { $cBtn }
}
$initHwnd = Get-ScrcpyHwnd
if ($initHwnd -ne [IntPtr]::Zero -and ([WinApi]::GetWindowLong($initHwnd, -20) -band 0x0008) -ne 0) { $btnPinScrcpy.Text = "Pin Layar: ON"; $btnPinScrcpy.BackColor = $cAccent }

$btnFull = New-Btn "Fullscreen: OFF" $cBtn {
    if (Send-ScrcpyKey "%f") {
        $script:isFullscreen = -not $script:isFullscreen
        $btnFull.Text = if ($script:isFullscreen) { "Fullscreen: ON" } else { "Fullscreen: OFF" }
        $btnFull.BackColor = if ($script:isFullscreen) { $cTeal } else { $cBtn }
    }
}
Add-TabRow $pKontrol (New-RowGrid @($btnScreenOff, $btnScreenOn, $btnPinScrcpy)) 16
Add-TabRow $pKontrol (New-RowGrid @($btnFull, (New-Btn "Putar" $cBtn { [void](Send-ScrcpyKey "%r") }), (New-Btn "Pas-kan" $cBtn { [void](Send-ScrcpyKey "%w") }))) 16

# =========================================================
# TAB 2: FILE & BACKUP
# =========================================================
Add-TabRow $pFile (New-SectionLabel "TRANSFER FILE & MEDIA") 0 22
Add-TabRow $pFile (New-RowGrid @((New-Btn "Kirim ke HP" $cTeal { Show-PhoneExplorer -Mode "Push" }), (New-Btn "Ambil dari HP" $cTeal { Show-PhoneExplorer -Mode "Pull" }))) 17
Add-TabRow $pFile (New-RowGrid @(
    (New-Btn "Screenshot HP" $cBtn {
        $target = Get-ActiveAdbTarget; if (-not $target) { [System.Windows.Forms.MessageBox]::Show("HP belum terhubung di ADB.", "Info"); return }
        New-Item -ItemType Directory -Path $ssRoot -Force | Out-Null
        $file = Join-Path $ssRoot ("Screenshot_" + (Get-Date -Format "yyyyMMdd_HHmmss") + ".png")
        cmd.exe /c "`"$adbPath`" -s $target exec-out screencap -p > `"$file`""
        if (Test-Path $file) { Start-Process explorer.exe -ArgumentList "/select,`"$file`"" }
    }),
    (New-Btn "Rekam Layar (MP4)" $cBtn {
        $target = Get-ActiveAdbTarget; if (-not $target) { [System.Windows.Forms.MessageBox]::Show("HP belum terhubung di ADB.", "Info"); return }
        New-Item -ItemType Directory -Path $recRoot -Force | Out-Null
        $recFile = Join-Path $recRoot ("Rekam_" + (Get-Date -Format "yyyyMMdd_HHmmss") + ".mp4")
        $devName = Get-DeviceLabel $target
        Start-Process -FilePath $scrcpyPath -ArgumentList "-s `"$target`" --no-audio --record=`"$recFile`" --window-title `"Rekam Layar $devName (Tutup untuk Simpan)`"" -WorkingDirectory (Split-Path $scrcpyPath)
    })
)) 16

Add-TabRow $pFile (New-SectionLabel "BACKUP DATA KE LAPTOP") 0 24
Add-TabRow $pFile (New-RowGrid @(
    (New-Btn "Backup Foto & Video (DCIM)" $cAccent {
        $target = Get-ActiveAdbTarget; if (-not $target) { [System.Windows.Forms.MessageBox]::Show("HP belum terhubung di ADB.", "Info"); return }
        $dest = Join-Path $backupRoot "DCIM"
        if ([System.Windows.Forms.MessageBox]::Show("Salin seluruh folder Foto & Video (/sdcard/DCIM) dari HP ke:`n$dest`n`nLanjutkan proses backup?", "Konfirmasi Backup DCIM", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question) -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        Start-ModernBackup -Title "Backup Foto & Video (DCIM)" -Target $target -RemotePaths @("/sdcard/DCIM") -LocalPaths @($dest)
    }),
    (New-Btn "Backup Download & Dokumen" $cAccent {
        $target = Get-ActiveAdbTarget; if (-not $target) { [System.Windows.Forms.MessageBox]::Show("HP belum terhubung di ADB.", "Info"); return }
        if ([System.Windows.Forms.MessageBox]::Show("Salin seluruh folder Download & Documents dari HP ke:`n$backupRoot`n`nLanjutkan proses backup?", "Konfirmasi Backup Download & Dokumen", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question) -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        Start-ModernBackup -Title "Backup Download & Dokumen" -Target $target -RemotePaths @("/sdcard/Download", "/sdcard/Documents") -LocalPaths @((Join-Path $backupRoot "Download"), (Join-Path $backupRoot "Documents"))
    })
)) 17

Add-TabRow $pFile (New-Btn "Backup FULL (Internal & SD Card)" $cAmber {
    $target = Get-ActiveAdbTarget; if (-not $target) { [System.Windows.Forms.MessageBox]::Show("HP belum terhubung di ADB.", "Info"); return }
    $fullRoot = Join-Path $PSScriptRoot ("Backup_FULL_" + (Get-Date -Format "yyyyMMdd_HHmm"))
    $remotes = @("/sdcard"); $locals = @(Join-Path $fullRoot "Internal"); $sdNames = @()
    foreach ($s in (& $adbPath -s $target shell "ls -1 /storage 2>/dev/null" 2>$null)) {
        $sTrim = $s.Trim()
        if ($sTrim -and $sTrim -notin @("emulated", "self", "enc_emulated")) { $remotes += "/storage/$sTrim"; $locals += Join-Path $fullRoot ("SDCard_" + $sTrim); $sdNames += $sTrim }
    }
    $sdInfo = if ($sdNames.Count -gt 0) { " + Kartu SD (" + ($sdNames -join ", ") + ")" } else { "" }
    if ([System.Windows.Forms.MessageBox]::Show("Backup PENUH semua data di Penyimpanan Internal$sdInfo ke:`n$fullRoot`n`nLanjutkan Backup FULL?", "Konfirmasi Backup FULL", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning) -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $devName = Get-DeviceLabel $target
    Start-ModernBackup -Title "Backup FULL ($devName)" -Target $target -RemotePaths $remotes -LocalPaths $locals
}) 16

Add-TabRow $pFile (New-Btn "Buka Folder Penyimpanan" $cBtn { Start-Process explorer.exe -ArgumentList "`"$PSScriptRoot`"" }) 14

# =========================================================
# TAB 3: ALAT & INFO
# =========================================================
Add-TabRow $pAlat (New-SectionLabel "TEKS, LINK & APLIKASI") 0 22
Add-TabRow $pAlat (New-RowGrid @(
    (New-Btn "Ketik Teks ke HP" $cBtn {
        $target = Get-ActiveAdbTarget; if (-not $target) { [System.Windows.Forms.MessageBox]::Show("HP belum terhubung di ADB.", "Info"); return }
        $inForm = New-Object System.Windows.Forms.Form; $inForm.Text = "Ketik / Tempel Teks ke HP"; $inForm.Size = New-Object System.Drawing.Size(400, 150)
        $inForm.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog; $inForm.MaximizeBox = $false; $inForm.MinimizeBox = $false
        $inForm.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent; $inForm.BackColor = $cBg; $inForm.ForeColor = [System.Drawing.Color]::White
        $inForm.TopMost = $form.TopMost; $inForm.Padding = New-Object System.Windows.Forms.Padding(10)
        $txtIn = New-Object System.Windows.Forms.TextBox; $txtIn.Dock = [System.Windows.Forms.DockStyle]::Top; $txtIn.BackColor = $cBtn; $txtIn.ForeColor = [System.Drawing.Color]::White; $txtIn.Font = New-Object System.Drawing.Font("Segoe UI", 10)
        $btnSendTxt = New-Btn "Kirim ke Kolom Ketik HP" $cGreen {
            $raw = $txtIn.Text; if (-not $raw) { return }
            $escaped = ($raw -replace '([\\"&|<>^;()`$ ])', '\$1') -replace '\\ ', '%s'
            Start-Process -FilePath $adbPath -ArgumentList "-s $target shell input text `"$escaped`"" -WindowStyle Hidden
            $inForm.Close()
        }
        $btnSendTxt.Dock = [System.Windows.Forms.DockStyle]::Bottom; $btnSendTxt.Height = 36
        $inForm.Controls.Add($txtIn); $inForm.Controls.Add($btnSendTxt); [void]$inForm.ShowDialog($form)
    }),
    (New-Btn "Buka Link Clipboard" $cBtn {
        $target = Get-ActiveAdbTarget; if (-not $target) { [System.Windows.Forms.MessageBox]::Show("HP belum terhubung di ADB.", "Info"); return }
        $clip = [System.Windows.Forms.Clipboard]::GetText().Trim()
        if (-not $clip) { [System.Windows.Forms.MessageBox]::Show("Clipboard laptop masih kosong. Copy link dulu (Ctrl+C).", "Info"); return }
        if ($clip -notmatch '^https?://') {
            if ($clip -match '^[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}') { $clip = "https://$clip" }
            else { [System.Windows.Forms.MessageBox]::Show("Teks di clipboard bukan link URL yang valid:`n$clip", "Info"); return }
        }
        Start-Process -FilePath $adbPath -ArgumentList "-s $target shell am start -a android.intent.action.VIEW -d `"$clip`"" -WindowStyle Hidden
    })
)) 22

Add-TabRow $pAlat (New-RowGrid @(
    (New-Btn "Aplikasi HP (APK)" $cBtn {
        $target = Get-ActiveAdbTarget; if (-not $target) { [System.Windows.Forms.MessageBox]::Show("HP belum terhubung di ADB.", "Info"); return }
        $pkgs = @(& $adbPath -s $target shell "pm list packages -3 2>/dev/null" 2>$null | ForEach-Object { ($_ -replace '^package:', '').Trim() } | Where-Object { $_ } | Sort-Object)
        if ($pkgs.Count -eq 0) { [System.Windows.Forms.MessageBox]::Show("Tidak ada aplikasi pengguna ditemukan.", "Info"); return }
        $appForm = New-Object System.Windows.Forms.Form; $appForm.Text = "Manajer Aplikasi HP ($($pkgs.Count) aplikasi)"; $appForm.Size = New-Object System.Drawing.Size(440, 480)
        $appForm.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent; $appForm.BackColor = $cBg; $appForm.ForeColor = [System.Drawing.Color]::White
        $appForm.TopMost = $form.TopMost; $appForm.Padding = New-Object System.Windows.Forms.Padding(8)
        $txtSearch = New-Object System.Windows.Forms.TextBox; $txtSearch.Dock = [System.Windows.Forms.DockStyle]::Top; $txtSearch.BackColor = $cBtn; $txtSearch.ForeColor = [System.Drawing.Color]::White; $txtSearch.Font = New-Object System.Drawing.Font("Segoe UI", 9.5)
        $lblHint = New-Object System.Windows.Forms.Label; $lblHint.Text = "Cari nama paket aplikasi (mis. whatsapp, dana, drive):"; $lblHint.Dock = [System.Windows.Forms.DockStyle]::Top; $lblHint.Height = 20; $lblHint.ForeColor = $cMuted; $lblHint.Font = New-Object System.Drawing.Font("Segoe UI", 8)
        $lbApp = New-Object System.Windows.Forms.ListBox; $lbApp.Dock = [System.Windows.Forms.DockStyle]::Fill; $lbApp.BackColor = $cTabBg; $lbApp.ForeColor = [System.Drawing.Color]::White; $lbApp.Font = New-Object System.Drawing.Font("Segoe UI", 9.5)
        foreach ($p in $pkgs) { [void]$lbApp.Items.Add($p) }
        $txtSearch.Add_TextChanged({ $q = $txtSearch.Text.Trim().ToLower(); $lbApp.BeginUpdate(); $lbApp.Items.Clear(); foreach ($p in $pkgs) { if (-not $q -or $p.ToLower().Contains($q)) { [void]$lbApp.Items.Add($p) } }; $lbApp.EndUpdate() })
        $botApp = New-Object System.Windows.Forms.TableLayoutPanel; $botApp.Dock = [System.Windows.Forms.DockStyle]::Bottom; $botApp.Height = 38; $botApp.ColumnCount = 2
        [void]$botApp.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 50)))
        [void]$botApp.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 50)))
        $botApp.Controls.Add((New-Btn "Buka Aplikasi di HP" $cGreen { if ($lbApp.SelectedItem) { Start-Process -FilePath $adbPath -ArgumentList "-s $target shell monkey -p $($lbApp.SelectedItem.ToString()) -c android.intent.category.LAUNCHER 1" -WindowStyle Hidden } }))
        $botApp.Controls.Add((New-Btn "Backup APK ke Laptop" $cAccent {
            if (-not $lbApp.SelectedItem) { return }
            $pkg = $lbApp.SelectedItem.ToString()
            $apkRemote = ((& $adbPath -s $target shell "pm path $pkg 2>/dev/null" 2>$null | Select-Object -First 1) -replace '^package:', '').Trim()
            if (-not $apkRemote) { [System.Windows.Forms.MessageBox]::Show("Path APK tidak ditemukan.", "Error"); return }
            $apkDir = Join-Path $PSScriptRoot "Backup_APK"; New-Item -ItemType Directory -Path $apkDir -Force | Out-Null
            $apkLocal = Join-Path $apkDir "$pkg.apk"
            Start-Process -FilePath $adbPath -ArgumentList "-s $target pull `"$apkRemote`" `"$apkLocal`"" -WindowStyle Hidden -Wait
            if (Test-Path $apkLocal) { Start-Process explorer.exe -ArgumentList "/select,`"$apkLocal`"" }
        }))
        $appForm.Controls.Add($lbApp); $appForm.Controls.Add($txtSearch); $appForm.Controls.Add($lblHint); $appForm.Controls.Add($botApp); [void]$appForm.ShowDialog($form)
    }),
    (New-Btn "Instal APK ke HP" $cBtn {
        $target = Get-ActiveAdbTarget; if (-not $target) { [System.Windows.Forms.MessageBox]::Show("HP belum terhubung di ADB.", "Info"); return }
        $dlg = New-Object System.Windows.Forms.OpenFileDialog; $dlg.Title = "Pilih file .apk untuk diinstal ke HP"; $dlg.Filter = "Android Package (*.apk)|*.apk"
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            Start-Process powershell.exe -ArgumentList "-NoExit -Command `"Write-Host 'Menginstal APK...' -ForegroundColor Cyan; & '$adbPath' -s $target install -r '$($dlg.FileName)'; Write-Host 'Selesai!' -ForegroundColor Green`""
        }
    })
)) 22

Add-TabRow $pAlat (New-SectionLabel "PERANGKAT & SISTEM") 0 24
Add-TabRow $pAlat (New-RowGrid @(
    (New-Btn "Info HP & Storage" $cAccent {
        $target = Get-ActiveAdbTarget; if (-not $target) { [System.Windows.Forms.MessageBox]::Show("HP belum terhubung di ADB.", "Info"); return }
        $model = (& $adbPath -s $target shell getprop ro.product.model 2>$null | Out-String).Trim()
        $android = (& $adbPath -s $target shell getprop ro.build.version.release 2>$null | Out-String).Trim()
        $dfInt = (& $adbPath -s $target shell "df -h /sdcard 2>/dev/null | tail -n 1" 2>$null | Out-String).Trim()
        $wifiIp = if (((& $adbPath -s $target shell "ip -f inet addr show wlan0 2>/dev/null" 2>$null) -join "`n") -match 'inet\s+(\d+\.\d+\.\d+\.\d+)/') { $matches[1] } else { "Tidak terhubung" }
        $tsFound = Get-DeviceTailscaleIp $target
        $tsIp = if ($tsFound) { $tsFound } else { "Tidak aktif" }
        $sdLines = @()
        foreach ($s in (& $adbPath -s $target shell "ls -1 /storage 2>/dev/null" 2>$null)) {
            $sTrim = $s.Trim()
            if ($sTrim -and $sTrim -notin @("emulated", "self", "enc_emulated")) { $sdLines += "Kartu SD ($sTrim):`n  " + ((& $adbPath -s $target shell "df -h /storage/$sTrim 2>/dev/null | tail -n 1" 2>$null | Out-String).Trim()) }
        }
        $sdText = if ($sdLines.Count -gt 0) { "`n`n" + ($sdLines -join "`n") } else { "`n`nKartu SD: Tidak terpasang" }
        [System.Windows.Forms.MessageBox]::Show("Perangkat: $model (Android $android)`nIP Wi-Fi: $wifiIp`nIP Tailscale: $tsIp`n`nPenyimpanan Internal (/sdcard):`n  $dfInt$sdText", "Info Perangkat & Penyimpanan")
    }),
    (New-Btn "Restart HP" $cDanger {
        $target = Get-ActiveAdbTarget; if (-not $target) { [System.Windows.Forms.MessageBox]::Show("HP belum terhubung di ADB.", "Info"); return }
        $devName = Get-DeviceLabel $target
        if ([System.Windows.Forms.MessageBox]::Show("Yakin ingin me-restart $devName sekarang?`n`nCatatan: Setelah HP restart, koneksi Wi-Fi/Tailscale (port 5555) akan nonaktif sampai diaktifkan lagi 1x lewat USB.", "Konfirmasi Restart HP", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning) -eq [System.Windows.Forms.DialogResult]::Yes) {
            Start-Process -FilePath $adbPath -ArgumentList "-s $target reboot" -WindowStyle Hidden
        }
    })
)) 22

# TAB 4: KONEKSI (SEMUA HP ANDROID)
# =========================================================
Add-TabRow $pKoneksi (New-SectionLabel "PILIH MODE TAMPILAN LAYAR HP (UMUM)") 0 22
Add-TabRow $pKoneksi (New-Btn "1. Normal (USB - Layar HP Tetap Nyala)" $cBtn {
    Start-Process -FilePath (Join-Path $PSScriptRoot "Buka Layar Android.bat") -WorkingDirectory $PSScriptRoot -WindowStyle Minimized
}) 20
Add-TabRow $pKoneksi (New-Btn "2. Layar HP Mati (USB - Paling Responsif)" $cGreen {
    Start-Process -FilePath (Join-Path $PSScriptRoot "Buka Layar Android (Layar HP Mati).bat") -WorkingDirectory $PSScriptRoot -WindowStyle Minimized
}) 20
Add-TabRow $pKoneksi (New-Btn "4. WiFi + USB (Bebas Kabel 1 Jaringan)" $cAccent {
    Start-Process -FilePath (Join-Path $PSScriptRoot "Buka Layar Android (WiFi + USB).bat") -WorkingDirectory $PSScriptRoot -WindowStyle Minimized
}) 20
Add-TabRow $pKoneksi (New-Btn "5. Tailscale (Jarak Jauh Beda Jaringan)" $cBtn {
    Start-Process -FilePath (Join-Path $PSScriptRoot "Buka Layar Android (Tailscale).bat") -WorkingDirectory $PSScriptRoot -WindowStyle Minimized
}) 20

# --- BAR STATUS BATERAI & SUHU PERSISTEN ---
$lblBattery = New-Object System.Windows.Forms.Label
$lblBattery.Text = "Baterai: memeriksa koneksi..."
$lblBattery.UseMnemonic = $false
$lblBattery.Dock = [System.Windows.Forms.DockStyle]::Bottom
$lblBattery.Height = 28
$lblBattery.Font = New-Object System.Drawing.Font("Segoe UI", 8.5, [System.Drawing.FontStyle]::Bold)
$lblBattery.ForeColor = [System.Drawing.Color]::FromArgb(134, 239, 172)
$lblBattery.BackColor = $cBar
$lblBattery.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter

$updateBattery = {
    $target = Get-ActiveAdbTarget
    if (-not $target) {
        $lblBattery.Text = "HP belum terhubung di ADB"
        $lblBattery.ForeColor = [System.Drawing.Color]::FromArgb(252, 165, 165)
        return
    }
    $batOut = (& $adbPath -s $target shell dumpsys battery 2>$null) -join "`n"
    if ($batOut -match 'level:\s*(\d+)') {
        $lvl = $matches[1]
        $tempStr = if ($batOut -match 'temperature:\s*(\d+)') { " | Suhu: $([math]::Round([int]$matches[1] / 10.0, 1))C" } else { "" }
        $chg = ""
        if ($batOut -match 'USB powered:\s*true') { $chg = " (Cas USB)" }
        elseif ($batOut -match 'AC powered:\s*true') { $chg = " (Cas AC)" }
        elseif ($batOut -match 'Wireless powered:\s*true') { $chg = " (Wireless)" }
        $lblBattery.Text = "Baterai: $lvl%$chg$tempStr"
        $lblBattery.ForeColor = if ([int]$lvl -le 20) { [System.Drawing.Color]::FromArgb(252, 165, 165) } else { [System.Drawing.Color]::FromArgb(134, 239, 172) }
    }
}

$batTimer = New-Object System.Windows.Forms.Timer
$batTimer.Interval = 15000
$batTimer.Add_Tick($updateBattery)

# Susun dock berurutan (Fill dulu, lalu Bottom, lalu Top dari bawah ke atas)
$form.Controls.Add($tabContent)
$form.Controls.Add($lblBattery)
$form.Controls.Add($tabBar)
$form.Controls.Add($titleBar)

Select-Tab 0

$form.Add_Shown({ & $updateBattery; $batTimer.Start() })
$form.Add_FormClosed({
    $batTimer.Stop(); $batTimer.Dispose()
    if ($script:floatNavForm -and -not $script:floatNavForm.IsDisposed) { $script:floatNavForm.Close() }
})

[void]$form.ShowDialog()
