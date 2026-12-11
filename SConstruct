#!/usr/bin/env python
import os

env = SConscript("native/godot-cpp/SConstruct", {"api_version": "4.7"})

env.Append(CPPPATH=["src/"])

sources = []
for root, _, files in os.walk("src"):
    for fname in sorted(files):
        if fname.endswith(".cpp"):
            sources.append(os.path.join(root, fname))

plat = env["platform"]
arch = env["arch"]
target = env["target"]
suffix = f".{plat}.{target}.{arch}"

out_dir = os.path.join("game", "bin", plat)
os.makedirs(out_dir, exist_ok=True)
lib_path = os.path.join(out_dir, f"libashline{suffix}{env['SHLIBSUFFIX']}")

library = env.SharedLibrary(lib_path, sources)
Default(library)
