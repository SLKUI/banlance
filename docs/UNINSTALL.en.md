# Uninstall and restore system defaults

[中文](UNINSTALL.md) | **English**

Every uninstall path **restores hardware defaults first**: fans back to system auto, charge limit back to 100%, stop-charging keys cleared, adapter input restored.

## 1. Restore defaults without uninstalling

- In the app: click "Restore system auto" on the overview or cooling page (calls `restoreAll`, which restores fan auto and a 100% limit), or drag the limit back to 100% on the battery page.
- Quit the app: the default behaviour is "restore system defaults on quit", executed the moment you quit as long as the helper is online.
- If you enabled "keep current settings after quit": switch it back in Settings first, or uninstall the helper (see below).

## 2. Uninstall the helper (keep the app)

- In the app: Settings → Privileged Helper → "Uninstall helper and restore defaults", then enter your admin password.
- Terminal (equivalent):

```sh
sudo /bin/sh /Applications/Banlance.app/Contents/Resources/uninstall-helper.sh
```

Script order:

1. Read `/Library/Application Support/Banlance/token` and send `restoreAll` to `/var/run/banlance.sock`;
2. `launchctl bootout system/com.banlance.helper`; on SIGTERM the helper restores defaults once more and exits;
3. Delete `/Library/LaunchDaemons/com.banlance.helper.plist`, `/Library/PrivilegedHelperTools/com.banlance.helper`, `/var/run/banlance.sock`, `/var/run/banlance.lock` and `/Library/Application Support/Banlance/`.

## 3. Full uninstall

1. Uninstall the helper first (previous section) — otherwise the LaunchDaemon keeps running.
2. Quit Banlance; if launch-at-login was enabled, turn it off in Settings → Launch at login, or delete
   `~/Library/LaunchAgents/com.banlance.app.plist` and run `launchctl bootout gui/$(id -u)/com.banlance.app`.
3. Move `/Applications/Banlance.app` to the Trash.
4. Optional: delete local data and logs (**this loses author information, donation codes, custom presets and history curves**):

```sh
rm -rf "$HOME/Library/Application Support/Banlance" "$HOME/Library/Logs/Banlance"
defaults delete com.banlance.app 2>/dev/null || true
```

## 4. Fallback situations

| Situation | Result |
|---|---|
| App quits normally (default settings) | System defaults restored immediately |
| App crashes / is force-quit | 45-second helper heartbeat timeout → watchdog restores system defaults |
| Helper receives SIGTERM / SIGINT / SIGHUP | Restores system defaults, then exits |
| Helper starts again (after a reboot) | Restores defaults on start unless "keep settings after quit" was explicitly chosen and the state is "keep" |
| Helper uninstalled | `restoreAll` first, then files are removed |
| Settings rejected by the system or a write fails | That control rolls back to the system default; UI and logs explain why |

## 5. Verify manually that defaults are back

```sh
.build/release/banlance-probe --battery    # charging should resume on AC; no leftover limit
.build/release/banlance-probe --charge     # BCLM should be 100 (or the factory value), CH0B/CH0C/CHWA at 0
.build/release/banlance-probe --fans       # target RPM follows the system, F%dMd=0
```

Note: on some models `F%dMd` can still read back 1 under system auto control; judge by whether the actual RPM follows system load,
or simply reboot to confirm the firmware is back to defaults.
