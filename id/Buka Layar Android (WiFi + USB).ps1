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
$ipFile = Join-Path $PSScriptRoot "last_ip.txt"

$Host.UI.RawUI.WindowTitle = "Auto-Connect Android (WiFi + USB)"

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
    $wifiTarget = $null

    foreach ($line in $lines) {
        if ($line -match '^(\d+\.\d+\.\d+\.\d+:\d+)\s+device$') {
            $wifiTarget = $matches[1]
        } elseif ($line -match '^([A-Za-z0-9_-]+)\s+device$') {
            $usbSerial = $matches[1]
        }
    }

    if ($usbSerial -and -not $wifiTarget) {
        & $adb -s $usbSerial tcpip 5555 2>$null | Out-Null
        Start-Sleep -Seconds 1
        $ipOut = (& $adb -s $usbSerial shell "ip -f inet addr show wlan0" 2>$null) -join "`n"
        if ($ipOut -match 'inet\s+(\d+\.\d+\.\d+\.\d+)/') {
            $ip = $matches[1]
            $ip | Set-Content -Path $ipFile -Encoding ASCII
            $conn = & $adb connect "${ip}:5555" 2>$null
            if ($conn -match 'connected to|already connected') {
                $wifiTarget = "${ip}:5555"
            }
        }
    }

    if (-not $wifiTarget -and (Test-Path $ipFile)) {
        $savedIp = (Get-Content $ipFile -Raw).Trim()
        if ($savedIp) {
            $conn = & $adb connect "${savedIp}:5555" 2>$null
            if ($conn -match 'connected to|already connected') {
                $wifiTarget = "${savedIp}:5555"
            }
        }
    }

    $targetSerial = if ($wifiTarget) { $wifiTarget } elseif ($usbSerial) { $usbSerial } else { $null }

    if ($targetSerial) {
        $mfg = (& $adb -s $targetSerial shell getprop ro.product.manufacturer 2>$null | Out-String).Trim()
        $mod = (& $adb -s $targetSerial shell getprop ro.product.model 2>$null | Out-String).Trim()
        $label = if ($mfg -and $mod) { if ($mod.ToLower().StartsWith($mfg.ToLower())) { $mod } else { "$mfg $mod" } } elseif ($mod) { $mod } else { "Android ($targetSerial)" }

        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Terhubung ke $label ($targetSerial)! Membuka layar..."
        $extraArgs = if ($targetSerial -match '^\d+\.\d+\.\d+\.\d+:') { "-m 1024 -b 4M" } else { "" }
        $proc = Start-Process -FilePath $scrcpy -ArgumentList "-s `"$targetSerial`" $extraArgs --turn-screen-off --stay-awake --window-title `"$label`"" -WorkingDirectory (Split-Path $scrcpy) -WindowStyle Hidden -PassThru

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
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Koneksi gagal atau terputus. Mencoba lagi dalam 3 detik..."
        Start-Sleep -Seconds 3
    } else {
        [WinConsole]::ShowWindow($consoleHwnd, 9) | Out-Null
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Menunggu HP Android (USB authorized / Wi-Fi)..."
        Start-Sleep -Seconds 3
    }
}
