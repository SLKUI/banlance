# Usage

[中文](USAGE.md) | **English**

> The app is bilingual. UI paths below are given in English with the original Chinese label in parentheses, so they can be matched either way.

## 1. Install and first launch

1. Double-click `dist/Banlance-<version>-macOS.dmg` and drag `Banlance.app` into `Applications`.
2. First launch: **right-click Banlance.app → Open → Open**.
   Or from a terminal: `xattr -dr com.apple.quarantine /Applications/Banlance.app`.
3. The main window opens in **read-only mode**: every reading comes straight from the local SMC / IOPS, no permissions needed.
4. To control charging and fans: go to Settings → Privileged Helper（设置 → 特权 Helper）→ "Install and authorise"（安装并授权）, and enter your admin password once.
   The helper is the only process that can write the SMC; once installed, its status shows "online (version / PID)".
5. Privacy: the app collects and uploads nothing. All settings, history and logs stay on this machine.

> Uninstalling and restoring defaults: see [UNINSTALL.md](UNINSTALL.md).

## 2. The six pages

### 2.1 Overview

- Large battery ring with live level vs. limit; the status capsule shows the current charging action and why (charging normally / limit reached / holding inside the sailing band / topping up / paused by overheat protection, etc.).
- Self-drawn power-flow diagram: adapter input = battery power + system power (approximate); shows the adapter model and rated wattage.
- Temperature cards (CPU / GPU / battery), fan RPM, quick actions (Top Up, sailing, fan mode).
- Status strip at the bottom: helper online/offline, whether writes are restricted by the system, emergency full-blast state.

### 2.2 Battery

- **Charge limit**: 50–100% slider in 5% steps; saved and pushed to the helper immediately.
- **Top Up**: charges to 100% with one click, then automatically restores the previous limit (run by the helper state machine).
- **Sailing mode**: stops charging above the limit and resumes once the level drops to "limit − band"; default band 3%. Meant for Macs that stay plugged in.
- **Active discharge**: requires `ACEN/CH0I` support on the model; where unsupported, the app only stops charging and the level falls naturally with system load (the UI says so plainly).
- **Overheat protection**: configurable 30–65°C threshold (default 40°C); charging pauses when battery temperature reaches the threshold and resumes below "threshold − 2°C".
- **Calibration flow**: charge to 100% → rest at full for 1 hour → discharge to 5% → rest at low for 1 hour → charge back to the limit → done; cancellable.
- **Capability probing**: `BCLM`, `CH0B/C`, `CHWA`, `ACEN` (Intel) / `CH0I` (Apple silicon) are each shown as present / missing / not probed, together with an explanation of the charging-control scheme actually in effect; system restrictions are labelled as such.
- **Health history curves**: samples every 5 minutes (can be switched off in Settings) and plots health, level, cycle count and temperature; data is kept locally in `history.jsonl`.
- **Power details**: battery temperature, voltage, current, time remaining, adapter information, power flow.
- **Scheduled tasks**: create / delete schedules; actions include set limit, Top Up, discharge, calibration, fan Quiet / Balanced / Performance / Auto; one-off or weekly repeat (1 = Sunday … 7 = Saturday), accurate to the minute. Tasks live in the helper state and are fired by helper ticks.

### 2.3 Cooling

- **Large CPU / GPU temperatures** with trend curves; the control sensor can be switched (primary / backup).
- **Fan cards**: live RPM, min / max range, target RPM and a percentage bar for each fan.
- **Presets**: Quiet / Balanced / Performance / Custom; "Restore system auto" hands control back with one click.
- **Curve editor**: temperature on the X axis, fan percentage on the Y axis; double-click empty space to add a node, drag to move, select a node to delete it (2–12 nodes, temperatures strictly increasing). You can "Save as new preset", switch presets, and delete custom presets.
- **Full sensor list**: enumerates every SMC temperature key (50 on this machine), shows the current value and highlights the hottest one; any key can be chosen as the control source.
- Safety fallbacks are always active: ≥95°C forces full blast, ≥85°C keeps fans at 70% or more, and a sensor that stops reading falls back to Auto — all of which outrank any custom curve.

### 2.4 Power-hungry apps

- Samples process CPU-time deltas at a fixed interval and ranks them with a self-built relative power model (an approximation of our own, not the private `task_info` energy interface); shows process name, PID and share.
- Meant for spotting abnormal power drain quickly; the numbers are relative estimates and the page says so.

### 2.5 Settings

