import Foundation

struct HelpSection: Identifiable {
    let id = UUID()
    let titleZh: String
    let titleEn: String
    let icon: String
    let bodyZh: String
    let bodyEn: String

    var title: String { L10n.isEnglish ? titleEn : titleZh }
    var body: String { L10n.isEnglish ? bodyEn : bodyZh }
}

enum HelpContent {
    static let sections: [HelpSection] = [
        HelpSection(
            titleZh: "使用说明",
            titleEn: "How to use",
            icon: "book.fill",
            bodyZh: """
1. 首次使用：打开 App → 右上角「安装 Helper」→ 输入管理员密码。Helper 是唯一能写 SMC 的进程，主 App 只读。
2. 总览页拖动「充电上限」滑杆（50–100%），松手即写入并回读校验。长期插电建议 80%。
3. 电池页可开启：临时充满（完成后自动恢复上限）、自动放电、航行模式（±3% 区间不充不放）、过热保护（电池温度达到阈值暂停充电，降 2°C 恢复）。
4. 电池页底部可新建定时任务：到点设置上限 / 临时充满 / 放电 / 校准 / 切换风扇档位。
5. 散热页选择 安静 / 均衡 / 性能 或编辑自定义曲线。Helper 每 2.5 秒读取温度 → 计算目标转速 → 写 SMC 并回读。可把调速依据换成任意温度传感器。
6. 任一页点击「恢复系统自动」或在散热页点「一键恢复系统自动」：风扇交还 macOS，充电上限回到 100%。
""",
            bodyEn: """
1. First run: open the app → click "Install Helper" in the top-right corner → enter your admin password. The Helper is the only process that writes to SMC; the app itself stays read-only.
2. On Overview, drag the "Charge limit" slider (50–100%). Release to write the value; the Helper reads it back to verify. 80% is a good default for a MacBook that lives on the charger.
3. On Battery you can turn on: Top Up (auto-restores the limit when done), Auto discharge, Sailing mode (no charge or discharge inside a ±3% band), and Overheat protection (pauses charging at your threshold and resumes 2°C lower).
4. Schedules live at the bottom of Battery: set a limit, top up, discharge, calibrate, or switch fan preset at a given time.
5. On Cooling, pick Quiet / Balanced / Performance or edit your own curve. Every 2.5 s the Helper reads temperatures → computes target RPM → writes SMC and verifies. You can base the curve on any temperature sensor.
6. Click "Restore auto" on any page (or "Restore system automatic" on Cooling): fans go back to macOS and the charge limit returns to 100%.
"""
        ),
        HelpSection(
            titleZh: "常见问题",
            titleEn: "FAQ",
            icon: "questionmark.circle.fill",
            bodyZh: """
Q：为什么显示「只读模式」？
A：尚未安装 Helper，或 Helper 未运行。只读模式下所有读数都是真实的，但不会写入硬件。

Q：为什么充电上限显示「受系统限制」？
A：部分 macOS 版本（尤其 15 及以上）会拒绝未授权的 BCLM/CH0B 写入。Helper 的等值写入探测会回读校验，写不进就明确降级为受限，不会假装生效。

Q：设置了 80%，电量为什么在 76–80% 之间波动？
A：这是正常的滞回/航行行为：低于 80% 停止充电后由系统负载自然回落，到区间下沿才恢复充电，避免频繁微充。

Q：风扇没有变化？
A：先确认设备有风扇且 SMC 暴露 F%dMd/F%dTg。Apple 芯片 M3/M4 需要 Ftst 解锁，Helper 会自动尝试；写入失败会回滚系统自动并给出原因。

Q：退出 App 后设置还在吗？
A：默认不在：退出即恢复充电上限 100% 与风扇自动。可在「设置 → 退出应用时」开启「退出 App 时保持当前设置」。

Q：温度/风扇显示「未读到」？
A：说明该机型没有对应 SMC 键或传感器暂时不可用。程序不会编造数据。
""",
            bodyEn: """
Q: Why does it say "Read-only mode"?
A: The Helper is not installed or not running. Every reading is still real; nothing is written to hardware.

Q: Why is the charge limit marked "Limited by macOS"?
A: Some macOS versions (15 and later in particular) reject unauthorized BCLM/CH0B writes. The Helper probes with a same-value write and reads back; if the write does not stick, the feature is honestly downgraded instead of pretending to work.

Q: I set 80%, but the battery floats between 76–80%.
A: That is expected hysteresis/sailing behaviour: charging stops at the limit, the level sags under system load, and charging resumes at the lower edge to avoid constant micro-charging.

Q: The fans do not change.
A: First check that the machine has fans and that SMC exposes F%dMd / F%dTg. Apple silicon M3/M4 need the Ftst unlock, which the Helper tries automatically; a failed write rolls back to system auto and reports the reason.

Q: Do my settings survive quitting the app?
A: Not by default: quitting restores a 100% limit and automatic fans. Enable "Keep settings when the app quits" under Settings → On quit.

Q: Temperatures or fan speeds show "not readable".
A: This model has no such SMC key, or the sensor is temporarily unavailable. The app never fabricates numbers.
"""
        ),
        HelpSection(
            titleZh: "机型支持表",
            titleEn: "Model support",
            icon: "laptopcomputer",
            bodyZh: """
已验证（真机）：
· MacBookPro16,1（Intel i9-9880H + T2，macOS 26.7.3，x86_64）——只读读数、风扇键存在性、BCLM/ACEN 键探测已验证；写入类控制需管理员授权后由 Helper 自检（--self-test）。

按架构的预期支持（未在本机验证，运行时逐项探测、按能力降级）：
· Intel 无 T2 机型：BCLM + CH0B/CH0C + FS! 掩码，预期完整支持。
· Intel T2 机型：F%dMd/F%dTg 强制风扇；充电走 BCLM（无 CH0B 时机内用 BCLM 压到当前电量实现停充）。
· Apple 芯片（M1–M5）：
  - 充电：macOS <15 走 CH0B/CH0C；26.4+ 优先 CHWA 原生上限；macOS 27+ 组合方案（CHWA + CH0B/CH0C）。若系统保留键导致写入被拒 → 显示「受系统限制」。
  - 风扇：F%dMd + F%dTg；M3/M4 等需 Ftst 解锁；M5 若模式键不同将探测失败并回退自动。
· 无风扇机型（MacBook Air 等）：散热页仅显示温度传感器与「未读到风扇」，不提供假控制。
· Windows：见 windows/ 目录与 README 中的支持矩阵（本机无法实测，标注未验证）。
""",
            bodyEn: """
Verified on real hardware:
· MacBookPro16,1 (Intel i9-9880H + T2, macOS 26.7.3, x86_64) — read-only readings, fan key presence, and BCLM/ACEN probing are verified; write paths are exercised by the Helper self-test after admin authorization.

Expected support by architecture (not verified on this machine; every capability is probed at runtime and degraded honestly):
· Intel without T2: BCLM + CH0B/CH0C + FS! mask — expected full support.
· Intel with T2: F%dMd/F%dTg for fans; charging via BCLM (without CH0B the Helper pins BCLM to the current level to stop charging).
· Apple silicon (M1–M5):
  - Charging: CH0B/CH0C below macOS 15; CHWA native limit preferred on 26.4+; combined CHWA + CH0B/CH0C on macOS 27+. If the system reserves the keys and rejects writes → shown as "Limited by macOS".
  - Fans: F%dMd + F%dTg; M3/M4 and similar need the Ftst unlock; if an M5 uses different mode keys the probe fails and falls back to auto.
· Fanless models (MacBook Air and others): Cooling shows temperature sensors only and an explicit "no readable fan" note — no fake controls.
· Windows: see the windows/ folder and the support matrix in README (cannot be tested here, marked unverified).
"""
        ),
        HelpSection(
            titleZh: "卸载与恢复默认",
            titleEn: "Uninstall & restore defaults",
            icon: "trash.fill",
            bodyZh: """
恢复正常状态：
· 设置页点击「卸载 Helper 并恢复默认」：会先恢复风扇自动与充电上限 100%，再删除 Helper。
· 或直接退出 App（默认退出即恢复）。即使崩溃，Helper 启动与看门狗也会恢复默认。

手动卸载：
1. 在 App「设置 → 特权 Helper」点「卸载 Helper 并恢复默认」。
2. 如已删除 App，可在终端执行：
   sudo launchctl bootout system/com.banlance.helper 2>/dev/null
   sudo rm -f /Library/LaunchDaemons/com.banlance.helper.plist /Library/PrivilegedHelperTools/com.banlance.helper /var/run/banlance.sock /var/run/banlance.lock
   sudo rm -rf "/Library/Application Support/Banlance"
3. 用户数据位于 ~/Library/Application Support/Banlance 与 ~/Library/Logs/Banlance，可按需删除。
""",
            bodyEn: """
Back to a clean state:
· Click "Uninstall Helper and restore defaults" in Settings: fans go back to auto and the limit to 100% first, then the Helper is removed.
· Or simply quit the app (restore-on-quit is the default). Even after a crash, the Helper startup path and watchdog restore defaults.

Manual removal:
1. In the app: Settings → Privileged Helper → "Uninstall Helper and restore defaults".
2. If the app is already deleted, run in Terminal:
   sudo launchctl bootout system/com.banlance.helper 2>/dev/null
   sudo rm -f /Library/LaunchDaemons/com.banlance.helper.plist /Library/PrivilegedHelperTools/com.banlance.helper /var/run/banlance.sock /var/run/banlance.lock
   sudo rm -rf "/Library/Application Support/Banlance"
3. User data lives in ~/Library/Application Support/Banlance and ~/Library/Logs/Banlance; delete as you see fit.
"""
        ),
    ]
}
