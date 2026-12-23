# FAQ and system limitations

[中文](FAQ.md) | **English**

## Installation and permissions

**Q1: Why does the first launch say "cannot verify the developer" or "app is damaged"?**
If the system blocks the first launch, **right-click → Open** in Finder, or run
`xattr -dr com.apple.quarantine /Applications/Banlance.app`. When downloading the DMG, verify the SHA-256 published on the release page.
The "damaged" message only appears when the browser has flagged the file (quarantine attribute) or the download is incomplete — check the hash first, then use the command above.

**Q2: Why does writing the SMC need a privileged helper? Is it safe?**
macOS does not allow ordinary processes to write AppleSMC. The helper runs as a root LaunchDaemon and is the only writer; it accepts 17 whitelisted commands,
range-checks every parameter, requires a random token (readable only by the admin group), reads back every write and rolls back on failure. The app itself never touches the hardware directly.
All source is public and auditable; without the helper the app is a pure read-only monitoring tool.

**Q2b: On Apple silicon the helper won't install, or stays offline after installing. What now?**
Up to v3.0.4 the install script ran `codesign --remove-signature` so that launchd on macOS 26 would accept the helper. That is harmless on Intel,
but the Apple silicon kernel requires every executable to carry a valid signature; once the signature is stripped the helper is killed the moment it starts,
which shows up as "installed but always offline" or "not ready within 15 seconds".
From v3.0.5 the script branches by architecture: on Apple silicon it only repairs the signature and never removes it, and it adds a `/bin/sh` launcher
so launchd validates a platform-signed binary while the helper still execs with its own signature intact. It also checks for an arm64 slice, so an Intel-only
installer now fails with a clear message instead of failing silently.
If it still won't install, run `sh scripts/diagnose-helper.sh` (read-only, no admin needed) and paste the output into an issue.

**Q2c: Why not buy an Apple Developer account and notarise the app?**
The project is free and earns nothing, so it does not join the $99/year developer programme. The cost is two things: the first launch needs
**right-click → Open** in Finder, and the helper can only be ad-hoc signed. That is also exactly why v3.0.4 broke on Apple silicon.
Two free defences cover it now: the installer branches by architecture (never strips the signature on Apple silicon), and CI runs the release
assertions on an Apple silicon runner (architecture slices, signature validity, bundled script version, version consistency — see `BUILD.md` section 7).
If "double-click and it opens, no right-click" ever becomes necessary, that is the point to consider Developer ID + notarisation + `SMAppService`.

**Q3: Does installing the helper store my password?**
No. The script uses the system's `osascript … with administrator privileges` prompt, so the password is handled only by macOS.
After installation the helper stays resident until you uninstall it from Settings or run the uninstall script manually.

**Q4: Why were my settings reverted after quitting?**
Restoring system defaults on quit (limit 100%, fans auto) is the default and is a safety design. If you want settings to survive quitting,
go to Settings → quit behaviour and choose "keep current settings after quit (the helper keeps enforcing them)". Either way, settings revert to defaults after a reboot.

**Q5: I enabled "keep settings" — what happens if the app crashes?**
With `keepOnQuit=true` the helper stops depending on the app's heartbeat and keeps enforcing the policy from its own state file; but a newly started helper (e.g. after a reboot)
does not inherit unknown write state and restores defaults. Without "keep settings", a 45-second heartbeat timeout makes the watchdog restore defaults.

## Charging

**Q6: With the limit at 80%, why does the level oscillate around 80% (say 78%–80%)?**
That is intentional: charging stops at the limit while the adapter keeps supplying power, and charging resumes once the level drops to "limit − sailing band (default 3%)".
You can turn sailing mode off or shrink the band on the battery page. This reduces time spent sitting at full charge when plugged in for long periods.

**Q7: Why does my Intel Mac show "system restricted" after I set a limit?**
Some macOS 15+ builds refuse writes to `BCLM`. The helper reads back on every startup probe and every policy write, and when the system rejects it,
it marks that capability "restricted by the system (degraded to read-only notice)" instead of retrying or pretending success. This is system behaviour, not an app fault.

**Q8: Why is active discharge unavailable, or why does it only stop charging?**
Active discharge requires the model to expose `ACEN` (Intel) or `CH0I` (Apple silicon). Most models lack it or cannot safely cut adapter input;
in that case the app only stops charging, lets the level fall naturally with system load, and explains why in the UI.

**Q9: Does Top Up change my limit?**
No. Top Up is a temporary state: it allows charging to 100% and then restores the previous limit automatically. The "topping up" state is visible on the page and in the menu bar, and can be cancelled.

**Q10: Which temperature does overheat protection use, and how does it recover?**
Battery temperature. Charging pauses at or above the threshold (30–65°C, default 40°C) and resumes below "threshold − 2°C", with 2°C of hysteresis to avoid chatter.
Overheat protection does not override the higher safety red line of "fans to 100% at 95°C".

**Q11: Why does Apple silicon only offer 80% / 100%?**
On OS versions where only `CHWA` is available, the native limit accepts just 80 or 100; a precise 50–100 limit depends on the `CH0B/CH0C` stop-charging key pair.
At startup the helper picks a scheme based on OS version and key presence, and shows the one in effect under "Capability probing" on the battery page.

