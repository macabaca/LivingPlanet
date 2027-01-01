[CmdletBinding()]
param(
    [ValidateRange(1,300)][int]$Seconds = 20,
    [ValidateRange(32000,64000)][int]$Population = 32000,
    [switch]$City,
    [switch]$MakeFixture,
    [ValidateSet("1","1.5","2","3","4")][string]$Ratio
)
# Use the Windows release template and a test-only entry point. The shipping
# executable and the user's manual save slot are never opened for writing.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$godot = Join-Path $root 'engine/Godot_v4.8-stable_win64_console.exe'
$source = Join-Path $root 'game'
$qa = Join-Path $root 'qa'
$work = Join-Path $qa 'v3/speed-trial'
$project = Join-Path $work 'game'
$log = Join-Path $work "results-$Population.log"
$null = New-Item -ItemType Directory -Path $project -Force
function Invoke-PlanetEngine([string[]]$Options, [string]$Name) {
    $output = & $godot @Options 2>&1
    $output | Set-Content -LiteralPath (Join-Path $work "$Name.log") -Encoding utf8
    if ($LASTEXITCODE -or ($output -match 'ERROR:|^FAIL ')) {
        $output | Select-Object -Last 20 | Out-Host
        throw "$Name failed"
    }
}
if ($MakeFixture -or !(Test-Path -LiteralPath (Join-Path $qa 'fast32.sav'))) {
    Write-Host 'Growing a population of 32,000 from free settlers'
    Invoke-PlanetEngine @('--headless','--path',$source,'--import') 'source-import'
    Invoke-PlanetEngine @('--headless','--path',$source,'--script','../qa/fast_forward.gd','--','make') 'fixture'
}
Get-ChildItem -LiteralPath $source | Where-Object Name -ne '.godot' |
    Copy-Item -Destination $project -Recurse -Force
Copy-Item -LiteralPath (Join-Path $qa 'speed_trial.gd') -Destination $project -Force
function Set-PlanetTemplate($From,$To,$Before,$After) {
    $contents = Get-Content -LiteralPath (Join-Path $source $From) -Raw
    if (!$contents.Contains($Before)) { throw "Missing $Before in $From" }
    Set-Content -LiteralPath (Join-Path $project $To) -Value ($contents.Replace($Before,$After)) -Encoding utf8NoBOM
}
Set-PlanetTemplate 'main.tscn' 'trial.tscn' 'res://main.gd' 'res://speed_trial.gd'
Set-PlanetTemplate 'project.godot' 'project.godot' 'res://main.tscn' 'res://trial.tscn'
Set-PlanetTemplate 'export_presets.cfg' 'export_presets.cfg' '../engine/templates' '../../../../engine/templates'
Invoke-PlanetEngine @('--headless','--path',$project,'--import') 'import'
Invoke-PlanetEngine @('--headless','--path',$project,'--export-release','Windows Desktop','../MeasuredPlanet.exe') 'export'
$argumentList = "--audio-driver Dummy --resolution 1280x800 --disable-vsync --log-file ""$log"" -- $Seconds $Population"
if ($City) { $argumentList += ' city' }
if ($Ratio) { $argumentList += " ratio=$Ratio" }
$process = Start-Process -FilePath (Join-Path $work 'MeasuredPlanet.exe') -ArgumentList $argumentList -WindowStyle Hidden -PassThru
# Windows retains the high-water mark while the process is alive. Include
# archive loading in both peak working set and process CPU time.
$peak = 0L
$cpu = 0.0
while (!$process.WaitForExit(500)) {
    $process.Refresh()
    if ($process.HasExited) { break }
    $peak = [Math]::Max($peak, $process.PeakWorkingSet64)
    $cpu = $process.TotalProcessorTime.TotalSeconds
}
Get-Content -LiteralPath $log
'Peak working set {0:N1} MiB, process CPU time {1:N2} s (sampled every 500 ms)' -f ($peak / 1MB),$cpu
if ($process.ExitCode -or (Select-String -Path $log -Pattern 'ERROR:|^FAIL ' -Quiet) -or
    !(Select-String -Path $log -Pattern '^ground people=' -Quiet) -or
    ($City -and !(Select-String -Path $log -Pattern '^city people=' -Quiet))) {
    throw "Benchmark failed, see $log"
}
