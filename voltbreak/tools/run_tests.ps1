param([string]$Mode = "test")
# Usage: tools\run_tests.ps1            -> headless test suite
#        tools\run_tests.ps1 -Mode run  -> launch the game
#        tools\run_tests.ps1 -Mode import -> (re)import project
$proj = Join-Path $PSScriptRoot ".."
$godot = Get-ChildItem (Join-Path $proj "..\.toolchain\godot") -Recurse -Filter "*console.exe" | Select-Object -First 1
if (-not $godot) { $godot = Get-ChildItem (Join-Path $proj "..\.toolchain\godot") -Recurse -Filter "*.exe" | Select-Object -First 1 }
switch ($Mode) {
  "import" { & $godot.FullName --headless --path $proj --import }
  "run"    { & $godot.FullName --path $proj }
  default  { & $godot.FullName --headless --path $proj --import | Out-Null
             & $godot.FullName --headless --path $proj --script res://tests/run_tests.gd; exit $LASTEXITCODE }
}
