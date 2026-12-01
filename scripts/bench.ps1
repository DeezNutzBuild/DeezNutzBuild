# One measured run with nobody at the keys, for A/B tests of switches.
#
#   .\scripts\bench.ps1 -Name base
#   .\scripts\bench.ps1 -Name rebar -Set @{VICTORY_WC_BAR='1'}
#
# Starts the title through Play-VIctory.cmd (its switches, Series S) with the log at
# %LOCALAPPDATA%\victory\logs\bench-<Name>.log, presses Enter every few seconds through the
# intro and menus (VICTORY_KEYS_FILE) until the frame-rate line shows the world drawn
# (-WorldDraws), then stands still for -Seconds and closes the title. Compare runs with
# scripts\bench-compare.ps1. Use a save that loads somewhere quiet: the run stands where it loads.
param(
    [Parameter(Mandatory)][string]$Name,
    [hashtable]$Set = @{},
    [int]$Seconds = 120,
    [int]$WorldDraws = 1000,
    # Give up if the world is not reached by then.
    [int]$MaxWait = 420,
    [string]$GameDir = '',
    # nvidia: scripts\play-nvidia.ps1 with victory-settings.txt (how the game is played day to day);
    # pareto: Play-VIctory.cmd.
    [ValidateSet('nvidia', 'pareto')][string]$Launcher = 'nvidia',
    # diag: the diagnostics build (target\diag), for VICTORY_GPU_TIMING and the like.
    [ValidateSet('release', 'diag')][string]$Build = 'release',
    # More options for play-nvidia.ps1 as written there, e.g. '-SeriesS -Dlss performance'.
    [string]$LaunchArgs = ''
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$logs = Join-Path $env:LOCALAPPDATA 'victory\logs'
New-Item -ItemType Directory -Force $logs | Out-Null
$log = Join-Path $logs "bench-$Name.log"
$keys = Join-Path $logs "bench-$Name.keys"
$memLog = Join-Path $logs "bench-$Name.mem"
Remove-Item $log, $keys, $memLog -ErrorAction SilentlyContinue
Set-Content -Path $keys -Value '' -Encoding ascii
# (A title closed by the run before may take some seconds to go.)
for ($i = 0; $i -lt 15 -and (Get-Process victory -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Seconds 2 }
if (Get-Process victory -ErrorAction SilentlyContinue) { throw 'victory.exe is already running; close it first.' }
# Every run starts from the same save: %LOCALAPPDATA%\victory\bench-save, if there, is put back
# over the title's saves first (an autosave in one run would move the next one's start).
$saves = Join-Path $env:LOCALAPPDATA 'victory\data\7952987A\saves'
$snapshot = Join-Path $env:LOCALAPPDATA 'victory\bench-save'
$yours = Join-Path $env:LOCALAPPDATA 'victory\saves-before-bench'
if (Test-Path $snapshot) {
    # The player's own saves are kept aside and put back when the run ends.
    Remove-Item $yours -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path $saves) { Copy-Item $saves $yours -Recurse }
    Remove-Item $saves -Recurse -Force -ErrorAction SilentlyContinue
    Copy-Item $snapshot $saves -Recurse
}

if (-not $GameDir) { $GameDir = Join-Path (Split-Path $repo -Parent) 'GTA6.Xbox.v1.0.2.1' }
$all = @{ VICTORY_LOG = 'info'; VICTORY_LOG_FILE = $log; VICTORY_KEYS_FILE = $keys }
foreach ($k in $Set.Keys) { $all[$k] = $Set[$k] }

$started = Get-Date
# This run's title: the victory.exe that starts after this point (cleanup closes it and no other).
$mine = $null
function Get-Mine {
    if (-not $script:mine) {
        $script:mine = Get-Process victory -ErrorAction SilentlyContinue | Where-Object { $_.StartTime -ge $started.AddSeconds(-2) } | Select-Object -First 1
    }
    if ($script:mine -and -not $script:mine.HasExited) { $script:mine } else { $null }
}
if ($Launcher -eq 'pareto') {
    $env:VICTORY_GAME_DIR = $GameDir
    foreach ($k in $all.Keys) { Set-Item "env:$k" $all[$k] }
    $cmd = Start-Process cmd.exe -ArgumentList '/c', "`"$repo\Play-VIctory.cmd`"" -WorkingDirectory $repo -PassThru -WindowStyle Minimized
} else {
    # play-nvidia.ps1 clears VICTORY_* from the window, so everything goes in through -More.
    $more = ($all.GetEnumerator() | ForEach-Object { "$($_.Key)='$($_.Value -replace "'", "''")'" }) -join '; '
    $exe = (Join-Path $GameDir 'game_scarlett_master.exe') -replace "'", "''"
    $command = "& '$repo\scripts\play-nvidia.ps1' -Exe '$exe' -Build $Build $LaunchArgs -More @{ $more }"
    $cmd = Start-Process powershell.exe -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', $command -WorkingDirectory $repo -PassThru -WindowStyle Minimized
}
$esc = [char]27
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class GameWindow {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hwnd, out RECT rect);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hwnd, IntPtr hdc, uint flags);
}
'@
# The game's window into a PNG at `$path`, by the window's own picture (PrintWindow, client area,
# full content: DirectX windows included), whatever lies over it on the screen. False if there is
# no window of this run's or Windows gives no picture of it: then nothing is taken.
function Save-GameWindow([string]$path) {
    $window = Get-Process victory -ErrorAction SilentlyContinue |
        Where-Object { $_.StartTime -ge $started.AddSeconds(-2) -and $_.MainWindowHandle -ne [IntPtr]::Zero } |
        Select-Object -First 1
    if (-not $window) { return $false }
    $hwnd = $window.MainWindowHandle
    $rect = New-Object GameWindow+RECT
    if (-not [GameWindow]::GetClientRect($hwnd, [ref]$rect)) { return $false }
    $w = $rect.Right - $rect.Left; $h = $rect.Bottom - $rect.Top
    if ($w -le 0 -or $h -le 0) { return $false }
    $bmp = [System.Drawing.Bitmap]::new($w, $h)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $hdc = $g.GetHdc()
    # PW_CLIENTONLY (1) | PW_RENDERFULLCONTENT (2)
    $ok = [GameWindow]::PrintWindow($hwnd, $hdc, 3)
    $g.ReleaseHdc($hdc)
    if ($ok) { $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png) }
    $g.Dispose(); $bmp.Dispose()
    return $ok
}
$shots = @{}
$inWorld = $null
$lastEnter = Get-Date '2000-01-01'
# The world counts as reached after this many frame-rate lines in a row (five seconds each) at
# -WorldDraws or more: one busy line can be the intro.
$needLines = 6
$busyLines = 0
$lastLine = ''
try {
    while ($true) {
        Start-Sleep -Seconds 2
        $elapsed = ((Get-Date) - $started).TotalSeconds
        $title = Get-Mine
        if (-not $title -and $elapsed -gt 30) { throw "victory.exe exited after $([int]$elapsed) s (see $log)" }
        $draws = -1
        if (Test-Path $log) {
            $line = Get-Content $log -Tail 400 | Where-Object { $_ -match ' fps, [\d\.]+ ms/frame' } | Select-Object -Last 1
            # A new frame-rate line only: each counts once.
            if ($line -and $line -ne $lastLine -and (($line -replace "$esc\[[0-9;]*m", '') -match ', (\d+) draws/frame')) {
                $draws = [int]$matches[1]
                $lastLine = $line
            }
        }
        if (-not $inWorld) {
            if ($draws -ge 0) { $busyLines = if ($draws -ge $WorldDraws) { $busyLines + 1 } else { 0 } }
            if ($busyLines -ge $needLines) {
                $inWorld = Get-Date
                Write-Host ("[{0,4}s] world reached ({1} draws/frame for {2} lines); measuring {3} s" -f [int]$elapsed, $draws, $busyLines, $Seconds)
            } elseif ($elapsed -gt 20 -and ((Get-Date) - $lastEnter).TotalSeconds -ge 6) {
                # A (the stand-in pad's Enter) held 4 s, then 2 s let go: the title's "hold to skip" ring
                # takes longer than 1.5 s (a shorter hold stopped just before it filled, again and again).
                # (The title reads the file every 50 ms: a write that meets its read is tried again.)
                for ($try = 0; $try -lt 10; $try++) {
                    try { [System.IO.File]::AppendAllText($keys, "Enter 4`r`n"); break } catch { Start-Sleep -Milliseconds 30 }
                }
                $lastEnter = Get-Date
            }
            if ($elapsed -gt $MaxWait) { throw "world not reached in $MaxWait s (last $draws draws/frame)" }
        } elseif (((Get-Date) - $inWorld).TotalSeconds -ge $Seconds) {
            break
        } elseif ($title) {
            # The picture: the screen at 30 s and 90 s of measuring, to compare runs by eye.
            $into = ((Get-Date) - $inWorld).TotalSeconds
            foreach ($at in 30, 90) {
                if ($into -ge $at -and -not $shots[$at]) {
                    $shots[$at] = $true
                    # The game's window alone, as the window has it (not the screen: what is in
                    # front of it, other programs, is never taken). None if Windows cannot give it.
                    if (-not (Save-GameWindow (Join-Path $logs "bench-$Name-$at.png"))) {
                        Write-Host "[$([int]$elapsed)s] no picture of the game's window at $at s (left out)"
                    }
                }
            }
            # The PC's memory while measuring: a run that pages to disk measures the disk, not the change.
            $os = Get-CimInstance Win32_OperatingSystem
            # (`victory run` starts the title in a process of its own: the biggest is the title's.)
            $big = Get-Process victory -ErrorAction SilentlyContinue | Where-Object { $_.StartTime -ge $started.AddSeconds(-2) } | Sort-Object PrivateMemorySize64 -Descending | Select-Object -First 1
            $faults = (Get-Counter '\Memory\Pages Input/sec' -ErrorAction SilentlyContinue).CounterSamples[0].CookedValue
            Add-Content -Path $memLog -Encoding ascii -Value ('{0} free_mb={1} private_mb={2} pages_in_per_s={3:N0}' -f `
                [int]((Get-Date) - $started).TotalSeconds, [int]($os.FreePhysicalMemory / 1KB), [int]($big.PrivateMemorySize64 / 1MB), $faults)
        }
    }
} finally {
    # Ask this run's window to close, then end it if it is still there.
    $title = Get-Mine
    if ($title) {
        [void]$title.CloseMainWindow()
        if (-not $title.WaitForExit(8000)) { Stop-Process -Id $title.Id -Force -ErrorAction SilentlyContinue }
    }
    if (-not $cmd.HasExited) { Stop-Process -Id $cmd.Id -Force -ErrorAction SilentlyContinue }
    if (Test-Path $yours) {
        Remove-Item $saves -Recurse -Force -ErrorAction SilentlyContinue
        Copy-Item $yours $saves -Recurse
        Remove-Item $yours -Recurse -Force -ErrorAction SilentlyContinue
    }
    foreach ($k in @($all.Keys) + 'VICTORY_GAME_DIR') { Remove-Item "env:$k" -ErrorAction SilentlyContinue }
}
Write-Host "log: $log"
