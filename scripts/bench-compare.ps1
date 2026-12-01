# Compares runs of scripts\bench.ps1 (or any logs with the frame-rate lines):
#   .\scripts\bench-compare.ps1 base rebar
# Per run: medians of the five-second frame-rate lines once the world is drawn (the first
# -Skip of them left out, as streaming settles), and of the submitting thread's one-second lines
# over the same time.
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory, ValueFromRemainingArguments)][string[]]$Names,
    [int]$WorldDraws = 1000,
    [int]$Skip = 3
)
$esc = [char]27
$logs = Join-Path $env:LOCALAPPDATA 'victory\logs'
function Med($xs) {
    $s = @($xs | Sort-Object)
    if ($s.Count -eq 0) { return [double]::NaN }
    $m = [int][math]::Floor($s.Count / 2)
    if ($s.Count % 2) { $s[$m] } else { ($s[$m - 1] + $s[$m]) / 2 }
}
$rows = foreach ($n in $Names) {
    $path = if (Test-Path $n) { $n } else { Join-Path $logs "bench-$n.log" }
    $fps = [System.Collections.Generic.List[object]]::new()
    $sub = [System.Collections.Generic.List[object]]::new()
    $busy = [System.Collections.Generic.List[double]]::new()
    $world = $false
    # (Shared: the log of a run still going can be read.)
    $stream = [System.IO.FileStream]::new($path, 'Open', 'Read', 'ReadWrite')
    $reader = [System.IO.StreamReader]::new($stream)
    $lines = while ($null -ne ($l = $reader.ReadLine())) { $l }
    $reader.Dispose()
    foreach ($raw in $lines) {
        if ($raw.IndexOf('fps, ') -lt 0 -and $raw.IndexOf('preparing per frame, the submitting') -lt 0 -and $raw.IndexOf("the card's clock per frame") -lt 0) { continue }
        $x = $raw -replace "$esc\[[0-9;]*m", ''
        if ($world -and $x -match "the card's clock per frame: .*?about (\d+)% busy") { $busy.Add([double]$matches[1]); continue }
        if ($x -match ' ([\d\.]+) fps, ([\d\.]+) ms/frame \(([\d\.]+) preparing.*?\), (\d+) draws/frame') {
            $d = [int]$matches[4]
            if ($d -ge $WorldDraws) { $world = $true }
            if ($world) { $fps.Add([pscustomobject]@{ fps = [double]$matches[1]; ms = [double]$matches[2]; prep = [double]$matches[3]; draws = $d }) }
        } elseif ($world -and $x -match 'submitting thread: ([\d\.]+) ms in its submissions: ([\d\.]+) asking.*?, ([\d\.]+) in the lists'' steps \(refreshes ([\d\.]+) .*?, ([\d\.]+) snapshots, ([\d\.]+) for copies') {
            $sub.Add([pscustomobject]@{ all = [double]$matches[1]; steps = [double]$matches[3]; refresh = [double]$matches[4]; snap = [double]$matches[5]; copies = [double]$matches[6] })
        }
    }
    # The PC's memory while measuring (bench.ps1 writes bench-<name>.mem).
    $memPath = [IO.Path]::ChangeExtension($path, '.mem')
    $mem = if (Test-Path $memPath) { @(Get-Content $memPath | ForEach-Object { if ($_ -match 'free_mb=(\d+) private_mb=(\d+) pages_in_per_s=([\d,]+)') { [pscustomobject]@{ free = [int]$matches[1]; priv = [int]$matches[2]; pin = [double]($matches[3] -replace ',', '') } } }) } else { @() }
    $f = @($fps | Select-Object -Skip $Skip)
    $s = @($sub | Select-Object -Skip ($Skip * 5))
    [pscustomobject]@{
        Run          = $n
        Windows      = $f.Count
        Fps          = '{0:N1}' -f (Med $f.fps)
        'ms/frame'   = '{0:N1}' -f (Med $f.ms)
        Preparing    = '{0:N1}' -f (Med $f.prep)
        Draws        = Med $f.draws
        'Submit ms'  = '{0:N1}' -f (Med $s.all)
        Refreshes    = '{0:N1}' -f (Med $s.refresh)
        Snapshots    = '{0:N1}' -f (Med $s.snap)
        Copies       = '{0:N1}' -f (Med $s.copies)
        'Card busy %' = Med @($busy | Select-Object -Skip ($Skip * 5))
        'Free RAM MB' = if ($mem) { ($mem.free | Measure-Object -Minimum).Minimum } else { '' }
        'Game GB'     = if ($mem) { '{0:N1}' -f ((Med $mem.priv) / 1024) } else { '' }
        # Pages read back from disk a second: above a few hundred the run is paging (not valid).
        'Paging/s'    = if ($mem) { '{0:N0}' -f (Med $mem.pin) } else { '' }
    }
}
$rows | Format-Table -Property * -AutoSize | Out-String -Width 400
