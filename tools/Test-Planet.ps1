[CmdletBinding()]
param(
    [string]$Godot = (Join-Path $PSScriptRoot '../engine/Godot_v4.8-stable_win64_console.exe'),
    [switch]$Extended,
    [switch]$Desktop
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) {
    $Godot = (Get-Command -Name $Godot -CommandType Application -ErrorAction Stop).Source
}
$Godot = (Resolve-Path -LiteralPath $Godot).Path
function Invoke-PlanetTest {
    param([string]$TestName, [switch]$WithDisplay)
    $options = @('--path', (Join-Path $root 'game'), '--audio-driver', 'Dummy')
    if (-not $WithDisplay) { $options += '--headless' }
    if ($TestName -eq 'import') {
        $options += '--import'
    } else {
        $options += @('--script', "../qa/$TestName.gd")
    }
    Write-Host "Running $TestName"
    $result = & $Godot @options 2>&1
    $exit = $LASTEXITCODE
    $result | Set-Content -Encoding utf8 -LiteralPath (Join-Path $root "qa/check_$TestName.log")
    if ($exit -ne 0 -or ($result -match 'SCRIPT ERROR:|ERROR:|^FAIL(ED)? (?!0$)|^errors [1-9]')) {
        $result | Select-Object -Last 20 | Out-Host
        throw "$TestName failed (exit $exit)"
    }
}
Invoke-PlanetTest 'import'
foreach ($name in @('settlement_rules','city_growth','city_layout','organic_towns','demography_limits','demography_islands','overload_limits','frontier','sea_lanes','governance_tests','demography_growth','scale_v3_save','atlas_runs','archive_layers','parallel_sim_contract','parallel_routes','economy_contract')) {
    Invoke-PlanetTest $name
}
if ($Extended) {
    foreach ($name in @('parallel_geo_reference','parallel_geo_cancel','parallel_geo_reroute','parallel_sim','parallel_sim_cities','empire_world','politics_test','voyages','scale_v3_world')) {
        Invoke-PlanetTest $name
    }
}
if ($Desktop) {
    foreach ($name in @('streaming_controls','clock_controls','render_borders','peaks_check','earth_check','atlas_ui_verify','fleet_ui_verify','empire_ui_view','globe_empire')) {
        Invoke-PlanetTest $name -WithDisplay
    }
}
Write-Host 'All selected checks passed.'
