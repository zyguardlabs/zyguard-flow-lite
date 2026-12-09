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
$tsFile = Join-Path $PSScriptRoot "last_tailscale_ip.txt"

$Host.UI.RawUI.WindowTitle = "Auto-Connect Android (Remote Tailscale)"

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

# Auto-detect phone Tailscale IP (100.64.0.0/10) when USB cable is connected
$tailscaleIp = $null
$lines = & $adb devices 2>$null
foreach ($line in $lines) {
    if ($line -match '^([A-Za-z0-9_-]+)\s+device$') {
        $usbSerial = $matches[1]
        & $adb -s $usbSerial tcpip 5555 2>$null | Out-Null
        $ipDump = (& $adb -s $usbSerial shell "ip -f inet addr show 2>/dev/null" 2>$null) -join "`n"
        if ($ipDump -match 'inet\s+(100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.\d+\.\d+)/') {
            $tailscaleIp = $matches[1]
            $tailscaleIp | Set-Content -Path $tsFile -Encoding ASCII
            break
        }
    }
}

if (-not $tailscaleIp -and (Test-Path $tsFile)) {
    $tailscaleIp = (Get-Content $tsFile -Raw).Trim()
}

if (-not $tailscaleIp) {
    $manual = Read-Host "Enter your Android phone's Tailscale IP (100.x.y.z)"
    if ($manual) {
        $tailscaleIp = $manual.Trim()
        $tailscaleIp | Set-Content -Path $tsFile -Encoding ASCII
    }
}

if (-not $tailscaleIp) {
    Write-Host "Tailscale IP is empty. Cancelled."
    exit 1
}

$targetSerial = "${tailscaleIp}:5555"

while ($true) {
    Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Connecting via Tailscale ($targetSerial)..."
    $null = & $adb connect $targetSerial 2>$null
    $devLines = & $adb devices 2>$null
    $isReady = $false
    foreach ($line in $devLines) {
        if ($line -match "^$([regex]::Escape($targetSerial))\s+device$") {
            $isReady = $true
            break
        }
    }

    if ($isReady) {
        $mfg = (& $adb -s $targetSerial shell getprop ro.product.manufacturer 2>$null | Out-String).Trim()
        $mod = (& $adb -s $targetSerial shell getprop ro.product.model 2>$null | Out-String).Trim()
        $label = if ($mfg -and $mod) { if ($mod.ToLower().StartsWith($mfg.ToLower())) { $mod } else { "$mfg $mod" } } elseif ($mod) { $mod } else { "Android (Tailscale)" }

        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Connected via Tailscale to $label! Opening screen..."
        $proc = Start-Process -FilePath $scrcpy -ArgumentList "-s `"$targetSerial`" -m 1024 -b 3M --turn-screen-off --stay-awake --window-title `"$label`"" -WorkingDirectory (Split-Path $scrcpy) -WindowStyle Hidden -PassThru

        $hidden = $false
        for ($s = 5; $s -ge 1; $s--) {
            Write-Host "`rThis window will hide in $s second(s)... " -NoNewline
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
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Connection lost. Retrying in 3 seconds..."
        Start-Sleep -Seconds 3
    } else {
        [WinConsole]::ShowWindow($consoleHwnd, 9) | Out-Null
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Not connected yet (ensure Tailscale is active on phone & PC, and adb tcpip 5555 is enabled)."
        Start-Sleep -Seconds 4
    }
}
