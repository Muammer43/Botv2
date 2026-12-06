# Windows: imports the project and runs the headless test suite.
# Usage:  .\scripts\run_tests.ps1 [-Godot "C:\Tools\Godot_v4.3-stable_win64_console.exe"] [-Filter test_player]
param([string]$Godot = $env:GODOT, [string]$Filter = "")
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
if (-not $Godot) { $cmd = Get-Command godot -ErrorAction SilentlyContinue; if ($cmd) { $Godot = $cmd.Source } }
if (-not $Godot) { Write-Error "Godot 4.3 not found. Set `$env:GODOT or pass -Godot (use the *_console.exe build)."; exit 2 }
Set-Location $root
& $Godot --headless --path . --import | Out-Null
$args2 = @("--headless", "--path", ".", "res://tests/test_runner.tscn")
if ($Filter) { $args2 += @("--", "--filter=$Filter") }
$noise = 'ALSA|mesh_get_surface_count|Parameter "m" is null|audio_driver|ERR_CANT_OPEN'
$out = & $Godot @args2 2>&1 | Where-Object { $_ -notmatch $noise }
$out | ForEach-Object { Write-Host $_ }
if ($out -match "^=== \d+ passed, 0 failed") { exit 0 } else { exit 1 }
