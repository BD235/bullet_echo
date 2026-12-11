$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$Godot = Join-Path $Root ".toolchain\godot\Godot_v4.7.2-stable_win64_console.exe"
$NativeTests = Join-Path $Root "build\native_tests.exe"

if (-not (Test-Path $Godot)) {
    throw "Godot 4.7.2 not found. Run tools\setup_toolchain.ps1 first."
}

Push-Location $Root
try {
    if (Test-Path $NativeTests) {
        Write-Host "=== 1. Running C++ Native Tests ==="
        & $NativeTests
        if ($LASTEXITCODE -ne 0) { throw "Native tests failed" }
    }

    Write-Host "=== 2. Running GDScript Unit & Integration Tests ==="
    & $Godot --headless --path game -s res://tests/run_tests.gd
    if ($LASTEXITCODE -ne 0) { throw "GDScript tests failed" }

    Write-Host "=== 3. Running Desktop Headless Stress Benchmark ==="
    & $Godot --headless --path game -s res://tests/performance/stress_benchmark.gd
    if ($LASTEXITCODE -ne 0) { throw "Stress benchmark failed" }
} finally {
    Pop-Location
}
