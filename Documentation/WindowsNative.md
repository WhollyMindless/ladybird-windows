# Native Windows work in this fork

This fork tracks native x64 Windows builds of [Ladybird](https://github.com/LadybirdBrowser/ladybird).
Upstream already has an experimental Windows UI, Windows platform implementations, and Windows CI.
This is build and compatibility work on that implementation, rather than a new browser port.

**Status on 2026-12-04: the native browser builds and passes the basic runtime checks below on Windows 11 x64.**
The development executable is `Build/release/bin/ladybird.exe`; use the run helper below to launch it.

WSL2 remains the upstream-supported Windows route. See the
[upstream build instructions](BuildInstructionsLadybird.md#windows),
[Windows support tracker](https://github.com/LadybirdBrowser/ladybird/issues/38), and
[Windows alpha tasks](https://github.com/LadybirdBrowser/ladybird/issues/16840).
Native Windows has remaining feature gaps and release work, including signing, updates, and crash reporting.

## Prerequisites

- Windows 11 x64 and PowerShell 7.
- Git and Python 3.12 on `PATH`.
- Visual Studio Build Tools with Desktop development with C++, the Windows SDK, and C++ CMake tools (including Ninja).
- LLVM/Clang-CL. The initial build uses [LLVM 20.1.8 for Windows x64](https://github.com/llvm/llvm-project/releases/tag/llvmorg-20.1.8),
  matching upstream's Windows CI fallback version. Upstream's compiler checker enforces its minimum version.
- [Rust through rustup](https://rustup.rs/). The repository's `rust-toolchain.toml` selects the required toolchain;
  the initial checkout pins Rust 1.98.0.
- CMake 3.30 or later. Visual Studio's bundled CMake is sufficient with the architecture fix in this fork.

Qt and the other native libraries are built by the repository's pinned vcpkg configuration.
The first build downloads and compiles substantial dependencies. Use a local SSD with ample free space.
The initial machine had 64 GB RAM and more than 200 GB free; the build uses eight jobs.
These are the test machine's resources, not measured minimum requirements.

## Commands

For a new checkout of this work branch:

```powershell
git clone --branch windows/native-bootstrap https://github.com/WhollyMindless/ladybird-windows.git
cd ladybird-windows
```

From the checkout, run:

```powershell
pwsh -File Meta/windows.ps1 -Action Check
pwsh -File Meta/windows.ps1 -Action Build -Jobs 8
pwsh -File Meta/windows.ps1 -Action Run -Url https://example.com
```

The helper discovers Visual Studio and enters its x64 developer environment. `Check` verifies the tools,
compiles and runs a small program using the Windows SDK and C++ standard library, and checks vcpkg host detection.
It does not build Ladybird. Rustup may download the pinned Rust toolchain if it is not installed yet.

`Build` invokes upstream's `Meta/ladybird.py` for the `ladybird` target, which also builds its helper processes.
The console log is saved to `Build/windows-release.log`. Dependency failures have more detailed logs under
`Build/vcpkg-release/buildtrees/`; CMake's manifest log is `Build/release/vcpkg-manifest-install.log`.
`Run` launches the existing browser without rebuilding. The expected executable is `Build/release/bin/ladybird.exe`.
Use `-Preset Debug` consistently for a debug build and run.

The helper also recognizes tools isolated inside this checkout:

- `Build/tools/llvm/bin/clang-cl.exe`
- `Build/tools/cargo/bin/rustup.exe`, with its toolchains in `Build/tools/rustup`

These tools and build outputs are ignored by Git. They are present on the initial development machine but are not
included in a clone of the fork. On another machine, install the prerequisites above; the helper uses the installed
toolchains when isolated ones are absent. Run the helper as a separate `pwsh -File` process as shown above so that its
developer environment is limited to that process.

## First reproduced configuration failure

Starting point: upstream commit `b9836ce7e6d950e3c75234a02335dc1f9371033f`, investigated on 2026-12-04.

The stock build failed before dependency installation:

```text
Unable to automatically detect architecture for vcpkg, please set VCPKG_TARGET_TRIPLET manually
```

Visual Studio Build Tools 2026 supplied a 32-bit CMake 4.2.3-msvc3 executable. Its `OS_PLATFORM` query returned `x86`
on the AMD64 host. The vcpkg configuration now consults Windows' `PROCESSOR_ARCHITEW6432` when running under WOW64,
allowing it to select `x64-windows`. Explicit triplet and cross-compilation overrides retain their existing behavior.

The original module fails the regression check on that CMake executable. The patched module passes with both the
32-bit Visual Studio CMake and vcpkg's 64-bit CMake 4.4.5. The native compiler/SDK smoke check also passes.

The standalone host check can be run from a scratch directory:

```powershell
cmake -DEXPECTED_TRIPLET=x64-windows -P C:/path/to/ladybird/Meta/CMake/tests/vcpkg_host_triplet.cmake
```

## Validation results

- [x] Fork and local upstream remote configured.
- [x] Native Clang/Rust toolchains available.
- [x] C++ compiler, Windows SDK, linker, and executable smoke check passed.
- [x] Reproduced and fixed the 32-bit CMake host-detection failure.
- [x] Completed all 69 native dependencies and the 2,822-step browser build.
- [x] Headless local HTML rendered the JavaScript result `JavaScript passed: 42` and exited with code 0.
- [x] Headless HTTPS navigation to `https://example.com` returned the page text and exited with code 0.
- [x] Headless screenshot produced an inspected 800 x 600 PNG with text, CSS layout, and SVG rendering; exit code 0.
- [x] Native Qt window displayed the HTTPS page and the local HTML/JavaScript page.
- [x] Address-bar navigation and Back navigation worked in the native window.
- [x] Closing the native window exited with code 0, with no browser/helper processes remaining.

The checks used isolated profiles under `Build/windows-smoke`. They did not change the default browser or choose
search, privacy, or update preferences on the welcome page. The local rendering evidence is
`Build/windows-smoke/render.png`; stdout/stderr logs are alongside it. These generated artifacts are not committed.

The tested source is upstream `b9836ce7e6d950e3c75234a02335dc1f9371033f` with this fork's WOW64 configuration fix.
The toolchain was Visual Studio Build Tools 2026 (MSVC 14.50.35717 and Windows SDK 10.0.26100.0), Clang-CL 20.1.8,
and Rust 1.98.0 on Windows 11 Pro build 26200. Upstream's pinned dependency manifest supplied Qt 6.11.3.

## Remaining work

This is a development build, not a Windows installer. Keep the DLLs and Qt plugins beside the executable and the
resources under `Build/release/share`; copying only `ladybird.exe` is insufficient. Packaging, distribution, and the
upstream Windows alpha tasks remain separate work.

The runtime reports that the origin private file system is unavailable on this platform. Normal window shutdown
also logged some IPC messages for already-closed connections or pages, although it exited successfully. The smoke
checks do not establish broad website compatibility, media/device support, accessibility, or production readiness.
