# Build, sign, distribute and release

[中文](BUILD.md) | **English**

## 1. Requirements (macOS)

- macOS 13+, Swift 6 toolchain (verified with Swift 6.3.3); **Command Line Tools alone** are enough to complete every build — no Xcode.app required.
- Optional: full Xcode (needed for `--universal` binaries, and for follow-up work such as `SMAppService` that requires the full SDK).

## 2. One-shot scripts

```sh
# Unit tests (Swift Testing, 26 tests / 5 suites)
sh scripts/run_tests.sh

# Build release + icon + .app + ad-hoc signing + .zip + .dmg → dist/
sh scripts/build_app.sh

# Skip icon regeneration; or build a universal binary (needs full Xcode)
sh scripts/build_app.sh --skip-icon
sh scripts/build_app.sh --universal

# Three per-architecture wrappers (all forward to build_app.sh; --skip-icon may be appended)
sh scripts/build_intel.sh        # Intel x86_64
sh scripts/build_arm64.sh        # Apple silicon arm64 (native build on Apple silicon; cross-compiling on Intel unverified)
sh scripts/build_universal.sh    # Universal (needs full Xcode; this machine has CLT only, unverified)
```

| Target | Script | Status |
|---|---|---|
| Intel x86_64 | `scripts/build_intel.sh` / `build_app.sh --arch x86_64` | Actually built on this machine (x86_64) — i.e. the current `dist/` output |
| Apple silicon arm64 | `scripts/build_arm64.sh` / `build_app.sh --arch arm64` | Script ready; no arm64 toolchain/device here, unverified |
| Universal | `scripts/build_universal.sh` / `build_app.sh --universal` | Script ready; needs full Xcode, unverified here |

When only CLT is installed (no Xcode.app), `scripts/run_tests.sh` automatically appends the Swift Testing framework link flags
(`-F` and `-rpath` pointing at `/Library/Developer/CommandLineTools/Library/Developer/Frameworks`); with full Xcode it just runs `swift test`.

Outputs of `scripts/build_app.sh`:

| Artifact | Description |
|---|---|
| `dist/Banlance.app` | App bundle (contains `Contents/Library/PrivilegedHelperTools/com.banlance.helper`, `Contents/Library/LaunchDaemons/com.banlance.helper.plist`, install/uninstall scripts, LICENSE, THIRD_PARTY_NOTICES.md) |
| `dist/Banlance-<version>-macOS.zip` | archive produced with `ditto` |
| `dist/Banlance-<version>-macOS.dmg` | disk image with an `Applications` shortcut and a "read before use" folder |

Equivalent manual commands:

```sh
swift build -c release --product Banlance
swift build -c release --product banlanced
swift build -c release --product banlance-probe   # read-only diagnostic CLI
```

## 3. Current signing status (no Apple Developer account yet)

- The build is **ad-hoc signed** (`codesign --force --sign - --identifier com.banlance.app`); the helper is signed separately first.
- First launch requires **right-click → Open**, or `xattr -dr com.apple.quarantine dist/Banlance.app`.
- Helper installation uses a LaunchDaemon plus a one-off admin authorisation (`osascript … with administrator privileges`), and does **not** depend on `SMJobBless`, which needs a Developer ID to work.
- Limitation: an ad-hoc signature cannot pass Gatekeeper on a plain double-click and cannot be notarised; before public distribution you must move to the route in the next section.

## 4. Production distribution route (once a Developer ID is available)

1. Sign with a Developer ID Application certificate: first `Contents/Library/PrivilegedHelperTools/com.banlance.helper`, then the `.app` (`codesign --force --options runtime --timestamp --sign "Developer ID Application: …"`).
2. Switch helper installation to `SMAppService.daemon(plistName:)` (macOS 13+), require the helper and the app to share a Team ID, enable the hardened runtime, and drop the `osascript` install path (keep it as a fallback when registration fails).
3. `xcrun notarytool submit dist/Banlance-<version>-macOS.zip --wait`, then `xcrun stapler staple dist/Banlance.app`.
4. Serve the update feed over HTTPS, with `UpdateFeed.sha256` matching the notarised zip; the app runs `codesign --verify --deep --strict` again before installing.
5. Every release ships the supported-model record from `banlance-probe --json` plus an updated `VERIFICATION.md`.

## 5. Release cadence

| Channel | Version | Content | Cadence |
|---|---|---|---|
| Alpha | 1.0.x-alpha.N | New model key tables, new policy branches; self-check output required | On merge |
| Stable | 1.0.x | Fixes and docs; a patch release never changes SMC write semantics | Every 2–4 weeks or on demand |
| Feature | 1.x.0 | New modules (notification centre, more scheduled actions, …); bumps the minor version | Evaluated quarterly |

