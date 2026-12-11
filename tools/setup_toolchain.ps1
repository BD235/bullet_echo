$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$ToolchainDir = Join-Path $Root ".toolchain"
$NativeDir = Join-Path $Root "native"
$FontDir = Join-Path $Root "game\assets\fonts"
$TmpDir = Join-Path $ToolchainDir "_downloads"

New-Item -ItemType Directory -Force -Path $ToolchainDir, $NativeDir, $FontDir, $TmpDir | Out-Null

function Download-File {
    param([string]$Url, [string]$Dest)
    if (Test-Path $Dest) {
        Write-Host "[skip] Already downloaded: $Dest"
        return
    }
    Write-Host "[download] $Url -> $Dest"
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $Dest -TimeoutSec 300
}

# 1. Godot 4.7.2-stable win64
$GodotDir = Join-Path $ToolchainDir "godot"
$GodotConsoleExe = Join-Path $GodotDir "Godot_v4.7.2-stable_win64_console.exe"
if (-not (Test-Path $GodotConsoleExe)) {
    $GodotZip = Join-Path $TmpDir "Godot_v4.7.2-stable_win64.exe.zip"
    Download-File "https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip" $GodotZip
    New-Item -ItemType Directory -Force -Path $GodotDir | Out-Null
    Expand-Archive -Force -Path $GodotZip -DestinationPath $GodotDir
} else {
    Write-Host "[skip] Godot 4.7.2 already installed"
}

# 2. Python 3.12.8 (NuGet package) + SCons 4.9.1
$PyDir = Join-Path $ToolchainDir "python"
$PyExe = Join-Path $PyDir "tools\python.exe"
if (-not (Test-Path $PyExe)) {
    $PyZip = Join-Path $TmpDir "python.3.12.8.nupkg.zip"
    Download-File "https://www.nuget.org/api/v2/package/python/3.12.8" $PyZip
    New-Item -ItemType Directory -Force -Path $PyDir | Out-Null
    Expand-Archive -Force -Path $PyZip -DestinationPath $PyDir
} else {
    Write-Host "[skip] Python 3.12.8 already installed"
}

$ErrorActionPreference = "Continue"
& $PyExe -m SCons --version *> $null
$HasScons = ($LASTEXITCODE -eq 0)
$ErrorActionPreference = "Stop"

if (-not $HasScons) {
    Write-Host "[pip] Ensuring pip & installing scons==4.9.1"
    $ErrorActionPreference = "Continue"
    & $PyExe -m pip --version *> $null
    $HasPip = ($LASTEXITCODE -eq 0)
    $ErrorActionPreference = "Stop"
    if (-not $HasPip) {
        & $PyExe -m ensurepip --upgrade
    }
    & $PyExe -m pip install --no-warn-script-location scons==4.9.1
} else {
    Write-Host "[skip] SCons already installed"
}

# 3. llvm-mingw (ucrt-x86_64)
$LlvmDir = Join-Path $ToolchainDir "llvm-mingw"
$ClangExe = Get-ChildItem -Path $LlvmDir -Filter "clang++.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $ClangExe) {
    Write-Host "[api] Querying latest llvm-mingw release..."
    $relJson = Invoke-RestMethod -UseBasicParsing -Uri "https://api.github.com/repos/mstorsjo/llvm-mingw/releases/latest" -TimeoutSec 60
    $asset = $relJson.assets | Where-Object { $_.name -like "*-ucrt-x86_64.zip" } | Select-Object -First 1
    if (-not $asset) {
        throw "Could not find *-ucrt-x86_64.zip in latest llvm-mingw release"
    }
    $LlvmZip = Join-Path $TmpDir $asset.name
    Download-File $asset.browser_download_url $LlvmZip
    New-Item -ItemType Directory -Force -Path $LlvmDir | Out-Null
    Expand-Archive -Force -Path $LlvmZip -DestinationPath $LlvmDir
    $asset.name | Out-File -Encoding utf8 (Join-Path $LlvmDir "VERSION.txt")
} else {
    Write-Host "[skip] llvm-mingw already installed at $($ClangExe.DirectoryName)"
}

# 4. godot-cpp 10.0.0-stable
$GodotCppDir = Join-Path $NativeDir "godot-cpp"
$GodotCppSConstruct = Join-Path $GodotCppDir "SConstruct"
if (-not (Test-Path $GodotCppSConstruct)) {
    $CppZip = Join-Path $TmpDir "godot-cpp-10.0.0-stable.zip"
    Download-File "https://codeload.github.com/godotengine/godot-cpp/zip/refs/tags/10.0.0-stable" $CppZip
    $ExtractTmp = Join-Path $TmpDir "godot-cpp-extract"
    if (Test-Path $ExtractTmp) { Remove-Item -Recurse -Force $ExtractTmp }
    Expand-Archive -Force -Path $CppZip -DestinationPath $ExtractTmp
    $Inner = Get-ChildItem -Path $ExtractTmp -Directory | Select-Object -First 1
    if (Test-Path $GodotCppDir) { Remove-Item -Recurse -Force $GodotCppDir }
    Move-Item -Path $Inner.FullName -Destination $GodotCppDir
    Remove-Item -Recurse -Force $ExtractTmp -ErrorAction SilentlyContinue
} else {
    Write-Host "[skip] godot-cpp 10.0.0-stable already present"
}

# 5. Chakra Petch fonts (OFL)
$FontFiles = @(
    @{ Name = "ChakraPetch-Regular.ttf"; Url = "https://github.com/google/fonts/raw/main/ofl/chakrapetch/ChakraPetch-Regular.ttf" },
    @{ Name = "ChakraPetch-SemiBold.ttf"; Url = "https://github.com/google/fonts/raw/main/ofl/chakrapetch/ChakraPetch-SemiBold.ttf" },
    @{ Name = "ChakraPetch-Bold.ttf"; Url = "https://github.com/google/fonts/raw/main/ofl/chakrapetch/ChakraPetch-Bold.ttf" },
    @{ Name = "OFL.txt"; Url = "https://github.com/google/fonts/raw/main/ofl/chakrapetch/OFL.txt" }
)
foreach ($f in $FontFiles) {
    Download-File $f.Url (Join-Path $FontDir $f.Name)
}

# Verification summary
$GodotVer = & $GodotConsoleExe --version
$PyVer = & $PyExe --version
$SconsVer = (& $PyExe -m SCons --version | Select-Object -First 2) -join " "
$ClangFound = Get-ChildItem -Path $LlvmDir -Filter "clang++.exe" -Recurse | Select-Object -First 1
$ClangVer = (& $ClangFound.FullName --version | Select-Object -First 1)

Write-Host "=== TOOLCHAIN READY ==="
Write-Host "Godot:     $GodotVer ($GodotConsoleExe)"
Write-Host "Python:    $PyVer ($PyExe)"
Write-Host "SCons:     $SconsVer"
Write-Host "Clang++:   $ClangVer ($($ClangFound.FullName))"
Write-Host "godot-cpp: 10.0.0-stable ($GodotCppDir)"
Write-Host "Fonts:     $FontDir"
