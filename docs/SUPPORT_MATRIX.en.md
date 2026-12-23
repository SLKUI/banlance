# Model and OS support matrix

[中文](SUPPORT_MATRIX.md) | **English**

> Note: Banlance's capabilities are **determined by runtime probing**, not hard-coded model whitelists. Only the row measured on this machine is marked "verified";
> every other row describes *expected* behaviour derived from public SMC key facts and the code branches, and can only be upgraded to "verified" after being checked with `banlance-probe` on that hardware.

## 0. Coverage and what "supported" means

"Supported" means three things: **it installs** (any Intel / Apple silicon, macOS 13+), **it runs** (all read-only features work without the helper),
and **capabilities are shown as probed** (anything unwritable is labelled as degraded instead of pretending to succeed). It does **not** mean
"every model can write the SMC" — write capability depends on hardware keys, which no code can promise.

### 0.1 OS versions

**The floor is macOS 13 Ventura; macOS 12 Monterey is not supported.** That is a hard limit: the shell uses `MenuBarExtra`, `Window`,
`openWindow` and `AppIntents`, all requiring 13.0. A 12.0 deployment target was measured to produce 64 compile errors, all in the shell,
zero in the core SMC engine. Supporting 12 would mean rewriting the whole menu-bar shell in AppKit, and Monterey no longer receives
security updates, so the regression risk outweighs the benefit (see FAQ Q21b).

