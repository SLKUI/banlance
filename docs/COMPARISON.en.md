# Feature comparison: Banlance vs AlDente Pro vs Macs Fan Control Pro

[中文](COMPARISON.md) | **English**

This page is a **factual feature comparison** to help you pick what fits your needs. It does not rank the products and is not a recommendation.
Competitor information comes from their public websites and documentation (researched December 2025); if they change their products, their own sites are authoritative.
AlDente and Macs Fan Control are trademarks of their respective owners. This project is not affiliated with them and uses none of their code, icons or copy.

## One-line positioning

| | Positioning |
|---|---|
| **Banlance** | Open-source desktop tool combining battery health and thermal control, native Swift/SwiftUI, free |
| **AlDente Pro** | Commercial battery-management app known for charge limits, discharge and heat protection (Pro is a paid licence) |
| **Macs Fan Control Pro** | Commercial app known for sensor-driven fan control (Pro is a paid licence; a feature-limited free version exists) |

## Comparison table

Legend: ✅ available ｜ ◐ partial / conditional ｜ ❌ not offered ｜ — not applicable

| Dimension | Banlance | AlDente Pro | Macs Fan Control Pro |
|---|---|---|---|
| Scope | ✅ Battery and fans in one interface | ◐ Battery-focused | ◐ Fan-focused |
| Licensing | ✅ Free, MIT open source, build it yourself and audit it | Paid licence | Paid licence (free version feature-limited) |
| Auditable code | ✅ All source public | ❌ Closed source | ❌ Closed source |
| Tech stack | ✅ Native Swift + SwiftUI, no third-party runtime code | Native | Native |
| Charge limit | ✅ Writable, with read-back verification | ✅ | ❌ |
| Top-up | ✅ | ✅ | ❌ |
| Sailing mode | ✅ | ✅ | ❌ |
| Active discharge to a target | ◐ Depends on whether the model exposes the discharge key; the UI says so plainly when unsupported | ✅ (also model-limited on some machines) | ❌ |
| Pause charging on overheat | ✅ | ✅ | ❌ |
| Battery calibration | ◐ Guided manual calibration (does not automate discharge) | ✅ Automated calibration flow | ❌ |
| Scheduled plans (switch the limit by time window) | ✅ | ✅ | ❌ |
| Resident menu bar panel | ✅ Card panel (level / power flow / limit / fans / temperature) | ✅ Menu bar icon | ✅ Menu bar readouts |
| Temperature-sensor-driven fan curves | ✅ | ❌ | ✅ |
| Pinning **each** fan independently | ✅ Target RPM per fan, read back and verified | ❌ | ◐ Per-fan control available, driven mainly by curves/percentages |
| Model-adaptive modules | ✅ Cooling module hidden on fanless Macs, battery module hidden on battery-less Macs | — | — |
| Chinese / English UI | ✅ Fully bilingual | ◐ English-first | ◐ English-first |
| Built-in update check | ✅ Via GitHub Releases | Built-in | Built-in |
| Where data lives | ✅ Local only (`~/Library/Application Support/Banlance`), never uploaded | Local | Local |
| Optional data reporting | ✅ Off by default, explicit consent required, whitelisted fields, no serial numbers/UDID | None | None |
| Windows support | ◐ Sources and scripts only, not compiled or verified | ❌ | ✅ Officially available |

## Verified on this machine (Intel MacBookPro16,1 / macOS 26.7.3)

- Charge-limit write via `BCLM`: wrote 80%, read back identical.
- Fans: `F0Tg=3800` and `F1Tg=4500` written separately and read back identical (both fans effective independently).
- Model capability probing: `ACEN` is not writable on this machine (`dischargeSupported=false`), so the discharge row is labelled "limited by model" in the UI.

Unverified items (Apple silicon hardware, other Intel models, Windows build) are listed item by item in [VERIFICATION.md](VERIFICATION.md); we make no "works everywhere" claims.

## How to choose (practical advice)

- Only want **charge limits and discharge**, and happy to pay for a mature commercial app: AlDente Pro.
- Only want **fan curves and temperature monitoring**, and need Windows: Macs Fan Control Pro.
- Want **one tool managing both battery and fans**, want to read the source, want it free: Banlance.
- The three are not mutually exclusive — if you install more than one on the same Mac, let only one of them write the SMC so they don't fight.
