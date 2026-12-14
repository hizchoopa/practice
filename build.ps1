$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$env:ZIG_LOCAL_CACHE_DIR="$PSScriptRoot/../zig-local"
$env:ZIG_GLOBAL_CACHE_DIR="$PSScriptRoot/../zig-global"
& ..\zig-windows-x86_64-0.13.0\zig.exe c++ -nostdlib++ -O2 -std=c++17 drive.cpp -o base.exe -ld3d11 -ld3dcompiler_47 -ldxgi -luser32 "-Wl,--subsystem,windows"
if ($LASTEXITCODE) {throw "Build failed"}
.\pack.ps1


