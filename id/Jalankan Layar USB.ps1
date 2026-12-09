param(
    [switch]$TurnScreenOff
)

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

$adb = Resolve-ToolPath "adb.exe"
$scrcpy = Resolve-ToolPath "scrcpy.exe"

$modeText = if ($TurnScreenOff) { "Layar HP Mati (USB)" } else { "Normal (USB)" }
$Host.UI.RawUI.WindowTitle = "Auto-Connect Android - $modeText"

Add-Type @"
using System;
using System.Runtime.InteropServices;
public class WinConsole {
    [DllImport("kernel32.dll")]
    public static extern IntPtr GetConsoleWindow();
    [DllImport("user32.dll")]
    public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
}
"@

$consoleHwnd = [WinConsole]::GetConsoleWindow()
& $adb start-server | Out-Null

while ($true) {
    $lines = & $adb devices 2>$null
    $usbSerial = $null
    foreach ($line in $lines) {
        if ($line -match '^([A-Za-z0-9_-]+)\s+device$') {
            $usbSerial = $matches[1]
            break
        }
    }

    if ($usbSerial) {
        $mfg = (& $adb -s $usbSerial shell getprop ro.product.manufacturer 2>$null | Out-String).Trim()
        $mod = (& $adb -s $usbSerial shell getprop ro.product.model 2>$null | Out-String).Trim()
        $label = if ($mfg -and $mod) { if ($mod.ToLower().StartsWith($mfg.ToLower())) { $mod } else { "$mfg $mod" } } elseif ($mod) { $mod } else { "Android ($usbSerial)" }

        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Terhubung ke $label ($usbSerial)! Membuka layar..."
        $scrcpyArgs = if ($TurnScreenOff) {
            "-s `"$usbSerial`" --turn-screen-off --stay-awake --window-title `"$label`""
        } else {
            "-s `"$usbSerial`" --stay-awake --window-title `"$label`""
        }
        $proc = Start-Process -FilePath $scrcpy -ArgumentList $scrcpyArgs -WorkingDirectory (Split-Path $scrcpy) -WindowStyle Hidden -PassThru

        $hidden = $false
        for ($s = 5; $s -ge 1; $s--) {
            Write-Host "`rJendela ini akan bersembunyi dalam $s detik... " -NoNewline
            Start-Sleep -Seconds 1
            if ($proc.HasExited) { break }
        }
        Write-Host ""
        if (-not $proc.HasExited) {
            [WinConsole]::ShowWindow($consoleHwnd, 0) | Out-Null
            $hidden = $true
        }

        $proc.WaitForExit()
        if ($proc.ExitCode -eq 0) { break }

        if ($hidden) { [WinConsole]::ShowWindow($consoleHwnd, 9) | Out-Null }
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Koneksi USB terputus. Mencoba lagi dalam 3 detik..."
        Start-Sleep -Seconds 3
    } else {
        [WinConsole]::ShowWindow($consoleHwnd, 9) | Out-Null
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Menunggu HP Android tersambung via USB (Debugging USB authorized)..."
        Start-Sleep -Seconds 3
    }
}
