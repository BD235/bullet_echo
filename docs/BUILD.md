# Build & Toolchain Guide ("Ashline")

## 1. Pinned Toolchain Manifest (Desktop Windows)

| Component | Exact Version | Source / Location |
|---|---|---|
| Engine | `Godot 4.7.2-stable` | `https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip` -> `.toolchain/godot/` |
| C++ Bindings | `godot-cpp 10.0.0-stable` (`api_version=4.7`) | `https://codeload.github.com/godotengine/godot-cpp/zip/refs/tags/10.0.0-stable` -> `native/godot-cpp/` |
| Python | `3.12.8` (NuGet package) | `https://www.nuget.org/api/v2/package/python/3.12.8` -> `.toolchain/python/` |
| SCons | `4.9.1` | Installed via `pip install scons==4.9.1` into `.toolchain/python/` |
| C++ Compiler | `llvm-mingw 20261202-ucrt-x86_64` (`clang++ 23.1.7`, `-std=c++17`, `-fno-exceptions`) | `https://github.com/mstorsjo/llvm-mingw/releases/download/20261202/llvm-mingw-20261202-ucrt-x86_64.zip` -> `.toolchain/llvm-mingw/` |
| Fonts | `Chakra Petch` (OFL 1.1) | `https://github.com/google/fonts/tree/main/ofl/chakrapetch` -> `game/assets/fonts/` |

---

## 2. Running in Godot 4.7.2 Editor (Quick Start)

Prebuilt Windows `x86_64` GDExtension DLLs (`template_debug` and `template_release`) are already placed in `game/bin/windows/`.
1. Launch Godot `4.7.2-stable`.
2. Click **Import** and select `game/project.godot`.
3. Press **F5** (Run Project) — starts at `res://scenes/boot/boot.tscn` and loads into the Main Menu.

---

## 3. Rebuilding Native Simulation & Tests (Windows)

From the repository root:
```powershell
# One-time toolchain setup (if .toolchain/ or native/godot-cpp/ is missing)
powershell -NoProfile -ExecutionPolicy Bypass -File tools\setup_toolchain.ps1

# Compile & run C++ unit tests + build debug & release GDExtension DLLs
powershell -NoProfile -ExecutionPolicy Bypass -File tools\build_native.ps1

# Run full C++ + GDScript + headless stress benchmark suite
powershell -NoProfile -ExecutionPolicy Bypass -File tools\run_tests.ps1
```

Both Windows DLLs statically link `libc++` (`use_static_cpp=yes` default in `godot-cpp`) and depend only on `KERNEL32.dll` and Windows UCRT (`api-ms-win-crt-*.dll`).

---

## 4. Android (`arm64-v8a`) Build & Export Requirements (Manual Step)

> **Important:** Physical Android compilation and device testing were **not** performed in the desktop build environment.

To build the `arm64-v8a` native libraries and export an APK/AAB for Godot 4.7.2:

1. **Required Android Dependencies (Godot 4.7 documentation baseline)**:
   - **OpenJDK**: `17`
   - **Android SDK Platform**: `android-35` (API level 35)
   - **Android SDK Build-Tools**: `35.0.1`
   - **Android SDK Platform-Tools**: `35.0.0+`
   - **Android NDK**: `r28b` (`28.1.13356709`)
   - **CMake**: `3.10.2.4988404`
   - **Godot Export Templates**: `Godot_v4.7.2-stable_export_templates.tpz`

2. **Compile Native Shared Libraries for Android (`arm64`)**:
   Set `ANDROID_NDK_ROOT` (or `ANDROID_HOME`) and run with SCons:
   ```powershell
   .toolchain\python\tools\python.exe -m SCons platform=android arch=arm64 target=template_debug -j8
   .toolchain\python\tools\python.exe -m SCons platform=android arch=arm64 target=template_release -j8
   ```
   Output files will be written to `game/bin/android/`:
   - `libashline.android.template_debug.arm64.so`
   - `libashline.android.template_release.arm64.so`

3. **Godot Export Preset Settings**:
   - Architecture: `arm64-v8a` enabled.
   - Orientation: `Sensor Landscape`.
   - Renderer: `gl_compatibility`.
   - **Resources -> Filters to export non-resource files/folders**: MUST include `*.json` (otherwise `game/data/*.json` and `game/data/maps/*.json` will be omitted from the APK/PCK!).
   - Also verify `strings.en.translation` and `strings.id.translation` are included in the export.
