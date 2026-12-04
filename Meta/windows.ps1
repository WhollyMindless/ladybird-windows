#requires -Version 7.0
<#
.SYNOPSIS
Checks, builds, or runs the experimental native Windows browser.
.EXAMPLE
pwsh -File Meta/windows.ps1 -Action Check
.EXAMPLE
pwsh -File Meta/windows.ps1 -Action Build -Jobs 8
.EXAMPLE
pwsh -File Meta/windows.ps1 -Action Run -Url https://example.com
#>
[CmdletBinding()]
param(
    [ValidateSet('Check', 'Build', 'Run')]
    [string] $Action = 'Check',
    [ValidateSet('Release', 'Debug')]
    [string] $Preset = 'Release',
    [ValidateRange(1, 128)]
    [int] $Jobs = 8,
    [string] $Url = 'about:blank'
)

$ErrorActionPreference = 'Stop'
if (-not $IsWindows) {
    throw 'This helper requires Windows. Use Meta/ladybird.py on other platforms.'
}
if ([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'This helper currently supports x64 Windows only.'
}

function Invoke-Checked([string] $Program, [string[]] $Arguments) {
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Program exited with code $LASTEXITCODE."
    }
}

$sourceRoot = Split-Path -Parent $PSScriptRoot
Push-Location $sourceRoot
try {
    $python = (Get-Command python.exe -ErrorAction Stop).Source
    if ($Action -eq 'Run') {
        Invoke-Checked $python @('Meta/ladybird.py', 'run', '--no-build', '--preset', $Preset, 'ladybird', $Url)
        return
    }

    $installerDirectory = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer'
    $vswhere = Join-Path $installerDirectory 'vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere)) {
        throw 'Install Visual Studio Build Tools with Desktop development with C++, CMake tools, and a Windows SDK.'
    }
    $vsRoot = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($LASTEXITCODE -ne 0 -or -not $vsRoot) {
        throw 'No Visual Studio installation with x64 C++ build tools was found.'
    }
    $env:PATH = "$installerDirectory;$env:PATH"
    & (Join-Path $vsRoot 'Common7/Tools/Launch-VsDevShell.ps1') -Arch amd64 -HostArch amd64 -SkipAutomaticLocation

    # Prefer this checkout's isolated tools if present; otherwise use the installed toolchains.
    $localTools = Join-Path $sourceRoot 'Build/tools'
    $llvmDirectory = Join-Path $localTools 'llvm/bin'
    if (Test-Path (Join-Path $llvmDirectory 'clang-cl.exe')) {
        $env:PATH = "$llvmDirectory;$env:PATH"
    } elseif (Test-Path "$env:ProgramFiles/LLVM/bin/clang-cl.exe") {
        $env:PATH = "$env:ProgramFiles/LLVM/bin;$env:PATH"
    }
    if (Test-Path (Join-Path $localTools 'cargo/bin/rustup.exe')) {
        $env:CARGO_HOME = Join-Path $localTools 'cargo'
        $env:RUSTUP_HOME = Join-Path $localTools 'rustup'
        $env:PATH = "$env:CARGO_HOME/bin;$env:PATH"
    } elseif (Test-Path "$env:USERPROFILE/.cargo/bin/rustup.exe") {
        $env:PATH = "$env:USERPROFILE/.cargo/bin;$env:PATH"
    }

    foreach ($tool in @('git', 'cmake', 'ninja', 'clang-cl', 'clang', 'rustc', 'cargo', 'rc', 'mt')) {
        if (-not (Get-Command "$tool.exe" -ErrorAction SilentlyContinue)) {
            throw "Missing $tool. See Documentation/WindowsNative.md for prerequisites."
        }
    }
    Invoke-Checked $python @('Meta/Utils/find_compiler.py') | Out-Null
    Invoke-Checked 'cmake' @('--version')
    Invoke-Checked 'clang-cl' @('--version')
    Invoke-Checked 'rustc' @('--version')
    Invoke-Checked 'cargo' @('--version')

    # Catch SDK, compiler, and linker mismatches before downloading and compiling the dependencies.
    $probeDirectory = Join-Path $sourceRoot 'Build/windows-preflight'
    New-Item -ItemType Directory -Force $probeDirectory | Out-Null
    Push-Location $probeDirectory
    try {
        @'
#include <windows.h>
#include <vector>
static_assert(sizeof(void*) == 8, "An x64 toolchain is required");
int main() { return std::vector<DWORD>{GetCurrentProcessId()}.front() == 0; }
'@ | Set-Content -LiteralPath toolchain.cpp -Encoding utf8NoBOM
        Invoke-Checked 'clang-cl' @('/nologo', '/std:c++latest', '/EHsc', '/MD', 'toolchain.cpp', '/Fe:toolchain.exe')
        Invoke-Checked './toolchain.exe' @()
        Invoke-Checked 'cmake' @('-DEXPECTED_TRIPLET=x64-windows', '-P', "$sourceRoot/Meta/CMake/tests/vcpkg_host_triplet.cmake")
    } finally {
        Pop-Location
    }
    Write-Host 'Windows toolchain check passed.'

    if ($Action -eq 'Build') {
        $env:CMAKE_BUILD_PARALLEL_LEVEL = "$Jobs"
        $env:VCPKG_MAX_CONCURRENCY = "$Jobs"
        # The browser target also depends on its helper processes (see UI/CMakeLists.txt).
        & $python Meta/ladybird.py build --preset $Preset --jobs $Jobs ladybird 2>&1 |
            Tee-Object -FilePath "Build/windows-$($Preset.ToLowerInvariant()).log"
        if ($LASTEXITCODE -ne 0) {
            throw "Ladybird build failed with code $LASTEXITCODE. See Build/windows-$($Preset.ToLowerInvariant()).log."
        }
    }
} finally {
    Pop-Location
}