| OS version | How it is verified | Result |
|---|---|---|
| macOS 13 Ventura | Compile-level: built with a 13.0 deployment target, so the compiler enforces every availability rule | Installs and runs; no runtime verification (GitHub's macOS 13 image retired 2025-12) |
| macOS 14 Sonoma | Same as above (image retired 2026-11) | Same |
| macOS 15 Sequoia | CI runtime: unit tests + universal build + release assertions, one arm64 and one x86_64 job | Passed |
| macOS 26 | CI runtime: same, plus a real helper install inside the arm64 job | Passed; helper installed, started via `direct`, signature valid |
| macOS 27 (future) | None | Handled by runtime probing + degradation; ad-hoc signing policy tightening will be adapted to |

### 0.2 Chips

The package is a universal binary — `x86_64` and `arm64` slices ship together; `scripts/check-release.sh` asserts both before any release and blocks publishing if either is missing.

| Chip | How it is verified | Result |
|---|---|---|
| Apple silicon (M1–M4) | CI arm64 runners: build, assertions, helper install and launchd start | Installs, runs, helper starts; SMC writes cannot be verified without hardware |
| Intel T2 | Maintainer's machine, MacBookPro16,1 / macOS 26.7.3: reads, probing, charge-limit write, independent dual-fan writes | Verified (writes confirmed by read-back) |
| Older Intel models (with `FS!`) | Build and signing (CI x86_64) | Installs and runs; the `FS!` read-modify-write branch is unverified on hardware |
| Battery-less (Mac mini / Studio) and fanless models | Build and signing | UI takes the degraded branch; unverified on hardware |

### 0.3 Why not "every model verified on hardware"

That needs a device pool covering M1/M2/M3/M4, every Intel generation and macOS 13–27; a free one-person project does not have one, and
GitHub only offers macOS 15 / 26 public images. The strategy is therefore **runtime probing + explicit degradation + a matrix that keeps
getting filled in**, not a claim that everything is verified everywhere.

### 0.4 Add your machine to the matrix

On any machine (read-only, no admin rights needed):

```sh
sh /Applications/Banlance.app/Contents/Resources/support-report.sh > ~/Desktop/support-report.txt
```

The first block is a table row you can paste straight into this file; the second block holds the facts for troubleshooting.

## 1. Status legend

- **Verified (hardware)**: actually run on this machine in this delivery, with evidence (readings / build / tests / artifacts).
- **Implemented, awaiting hardware verification**: the code branch is complete and unit tests cover the logic, but no such device was available for a real write test.
- **Restricted by the system**: the key exists but the OS refuses writes, or it is missing so precise control is impossible; the UI states the degraded behaviour.
- **Unsupported**: the hardware lacks the capability (no fans, no battery).

## 2. Charging control matrix

| Platform / chip | OS version | Keys probed | Strategy | Status |
|---|---|---|---|---|
| Intel (this machine, MacBookPro16,1, T2) | macOS 26.7.3 | `BCLM` present; `CH0B/CH0C/CHWA/CH0I` absent; `ACEN` present | Set the limit via `BCLM`; without `CH0B`, clamping `BCLM` to the current level acts as stop-charging; restore writes 100 | Reading/probing **verified**; writing **awaiting hardware verification** (no root in that session) |
| Intel with `CH0B/CH0C` | macOS 13–14 | `BCLM` + `CH0B/CH0C` | Limit plus immediate stop-charging | Implemented, awaiting hardware verification |
| Intel | macOS 15+ | `BCLM` may refuse writes | Probe by writing the same value; if refused, label it "system restriction" in the UI and degrade to a read-only notice | Restricted by the system (model-dependent); degradation implemented |
| Apple silicon (M1/M2 etc.) | macOS < 26 | `CH0B/CH0C`; `CHWA` | `CH0B/CH0C` stop charging; `CHWA` persists 80% | Implemented, awaiting hardware verification |
| Apple silicon | macOS 26.0–26.3 | `CH0B/CH0C`, `CHWA` | `CH0B/CH0C` primary, `CHWA` secondary; with only `CHWA`, 80%/100% only | Implemented, awaiting hardware verification |
| Apple silicon | macOS 26.4+ | `CHWA` + `CH0B/CH0C` | Native limit (`CHWA`) combined with stop-charging, read back each time | Implemented, awaiting hardware verification |
| Apple silicon | macOS 27+ | `CHWA` + `CH0B/CH0C` | Combined scheme; keys reserved by the OS degrade to "system restriction" | Implemented, awaiting hardware verification |
| Other Intel Macs | Any | Depends on key presence | Falls back automatically to `BCLM` / `CH0B` / read-only when no key exists | Implemented, awaiting hardware verification |
| Battery-less devices (Mac mini / Studio etc.) | Any | No battery | UI shows "no battery detected" and the charging page is disabled | Implemented, awaiting hardware verification |
| Virtual machines | Any | Usually no SMC keys | Read-only, or a notice that it is unavailable | Implemented, awaiting hardware verification |

## 3. Fan control matrix

| Platform / chip | Keys probed | Write sequence | Status |
|---|---|---|---|
| Intel T2 (this machine, MacBookPro16,1) | No `FS!`, no `Ftst`; `F0Md/F0Tg/F0Ac`, `F1Md/F1Tg/F1Ac` present | `F%dMd=1` → `F%dTg=target`; restore `F%dMd=0` | Reading/probing **verified** (2 fans, `flt` type); writing **awaiting hardware verification** (no root in that session) |
| Older Intel models | `FS!` + `F%dMd` + `F%dTg` | `F%dMd=1` → `F%dTg` → `FS!` read-modify-write setting only this fan's bit; restore clears the bit and `F%dMd=0` | Implemented, awaiting hardware verification |
| Apple silicon (M1/M2, no `Ftst`) | `F%dMd` + `F%dTg` | Same order as T2 | Implemented, awaiting hardware verification |
| Apple silicon (M3/M4, with `Ftst`) | `Ftst` present | Write and read back `Ftst=1` first, then each fan; clear `Ftst` on restore | Implemented, awaiting hardware verification |
| Fanless devices | No `F0Ac/F0Md/F0Tg` | — | Implemented: read-only / controls hidden |
| Fan min/max unreadable | `F%dMn`/`F%dMx` missing | Roll back to system Auto and record `lastError` | Implemented |
| Value types | `F%dTg` is `flt` or `fpe2` | Encode per the actual `keyInfo` type and read back | Implemented (this machine's `flt` verified for reads) |

## 4. Sensors and readouts

| Capability | Source | Status |
|---|---|---|
| Temperature sensor enumeration and reads | SMC temperature keys, `--sensors` | Verified (50 temperature keys on this machine) |
| CPU temperature (large readout and control source) | Prioritised CPU-related keys (here `TC0F/TC0E` etc., around 64–69°C) | Verified |
| GPU temperature | GPU-related temperature keys, falls back when absent | Verified (here it falls back to the CPU value; the UI names the source) |
| Fan RPM / range / target / mode | `F%dAc/Mn/Mx/Tg/Md`, `FS!`, `FNum` | Verified (read-only) |
| Level / charging / adapter / time remaining | IOPS | Verified |
| Health / cycles / design capacity / current capacity | AppleSmartBattery and IOPS | Verified (here: health 83.6%, 406 cycles, 2222/7348 mAh, design 8790 mAh) |
| Battery temperature | AppleSmartBattery `Temperature` (1/100 °C) | Verified (~31°C here) |
| Power flow | Adapter input − battery power ≈ system power | Verified (approximate; labelled in the UI) |
| Power-hungry app ranking | Process CPU-time deltas plus our own power estimate | Verified (our own approximate ranking, not the private `task_info` energy interface) |
| Menu bar / Shortcuts / updates / calibration / scheduled tasks | Implemented in the app | Compiles; interaction not manually verified item by item |

## 5. Minimum OS and hardware

- macOS 13 Ventura or later (deployment target `13.0`), Swift 5 language mode; builds with the Swift 6 toolchain.
- Macs with AppleSMC (Intel or Apple silicon); environments without SMC automatically fall back to read-only or an unavailable notice.
- The app builds for the current architecture; `sh scripts/build_app.sh --universal` produces a universal x86_64 + arm64 binary (requires full Xcode).

## 6. Hardware verification checklist (fill this table in per model)

On the target machine, run:

```sh
# Read-only fact collection (no root required)
.build/release/banlance-probe
.build/release/banlance-probe --charge
# Controlled write self-test (needs an admin password; reads back and restores automatically)
sudo .build/release/banlanced --self-test
```

Compare the key presence reported by `--charge` with this table; if you find new keys or a new OS-version strategy, open an issue with the `banlance-probe --json` output.
