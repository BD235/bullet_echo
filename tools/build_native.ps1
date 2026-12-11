$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$PyExe = Join-Path $Root ".toolchain\python\tools\python.exe"
$LlvmDir = Join-Path $Root ".toolchain\llvm-mingw"
$ClangExe = Get-ChildItem -Path $LlvmDir -Filter "clang++.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1

if (-not (Test-Path $PyExe)) {
    throw "Python toolchain not found. Run tools\setup_toolchain.ps1 first."
}
if (-not $ClangExe) {
    throw "llvm-mingw clang++ not found. Run tools\setup_toolchain.ps1 first."
}

$env:PATH = "$($ClangExe.DirectoryName);$env:PATH"
$Jobs = [Environment]::ProcessorCount

Push-Location $Root
try {
    Write-Host "=== Building native unit tests ==="
    New-Item -ItemType Directory -Force -Path "build" | Out-Null
    $CoreSrcs = @(
        Get-ChildItem -Path "src\core\*.cpp" | ForEach-Object { $_.FullName }
        Get-ChildItem -Path "src\systems\*.cpp" | ForEach-Object { $_.FullName }
        Get-ChildItem -Path "src\ai\*.cpp" | ForEach-Object { $_.FullName }
        Get-ChildItem -Path "tests_native\*.cpp" | ForEach-Object { $_.FullName }
    )
    & $ClangExe.FullName -std=c++17 -O2 -Wall -Wextra -fno-exceptions -static "-Wl,--stack,8388608" -Isrc @CoreSrcs -o "build\native_tests.exe"
    if ($LASTEXITCODE -ne 0) { throw "Native unit tests compilation failed" }

    Write-Host "=== Running native unit tests ==="
    & "build\native_tests.exe"
    if ($LASTEXITCODE -ne 0) { throw "Native unit tests failed" }

    Write-Host "=== Preparing GDExtension DLL output targets ==="
    $OldDllDir = Join-Path $Root "build\old_dlls"
    New-Item -ItemType Directory -Force -Path $OldDllDir | Out-Null
    Get-ChildItem -Path $OldDllDir -Filter "*.dll" -ErrorAction SilentlyContinue | ForEach-Object {
        try { Remove-Item -Force -ErrorAction Stop $_.FullName } catch {}
    }
    Get-ChildItem -Path "game\bin\windows" -Filter "libashline.windows.*.dll" -ErrorAction SilentlyContinue | ForEach-Object {
        $locked = $false
        try {
            $fs = [System.IO.File]::Open($_.FullName, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
            $fs.Close()
        } catch {
            $locked = $true
        }
        if ($locked) {
            $dest = Join-Path $OldDllDir ("libashline_old_" + [Guid]::NewGuid().ToString("N") + ".dll")
            Write-Host "DLL locked by running Godot; moving aside: $($_.Name) -> $dest"
            Move-Item -Force -Path $_.FullName -Destination $dest
        }
    }

    Write-Host "=== Building GDExtension (template_debug) ==="
    & $PyExe -m SCons platform=windows use_mingw=yes use_llvm=yes arch=x86_64 target=template_debug -j $Jobs
    if ($LASTEXITCODE -ne 0) { throw "SCons template_debug failed" }

    Write-Host "=== Building GDExtension (template_release) ==="
    & $PyExe -m SCons platform=windows use_mingw=yes use_llvm=yes arch=x86_64 target=template_release -j $Jobs
    if ($LASTEXITCODE -ne 0) { throw "SCons template_release failed" }

    Remove-Item -Force -ErrorAction SilentlyContinue "game\bin\windows\*.a"

    $Objdump = Join-Path $ClangExe.DirectoryName "llvm-objdump.exe"
    if (Test-Path $Objdump) {
        Write-Host "=== Checking DLL runtime dependencies ==="
        & $Objdump -p "game\bin\windows\libashline.windows.template_debug.x86_64.dll" | Select-String "DLL Name:"
        & $Objdump -p "game\bin\windows\libashline.windows.template_release.x86_64.dll" | Select-String "DLL Name:"
    }
} finally {
    Pop-Location
}
