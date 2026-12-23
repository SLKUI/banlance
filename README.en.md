# Banlance (衡)

[中文](README.md) | **English**

> A battery-health and thermal-control center for macOS — the niche AlDente Pro and Macs Fan Control Pro cover.
> Native Swift + SwiftUI, implemented from scratch, **no third-party runtime code** (MIT License).

[![Latest release](https://img.shields.io/github/v/release/SLKUI/banlance?label=latest&color=2ea44f)](https://github.com/SLKUI/banlance/releases/latest)
[![Total downloads](https://img.shields.io/github/downloads/SLKUI/banlance/total?label=downloads&color=4c8eda)](https://github.com/SLKUI/banlance/releases)
[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-000000?logo=apple&logoColor=white)](#download)
[![License: MIT](https://img.shields.io/github/license/SLKUI/banlance)](LICENSE)
[![CI](https://github.com/SLKUI/banlance/actions/workflows/ci.yml/badge.svg)](https://github.com/SLKUI/banlance/actions/workflows/ci.yml)

> The screenshots below show the Chinese UI. The app is fully bilingual — switch to English under Settings → Appearance / Language.

## Download

**Latest: v3.0.8** · **macOS 13 Ventura or later** · universal single package (Intel + Apple silicon) · all features free, no in-app purchases

| Installer | Notes |
|---|---|
| [**Banlance-3.0.8-macOS-universal.dmg**](https://github.com/SLKUI/banlance/releases/download/v3.0.8/Banlance-3.0.8-macOS-universal.dmg) | **Recommended**, 7.6 MB — mount and drag into Applications |
| [Banlance-3.0.8-macOS-universal.zip](https://github.com/SLKUI/banlance/releases/download/v3.0.8/Banlance-3.0.8-macOS-universal.zip) | No mounting needed, 6.8 MB — unzip to get the `.app` |

Changelog: **[Releases](https://github.com/SLKUI/banlance/releases)**. The repo **keeps only the latest installer** — older builds are delisted, so always grab the newest one at the top of this page.

- **First launch**: the build is ad-hoc signed and not notarized by Apple, so Gatekeeper blocks it once — in Finder, **right-click the app → Open** to allow it.
- **Control access**: after launching, go to Settings → Privileged Helper → Install and enter your admin password once (it installs as a LaunchDaemon). Until then the app runs read-only and cannot write fan speeds or charge limits to the SMC.
- **System requirement**: macOS 13 Ventura or later.
- **Chips**: one package carries both `x86_64` and `arm64`, shared by Apple silicon (M1–M4) and Intel (T2 and older); `scripts/check-release.sh` asserts both slices exist before any release.
- **Windows**: only source code lives in `windows/` — **no Windows installer yet**.

<!-- When releasing: update the version number, the dmg/zip file names and the file sizes in this section. -->

![Overview](docs/screenshots/01-overview.jpg)

| Battery | Cooling | About |
|---|---|---|
| ![Battery](docs/screenshots/02-battery.jpg) | ![Cooling](docs/screenshots/03-cooling.jpg) | ![About](docs/screenshots/04-about.jpg) |

| Power-hungry apps / processes | Settings |
|---|---|
| ![Power-hungry apps](docs/screenshots/05-apps.jpg) | ![Settings](docs/screenshots/06-settings.jpg) |

## What's fixed in v3.0.8 (2026-12-23)

- **"Unsupported" gave no reason (fixed)**: inside the helper, `exists(key)` treated "SMC cannot be opened" and "key absent" as the same false, so any read failure surfaced as "this model is not supported". The capability card now has an SMC self-check line that distinguishes "cannot open AppleSMC (with the exact error)", "OK, N keys readable" and "opened but the key table cannot be read", and the note says whether the channel is closed by the model/OS or blocked at read time.
- The "does not affect BCLM limiting" hint is now architecture-aware and no longer talks about Intel BCLM on Apple silicon.

## What's fixed in v3.0.7 (2026-12-23)

- **"This package has no arm64 helper (detected: unknown)" on some Macs (fixed)**: the installer used `/usr/bin/lipo` to read architectures, but `lipo` ships with the Xcode command line tools — on a Mac that has never had developer tools it is unavailable, so "cannot read arch" was misreported as "no arm64 slice", and even a correct universal build refused to install. It now uses the built-in `/usr/bin/file` (present on every Mac) with `lipo` only as a fallback, and prints the raw `file` output — a leftover directory now shows as `directory` instead of `unknown`.
- **App version in diagnostics showed a PlistBuddy error string (fixed)**: when the Info.plist lookup failed, the error text was concatenated into the version. The app now stages its Info.plist alongside the installer and the script checks the file exists before reading it, so the first error line reads `App version 3.0.7 / arch x86_64 + arm64`.

## What's fixed in v3.0.6 (2026-12-23)

- **Scheduled tasks never fired if the Mac slept through the target minute (fixed)**: the old check only matched when the current hour and minute equalled the plan's, so closing the lid overnight meant the 08:00 "set limit to 80%" simply never ran, silently. It now resolves the most recent occurrence and catches up within a 30-minute window after wake, logging `catch-up (N min late)`; later than that is treated as expired so you do not get stale actions firing mid-day.
- **Scheduled calibration was skipped silently (fixed)**: if a calibration was already running, the plan was dropped with no trace. It now writes to `helper.log` and surfaces in Settings → last error.
- **Tighter helper permissions**: the token moved from `0640 root:admin` to `0600` owned by the logged-in user, and the socket now verifies the peer uid with `getpeereid`, accepting only root and the current console user. Previously any admin-group process on the same Mac could read the token and drive fans and charge limits directly.

## What's new in v3.0.5 (2026-12-23)

- **Helper fails to install on Apple silicon (critical fix)**: up to v3.0.4 the install script ran `codesign --remove-signature` to work around launchd on macOS 26 rejecting ad-hoc daemons with EIO(5). That is harmless on Intel, but the Apple silicon kernel requires every executable to carry a valid signature — once it is stripped, the helper is killed the moment it starts, showing up as "installed but always offline" / "not ready within 15 seconds". The script now branches by architecture: on Apple silicon it only repairs the signature and never removes it, and adds a `/bin/sh` launcher (launchd validates the platform-signed `/bin/sh`, the helper is exec'd by it with its own signature intact); `remove-signature` remains only as an Intel last resort.
- **Architecture check for installers**: an Intel-only installer on Apple silicon now fails with a clear "use the universal build" message instead of failing silently.
- **Success criterion**: installation now counts as successful only when the socket and token are ready, not merely when `bootstrap` returns 0; on failure the script prints architecture, signature state, `launchctl print` and the tail of `helper.log`.
- **New `scripts/diagnose-helper.sh`**: a read-only diagnostic (no admin rights needed) that collects helper install and runtime evidence in one command.
- **Cleaner uninstall**: `uninstall-helper.sh` now also removes the launcher and any `launchctl submit` registration.

> Verified on CI: four jobs (macOS 26 / 15 × Intel / Apple silicon) all pass; on Apple silicon (macOS 26 arm64) the helper actually installed and started via `direct` with a valid signature. After upgrading, reinstall the helper once in Settings → Privileged Helper so the old unsigned copy is replaced.

## What's new in v3.0.4 (Dec 2026)

- **Power-flow diagram**: redrawn AlDente-style — adapter → computer → funnel-shaped split → chip / battery, with light flowing left to right along the whole path; plugged-in and on-battery states are drawn separately and the split ratio follows the real power draw.
- **Charge-limit slider**: fixed the knob being stuck at 0%; dragging now moves in 5% steps (50–100%) with a 0–100 scale underneath.
- **Redesigned segmented controls**: Appearance / Language / Temperature unit are now equal-width three-part controls with a sliding indicator — follow system, dark / light, Chinese / English, Celsius / Fahrenheit all switch precisely.
- **Settings page**: fixed missing side padding and text clipping/overflow in the Helper, Quit and Privacy groups; when the Helper is older than the app it now shows an “update available” hint plus old → new version numbers.
- **Cooling page**: the “Pin” button shows “Pinned” immediately, and “Follow curve” stays available while pinned.
- **Battery page**: the adapter name gets its own line; the charge-limit card puts a larger number on the left with the slider and presets stacked on the right.
- **Power-hungry apps page**: the top statistics now fit on a single line.
- **About page**: new author avatar; implementation notes removed, only feature descriptions remain; the version card uses the real app icon.
- **Sidebar brand block**: official icon plus larger “衡 / BANLANCE” wordmark.
- **Translation**: 41 English strings added; fixed Chinese leaking into English mode.

Full history: [Releases](https://github.com/SLKUI/banlance/releases) · [docs/RELEASE_NOTES.md](docs/RELEASE_NOTES.md). The Chinese README keeps the detailed notes for every version.

## What this is

“衡” puts the two things Mac users fiddle with most into one dark interface:

- **Charging management**: 50–100% charge limit, Top Up, active discharge, sailing mode, overheat protection,
  calibration flow, scheduled tasks, health / cycle / temperature / power-flow visualisation, health history curves.
- **Cooling management**: per-fan current / min / max / target RPM, Quiet / Balanced / Performance presets,
  a draggable temperature-curve editor, curve-driven control from a selectable sensor, full sensor enumeration,
  large CPU / GPU temperatures with trend lines.
- **Menu bar panel**: a merged panel — battery on top, fans below: level bar with limit marker, six limit presets plus Top Up,
  power flow, left/right fan RPM, five presets (including full blast), one-click restore to system auto, and the About window.
  The menu bar icon stays resident; closing the window does not quit.
- **Your data stays yours**: local-only by default; reports are generated only after you opt in and can optionally be pushed to
  **your own GitHub repository**; update checks read the latest tag from **GitHub Releases**.
- **Safety takes priority over user settings**: 95°C forces full blast; ≥85°C keeps fans at 70% or more; if the app quits, times out,
  or loses sensor readings, control falls back to system Auto; every SMC write is read back and verified, and rolled back on failure.

This is not a tool that pretends every feature works everywhere: the writable SMC keys differ between models and macOS versions,
and the UI states plainly which capabilities are available and which are limited by the system.

## Repository layout

```
Banlance/
├── Package.swift                  SwiftPM (macOS 13+, Swift 5 language mode)
├── Sources/
│   ├── BanlanceKit/               Shared library: SMC transport and codecs, battery/fan/sensor reads, policy, protocols, verification
│   ├── BanlanceDaemon/            Privileged helper (the only process that writes to the SMC)
│   ├── BanlanceProbe/             Read-only diagnostic CLI (banlance-probe)
│   └── BanlanceApp/               SwiftUI app (6 pages + menu bar + App Intents shortcuts)
├── Tests/BanlanceKitTests/        Swift Testing unit tests (26 tests / 5 suites)
├── Resources/                     Info.plist, LaunchDaemon plist, AppIcon.icns
├── scripts/                       build_app.sh, build_intel.sh / build_arm64.sh / build_universal.sh, run_tests.sh,
│                                  install-helper.sh, uninstall-helper.sh, make_icon.swift
├── windows/                       Windows build (WPF C# sources + build.ps1 + Inno Setup script, not verified on this machine)
├── docs/                          Research, design, support matrix, build, usage, FAQ, verification report, release notes, screenshots
├── dist/                          Build output (.app / .zip / .dmg)
├── LICENSE                        MIT
└── THIRD_PARTY_NOTICES.md         References and license notices
```

## Quick start

Requirements: macOS 13 or later; Command Line Tools are enough (full Xcode optional).

```sh
# 1) Run the unit tests
sh scripts/run_tests.sh

# 2) Build .app + .zip + .dmg (current architecture, ad-hoc signed)
sh scripts/build_app.sh

# 2b) Build a universal Intel + Apple silicon bundle (compile separately, then lipo; Command Line Tools only)
sh scripts/build_universal_lipo.sh

# 3) Run the app
open dist/Banlance.app
```

- First launch: because the build is **ad-hoc signed** (no Apple Developer account), open it once via
  **right-click → Open** in Finder, or run `xattr -dr com.apple.quarantine dist/Banlance.app`.
- The app starts in **read-only mode**: battery level, temperatures, fans, power flow, power-hungry app ranking, and so on.
- Enabling control: go to Settings → Privileged Helper → Install and enter your admin password once. The helper installs as a
  LaunchDaemon at `/Library/LaunchDaemons/com.banlance.helper.plist` and is the only process allowed to write the SMC.
- Removing the helper: click “Uninstall Helper and restore defaults” in Settings, or run
  `sudo /bin/sh dist/Banlance.app/Contents/Resources/uninstall-helper.sh`. Uninstalling first restores a 100% charge limit and
  system-auto fan control, then removes the files.

Further reading:

- [Usage and feature list](docs/USAGE.en.md) · [中文](docs/USAGE.md)
- [Uninstall and restore defaults](docs/UNINSTALL.en.md) · [中文](docs/UNINSTALL.md)
- [FAQ and system limitations](docs/FAQ.en.md) · [中文](docs/FAQ.md)
- [Build, signing, distribution and release cadence](docs/BUILD.en.md) · [中文](docs/BUILD.md)
- [Feature comparison: Banlance vs AlDente Pro vs Macs Fan Control Pro](docs/COMPARISON.en.md) · [中文](docs/COMPARISON.md)
- [Model support matrix](docs/SUPPORT_MATRIX.en.md) · [中文](docs/SUPPORT_MATRIX.md)
- [Research and license conclusions](docs/RESEARCH.md) (中文)
- [Design and security model](docs/DESIGN.md) (中文)
- [Item-by-item verification report (with evidence and unverified items)](docs/VERIFICATION.md) (中文)
- [Release notes](docs/RELEASE_NOTES.md) (中文)
- [Discussions (Q&A / ideas / announcements)](https://github.com/SLKUI/banlance/discussions)
- [SPONSORS.md](SPONSORS.md)

> Usage, uninstall, FAQ, build, feature comparison and support matrix are available in English. The remaining docs — research, design, verification report and release notes — are Chinese only for now.

## Verification status (summary)

Measured on: **MacBookPro16,1 (Intel i9-9880H, T2, x86_64), macOS 26.7.3, Command Line Tools only**.

| Item | Status |
|---|---|
| Compilation (App / Helper / Probe, Release) | Verified |
| 26 unit tests / 5 suites | Verified, all passing |
| Read-only hardware sampling (1164 SMC keys / 50 temperature keys / 2 fans / battery and adapter) | Verified on real hardware |
| Building .app / .zip / .dmg, signing and integrity checks | Verified |
| Universal Intel + Apple silicon bundle (`lipo`, both architectures) | Verified (x86_64 + arm64) |
| Privileged helper install and admin authorisation flow | Verified (install / uninstall / reinstall) |
| Charge-limit write (BCLM) with read-back verification | Verified on real hardware (wrote 80%, read back equal) |
| Forced fan speed and curve control (F0/F1) | Verified on real hardware |
| Pinning each fan **individually** | Verified on real hardware (both fans written independently) |
| Active discharge / sailing mode | Limited by model (ACEN not writable on this machine; the UI says so explicitly) |
| Bilingual Chinese / English UI (all six pages checked) | Verified (screenshot comparison) |
| Menu bar card panel | Compiles; appearance not manually reviewed item by item |
| GitHub reporting / update check via GitHub Releases | Implemented; not tested against the live network |
| OS versions macOS 15 / 26 (one arm64 and one x86_64 job each) | Passed on CI (unit tests + universal build + release assertions) |
| OS versions macOS 13 / 14 | Compile-level only (deployment target 13.0, availability enforced by the compiler); GitHub retired those runners, so no runtime verification |
| Helper install and launch on Apple silicon | Verified on CI (macOS 26 arm64: installed, started via `direct`, signature valid) |
| SMC charging / fan writes on Apple silicon | Not verified (CI runners have no hardware) |
| Real-hardware read/write on older Intel models (with `FS!`) | Not verified (no device) |
| Windows build | Sources and scripts only; not compiled, not verified |

Full per-item results, measurements and reproduction commands: [docs/VERIFICATION.md](docs/VERIFICATION.md).

## Support this project

❤️ **Support this project**

Maintained in the developer's spare time.

Current status:

- The project finally runs. It burned through 23 million tokens, and a few strands of hair staged a voluntary retreat. 😿
- Finished a bucket of instant noodles, plus a sausage and a braised egg, as a reward. 🍜
- The developer is way too excited about everyone's feedback to sleep. 😝

If this software helped you out, consider buying me a bucket of instant noodles — or a coffee.
Bugs don't fix themselves, but instant noodles can. 🤓

- 🌍 **Ko-fi:** coming soon
- 💳 **PayPal:** coming soon
- 🇨🇳 **WeChat Pay / Alipay** (voluntary, any amount): use the button under **About → Support** in the app to show the QR codes

No pressure. Stars, issues, and PRs are also welcome. I'll read them while eating my noodles.

> Donations are entirely voluntary and unlock nothing. Until Ko-fi / PayPal go live, the WeChat / Alipay QR codes are available inside the app.

## Sponsors

Only sponsors who **explicitly agreed to be public** appear here with their chosen nickname; everyone else is listed as “Anonymous”.

| Name | Via | Date |
|---|---|---|
| Anonymous | — | — |

Full list and how to get listed: [SPONSORS.md](SPONSORS.md). The app's “About → Thanks” reads this same file.

## License

[MIT](LICENSE) © 2026 Banlance contributors. References and license notices: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