- **Launch at login**: writes and loads `~/Library/LaunchAgents/com.banlance.app.plist`.
- **Menu bar**: show / hide level, fans and temperature items; `MenuBarExtra` draws a template icon plus a panel (quick Top Up / fan mode / open main window / quit).
- **Refresh interval**: 1–10 seconds (default 2.5 s).
- **Quit behaviour**: default is "restore system defaults on quit (limit 100%, fans auto)"; alternatively "keep current settings after quit (the helper keeps enforcing them)".
- **History sampling**: on / off.
- **Privileged Helper**: install and authorise / reconnect / uninstall and restore defaults; shows version, PID, emergency state and last error.
- **Logs and diagnostics**:
  - Open the log folder `~/Library/Logs/Banlance/app.log`;
  - "Export diagnostics bundle": pick a folder and the app writes `Banlance-diagnostics-<timestamp>.zip` containing `README.md`, `hardware-snapshot.json` (model, battery, fans, temperature sensors, number of SMC keys), `app.log`, `helper.log`, and up to 10 macOS crash reports related to this app (`.ips` / `.crash` / `.diag`, from `~/Library/Logs/DiagnosticReports` and `/Library/Logs/DiagnosticReports`) under `crash/`. It contains **no** author contact details, donation QR codes, serial numbers or user files, and it is never uploaded.

### 2.6 About

- Version, author information and donation codes: **all edited inside the app** (name, multi-line contact details, donation blurb, donation QR image), stored locally in `author.json` / `author-qr.png`. No personal information is hard-coded.
- **Check for updates**: no feed is configured by default, so it shows "no update source configured"; point it at a JSON feed through `Info.plist`'s `BanlanceUpdateFeed` or `defaults write com.banlance.app BanlanceUpdateFeed <url>` (fields: `version`, `notes`, `url`, `sha256`, `minOS`). A download is checked against SHA-256, unpacked and run through `codesign --verify --deep --strict`; only a passing build is offered for install.
- **Help**: built-in feature guide and FAQ lookup.
- **Open source and licences**: `LICENSE` and `THIRD_PARTY_NOTICES.md` are displayed in-app.

### 2.7 Lid close and sleep (system-restricted, stated plainly)

- When the lid is closed or the machine sleeps idle, macOS firmware takes over power and fan control. This app **does not prevent lid-close sleep** and offers no "keep charging / keep fans running with the lid closed" switch.
- What is implemented: the helper detects a tick-time jump (> 7.5 s, i.e. waking from sleep or a system stall) and then reopens the SMC, refreshes the sensor catalogue and replays the current policy; the app also refreshes readings immediately after wake.
- Limitation: whether the charge limit survives sleep depends on model firmware and OS version (some models resume charging during sleep). After wake, the actual state is whatever the helper re-probes and reads back. If you need charging to stay strictly off during sleep, rely on the system's "Optimised Battery Charging" or lower the limit manually before sleeping.
- This is a system limitation, not a missing feature; neither the UI nor the docs overpromise here.

### 2.8 Menu bar and Shortcuts

- The menu bar icon stays resident; clicking it opens a panel with level / limit, temperatures, fan RPM and quick actions.
- Shortcuts (App Intents): `Set charge limit` (parameter: 50–100), `Top Up`, `Set fan mode` (auto / quiet / balanced / performance / custom). Search for "Banlance" in the Shortcuts app, or bind them to the menu bar, Spotlight or automations.

## 3. Common scenarios

| Scenario | What to do |
|---|---|
| Desk setup, plugged in all day, protect the battery | Set the limit to 80%, enable sailing and overheat protection, leave quit behaviour at the default |
| Full charge before heading out | Click "Top Up"; it returns to the previous limit when done |
| Heavy render, worried about heat | Switch the cooling page to Performance or a custom curve; ≥95°C forces full blast anyway |
| Quiet at night | Pick Quiet or a custom low-RPM curve; note the 70% floor at ≥85°C still applies |
| Just want to watch readings | Don't install the helper — every read-only feature works without it |
| Keep settings running in the background | Settings → quit behaviour → "keep current settings after quit (the helper keeps enforcing them)" |

## 4. Command-line tools

```sh
# Read-only hardware self-check (no root required)
.build/release/banlance-probe             # full report
.build/release/banlance-probe --json      # JSON
.build/release/banlance-probe --charge    # presence of charging keys
.build/release/banlance-probe --fans      # fans
.build/release/banlance-probe --sensors   # temperature sensors
.build/release/banlance-probe --keys      # enumerate every SMC key (~1164 entries)

# Helper write self-test (needs admin; reads back, restores original values, prints JSON)
sudo .build/release/banlanced --self-test
```

`--self-test` runs in order: write `BCLM` 80 → read back → restore the original value → read back; set fan 0 target to 70% → wait 7 seconds and read actual RPM → restore `F0Md=0`; prints `{"results":[…],"allPass":true|false}` and reflects the result in its exit code.

> `banlance-probe` prints its report in Chinese.