- Versioning: `MAJOR.MINOR.PATCH`; `CFBundleShortVersionString` and `HelperConstants.version` move together, and `UpdateChecker` compares dotted numbers.
- Release checklist: `run_tests.sh` all green → `build_app.sh` → `--self-test` on real hardware (at least an Intel T2 and one Apple silicon) → refresh screenshots → update `VERIFICATION.md` → tag with dmg/zip and SHA-256 attached.

## 6. Windows build (sources and scripts, unverifiable on this machine)

`windows/` holds a standalone WPF (.NET 8) implementation plus packaging scripts; **this machine is macOS, so it has not been compiled, run or verified on Windows 10/11 hardware**.

| File | Purpose |
|---|---|
| `windows/BanlanceWin/BanlanceWin.csproj` | WPF project, `net8.0-windows`, references `System.Management` |
| `windows/BanlanceWin/App.xaml(.cs)`, `MainWindow.xaml(.cs)` | Main window and sidebar navigation across 6 pages (overview / battery / cooling / power-hungry apps / settings / about) |
| `windows/BanlanceWin/Services/PowerService.cs` | `GetSystemPowerStatus`, `PowerCfg /getactivescheme`, battery WMI `BatteryFullChargedCapacity` / `CycleCount` / `DesignCapacity` (degrades by vendor availability) |
| `windows/BanlanceWin/Services/FanService.cs` | Reads temperatures via WMI `root\wmi` → `MSAcpi_ThermalZoneTemperature`; probes OEM fan interfaces (Dell `root\dcim\sysman`, etc.) and clearly stays read-only, pointing at OEM tools, when unsupported |
| `windows/BanlanceWin/Services/ChargeLimitService.cs` | Probes vendor WMI classes per brand (Lenovo `root\wmi:Lenovo_…SetBatteryChargeMode`, etc.); marks "unsupported device" when nothing is found |
| `windows/BanlanceWin/Services/AppPowerService.cs` | `Process` CPU-time ranking |
| `windows/build.ps1` | `dotnet publish -c Release -r win-x64 --self-contained` plus optional Inno Setup compile |
| `windows/installer/BanlanceWin.iss` | Inno Setup 6 script: x64, current-user/all-users, Start menu, uninstaller; explains at install time when admin is needed for vendor WMI calls |

Building on Windows 10/11 (x64):

```powershell
# Requires the .NET 8 SDK; optionally Inno Setup 6 (ISCC.exe on PATH)
cd windows
powershell -ExecutionPolicy Bypass -File build.ps1
# Output: windows/dist/win-x64/BanlanceWin.exe, windows/dist/BanlanceSetup-<version>.exe (with Inno Setup installed)
```

Distribution notes for Windows: an unsigned exe triggers SmartScreen ("Windows protected your PC") on first run — click "More info → Run anyway"; public distribution needs a code-signing certificate (EV/OV), with `signtool sign /fd sha256 /tr <timestamp> /td sha256` applied to both the exe and the installer.

## 7. Release assertions and CI (since v3.0.5)

The last step of a release is `scripts/check-release.sh`. Both build scripts call it automatically and abort with `exit 1` if any assertion fails:

| Assertion | Why it exists |
|---|---|
| App and helper are both universal (x86_64 + arm64) | A missing arm64 slice means it cannot install on Apple silicon |
| The helper must carry a code signature | "code object is not signed at all" makes it unexecutable on arm64 (the real v3.0.4 incident) |
| Helper and app pass `--strict` verification | Catches signatures invalidated by lipo, replacement or archiving |
| The bundled `install-helper.sh` contains the architecture branch | Prevents shipping the old script inside a new build |
| `remove-signature` appears only in the Intel branch | Same reason |
| The bundle contains `diagnose-helper.sh` | Users must be able to run it when reporting |
| `Info.plist` version matches the script's `VERSION` | Prevents a bundle/tag version mismatch |

Run it manually: `sh scripts/check-release.sh dist universal` (pass `x86_64` / `arm64` for single-architecture builds).

CI (`.github/workflows/ci.yml`) runs on the **Apple silicon `macos-15` runner**, because the development machine is Intel and arm64 problems always look green locally:

- `build-arm64`: unit tests → universal build → release assertions → upload dmg/zip;
- `helper-smoke`: installs the helper with `sudo` and prints `launchctl print`, the installed helper's signature and `helper.log`, so you can see whether it took the `direct` or `launcher` path. The job is marked `continue-on-error` because the runner is a VM without an SMC — it provides evidence, not a gate.

> When your only machine is Intel, trust the `helper-smoke` log from CI over a green local build for anything involving binaries or signing.
