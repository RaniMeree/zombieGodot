# Runs the Godot console build with a time limit, so a script error that
# leaves Godot waiting cannot hang the run. Prints Godot's output.
# Usage: tools\run.ps1 -Seconds 120 -User "--bench","--views" <godot arguments>
# (-User = the game's own arguments, passed after Godot's "--")
param([int]$Seconds = 120, [string[]]$User = @(), [Parameter(ValueFromRemainingArguments = $true)] $GodotArgs)
if ($null -eq $GodotArgs) { $GodotArgs = @() }
if ($User.Count -gt 0) { $GodotArgs = @($GodotArgs) + @("--") + $User }
$root = Split-Path $PSScriptRoot -Parent
$exe = Join-Path $root "engine\Godot_v4.7.1-stable_win64_console.exe"
$out = Join-Path $env:TEMP "deadcity_godot_out.txt"
$err = Join-Path $env:TEMP "deadcity_godot_err.txt"
$p = Start-Process -FilePath $exe -ArgumentList (@("--path", "`"$root`"") + $GodotArgs) -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
if (-not $p.WaitForExit($Seconds * 1000)) {
    Stop-Process -Id $p.Id -Force
    Write-Output "TIMED OUT after $Seconds s (stopped)"
}
Get-Content $out, $err

