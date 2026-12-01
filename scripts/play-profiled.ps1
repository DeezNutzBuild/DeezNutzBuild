# Plays the diagnostics build with the stack profiler on, for a per-function picture of what a stretch of play
# costs (fast driving, say): samples every 10 ms from -From to -To seconds after the start, written to
# %LOCALAPPDATA%\victory\logs\profile-play.txt every 30 s and at -To (a game closed earlier keeps what was
# sampled up to the last write), with the build's exe and PDB copied beside it.
#
# With it, the timeline (VICTORY_TIMELINE): -TimelineFrames frames recorded at each of -TimelineAt (seconds after
# the start), every thread's work and the chain each present came out of, as timeline-play.<s>.json (a Chrome
# trace) and timeline-play.<s>.txt beside the profile. -TimelineFrames 0 leaves it out.
#
#   .\scripts\play-profiled.ps1 -Exe 'D:\MyDump\game_scarlett_master.exe'
#
# Build the diagnostics build first: cargo build --locked --profile diag -p victory --features diagnostics
param(
    [Parameter(Mandatory)][string]$Exe,
    [int]$From = 120,
    [int]$To = 420,
    [string]$TimelineAt = '150+210+270',
    [int]$TimelineFrames = 12
)
$repo = Split-Path $PSScriptRoot -Parent
$logs = Join-Path $env:LOCALAPPDATA 'victory\logs'
$out = Join-Path $logs 'profile-play.txt'
Remove-Item $out -ErrorAction SilentlyContinue
Remove-Item (Join-Path $logs 'timeline-play.*') -ErrorAction SilentlyContinue
$more = @{ VICTORY_PROFILE = "$From,$To,10,$out" }
if ($TimelineFrames -gt 0) {
    $more.VICTORY_TIMELINE = "$TimelineAt,$TimelineFrames," + (Join-Path $logs 'timeline-play.json')
}
& (Join-Path $PSScriptRoot 'play-foxhound.ps1') -Exe $Exe -Build diag -More $more
foreach ($ext in 'exe', 'pdb') {
    Copy-Item (Join-Path $repo "target\diag\victory.$ext") (Join-Path $logs "profile-play.$ext") -ErrorAction SilentlyContinue
}