## Cooling

**Q12: Why doesn't fan RPM immediately match the value I set?**
`F%dTg` is a target RPM; firmware ramps towards it according to thermal control and slope, usually within seconds. The helper recomputes every 2.5 seconds and only writes when the target changes.
If nothing has moved at all after 10 seconds, check "last error" in the helper status on the settings page.

**Q13: Why is my custom curve ignored?**
Safety fallbacks outrank any curve: ≥95°C forces 100% unconditionally; ≥85°C keeps at least 70%; a control sensor that stops reading falls back to system Auto immediately.
On top of that, the final percentage is recomputed every tick and clamped to `[minRPM, maxRPM]`.

**Q14: My T2 Mac has no `FS!` key — can fans still be controlled?**
Yes. On this machine (MacBookPro16,1) there is no `FS!` and no `Ftst`; T2 takes control directly through `F0Md/F0Tg`, and restoring writes `F0Md=0`.
The `FS!` read-modify-write branch only runs when the key exists.

**Q15: What is `Ftst` on M3/M4?**
Some Apple silicon models require writing `Ftst=1` to unlock manual fan control. The helper writes it only when the key exists, reads it back, and clears it to 0 when restoring auto.
This machine has no such key, so that branch has not been verified on real hardware.

**Q16: Does the custom curve apply to "all fans" or per fan?**
The curve maps temperature → percentage, and each fan converts it separately: `min + (max − min) × percentage`, rounded to 10 RPM and clamped to that fan's range.

**Q15b: Do the charge limit and fan policy still hold with the lid closed or asleep?**
Lid-close/sleep is handed to the firmware; the app neither prevents sleep nor offers a "keep alive with the lid closed" switch. What is implemented is detecting the time jump after wake, reopening the SMC and replaying the current policy; whether the limit holds during sleep depends on model firmware and OS version (charging may resume). This is a system limitation and the app does not overpromise.

## Features and limitations

**Q17: Is the power-hungry app ranking exact energy usage?**
No. It is our own approximation: sampled process CPU-time deltas plus a self-built model, intended to surface abnormal drain, not equivalent to the system's "Energy Impact".
The UI labels it as an estimate.

**Q18: Why does the update check say "no update source configured"?**
The project currently publishes no update feed, so the app says exactly that rather than pretending to be up to date. How to configure one: see `USAGE.md` section 2.6.
Once configured, downloads are checked against SHA-256 and the code signature and rejected if either fails.

**Q19: Have Shortcuts, the menu bar, calibration and scheduled tasks been verified?**
The code compiles and the policy logic is covered by unit tests; but menu bar interaction, Shortcuts invocation, the full calibration flow and actual firing of scheduled tasks
have **not** been manually verified item by item in this delivery (see `VERIFICATION.md`). Scheduled tasks are deduplicated and fired by the helper during ticks;
for troubleshooting see `helper.log`.

**Q20: Is the Windows build usable?**
Only sources and build/packaging scripts are provided. **This machine cannot compile or run Windows**, so it is unverified. See `BUILD.md` section 6 and `windows/README.md`.

**Q21: Which Macs and OS versions are supported?**
**macOS 13 Ventura and later** (including 26). The download is a universal binary — one dmg carries both `x86_64` and `arm64`, so Apple silicon (M1–M4) and Intel (T2 and older models) all install and run. Capability differences are decided by runtime probing; per-model status is in `SUPPORT_MATRIX.md`.

**Q21b: Is macOS 12 Monterey supported?**
No, and that is a hard limit rather than an untested area. The menu-bar and window shell relies on `MenuBarExtra`, `Window`, `openWindow` and `AppIntents`, all of which require macOS 13.0; building with a 12.0 deployment target produces 64 compile errors, all in the shell, with zero in the core SMC engine. Supporting 12 would mean rewriting the whole shell in AppKit, and Monterey no longer receives security updates, so the trade-off is not worth the regression risk.

**Q22: Does the diagnostics bundle upload anything? Is it private?**
Nothing is uploaded. You choose where to save it; it contains a hardware snapshot, the app log and the helper log, and explicitly excludes author contact details, donation codes and serial numbers.

## Troubleshooting quick reference

| Symptom | What to check |
|---|---|
| Settings shows the helper offline | Check `/Library/Application Support/Banlance/helper.log`; `sudo launchctl print system/com.banlance.helper`; reinstall the helper |
| A write reports "read-back mismatch / system restricted" | Check "last error" in Settings and `banlance-probe --charge`; the OS build may be overriding that key |
| Fan writes fail and fans revert to auto | That is the rollback fallback; check the helper log for `F%dTg` / `FS!` / `Ftst` errors |
| Temperature readings are missing | Switch the control sensor on the cooling page; the helper falls back to system auto and logs the error |
| Want to confirm nothing is left behind | Run `banlance-probe --charge --fans`, or reboot |

## When reporting an issue, please include

1. the output of `banlance-probe --json` (read-only, no serial numbers);
2. the zip produced by "Export diagnostics bundle" in the app;
3. model, chip, exact macOS version and reproduction steps.
