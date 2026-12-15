<p align="center">
  <img src="images/Sorles.png" alt="Sorles" width="96" />
</p>

<h1 align="center">Sorles</h1>

<p align="center">
  An open-source, 100% read-only memory external macro for Roblox <b>Fisch</b> — featuring <b>Auto Terminus (Beta)</b>, <b>Hunt &amp; Boss Quirks</b>, <b>Adaptive Rod Tracking</b>, and a dark Material 3 UI.
</p>

<p align="center">
  <a href="https://github.com/fuyumura2ono/sorles/releases/tag/v0.2.64-beta.1"><img src="https://img.shields.io/badge/release-v0.2.64--beta.1-F2B8C6?style=flat-square" alt="Release" /></a>
  <a href="https://www.autohotkey.com/"><img src="https://img.shields.io/badge/AutoHotkey-v2%20(64--bit)-3DDFA0?style=flat-square" alt="AutoHotkey v2" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-AGPL--3.0--only-7C6F9C?style=flat-square" alt="License" /></a>
  <a href="https://discord.gg/Ja5sH97tuK"><img src="https://img.shields.io/badge/Discord-Join%20Server-5865F2?style=flat-square&logo=discord&logoColor=white" alt="Discord" /></a>
</p>

<p align="center">
  <a href="#features">Features</a> ·
  <a href="#auto-terminus-beta-status">Terminus Status</a> ·
  <a href="#quick-start">Quick Start</a> ·
  <a href="#project-structure">Project Structure</a> ·
  <a href="#license--copyright">License</a>
</p>

---

## Features

### Auto Terminus Runner (Beta)
- Hands-free **Terminus Challenge** loop (`shared/TerminusAuto.ahk`) — auto-equips and uses Terminus from hotbar or inventory, retries cleanly after losses, and supports `--autostart-terminus` CLI launch.
- Built-in depth-8 boss UI logger (`rod-data/terminus_deep_ui.log`) and per-catch JSON telemetry (`shared/RodRecorder.ahk`).

### Hunt & Boss Quirks (Unified Dodge & Meter Engine)
- **Live Hazard Auto-Dodge (`shared/BossDodge.ahk`):** Escape-sprint clearing for lasers, wyverns, whirlpools, `Helios Sunray` (`Spotlight` / `SunRay` / `ScorchMark`), `Kerauno Wyrm` lightning telegraphs, and boss projectiles.
- **Boss Meter & Mechanic Handling (`shared/Fish.ahk`):**
  - **Bloop Fish:** Break-meter recharge dipping with `CRIT` safety margin.
  - **Profane Leviathan:** Velocity anti-aliasing, post-Whip acceleration cap, and soft wall-pin landing.
  - **Ancient Kraken:** Symmetric left/right Fling recovery and dynamic wall-pin unstick.
  - **Veiled Charybdis:** Danger-meter dipping and progress-gated whirlpool dodging.

### Fishing & Rod Automation
- **Auto-Adapt Rod Controller (`shared/AdaptiveRod.ahk`):** Dynamically scales tracking from each rod's bar width, fish speed, and live acceleration.
- **Black Fairy Macro (`shared/BlackFairy.ahk`):** Pure-memory Shift timing minigame automation for all skins, tuned for both high-FPS and low-FPS PCs.
- **Halibut Harpoon, Harpoon Auto-Pull & Spear Auto-Stab (`shared/HarpoonSpear.ahk`):** Harpoon warning tracking, `PULL!` buttons (Standard & Crystal Crasher 2-click mode), and Spear Fishing clicks.
- **Altar Enchant (`shared/AltarEnchant.ahk`):** Auto-equips highest-stacked Enchant Relics at Keepers Altar and stops automatically at max power.
- **Multi-Totem (`shared/Totem.ahk`):** Supports all hotbar totems (`Totem 1` + optional `Totem 2`) in `On Expire` or `Interval` mode.

### UI & Reliability
- **Material 3 UI (`ui/Gui.ahk`, `ui/Components/Material.ahk`):** Dark cards, toggle switches, live status pill, progress bar, catch-rate tiles, custom color picker, opacity, Always on Top, and multiple themes (`Material Dark`, `Material Rose`, `Material Mint`, `Catppuccin`, `Tokyo Night`, `OLED Black`).
- **Async Non-Blocking Telemetry (`shared/Telemetry.ahk`):** Heartbeats run asynchronously and defer during active catches (zero 5-minute freezes).
- **Safe Offsets:** App auto-overwrite is disabled so upstream releases won't wipe Sorles, while Roblox memory offsets still update automatically.

---

## Auto Terminus (Beta) Status

| Stages | Bosses | Status |
| :--- | :--- | :--- |
| **1 – 6** | Frostwyrm → Ancient Goldwraith | Verified |
| **7** | Bloop Fish | Verified (Break-meter dip) |
| **8 – 11** | Wyvern → Awakened Omnithal | Verified |
| **12** | Profane Leviathan | Verified (Whip anti-aliasing + wall pin) |
| **13 – 16** | Colossus Reef Titan, Ancient Kraken, Skeletal Leviathan, Ancestral Abaia | Verified (Kraken Fling recovery) |
| **17** | Veiled Charybdis | Verified (Danger-meter dip + whirlpool gate) |
| **18 – 19** | Photic Terrosunder, Tidecrasher Archon | Verified |
| **20 – 21** | Helios Sunray, Kerauno Wyrm | Verified (Escape-sprint + lightning telegraph) |
| **22 – 25** | Legionnaire Lamprey, Styx Angler, Skolopendra, Olympian Devil | Active Beta |

---

## Quick Start

1. Install **[AutoHotkey v2 (64-bit)](https://www.autohotkey.com/)**.
2. Download **`Sorles-v0.2.64-beta.1.zip`** from [Releases](https://github.com/fuyumura2ono/sorles/releases) and **extract** it into a folder (do not run from inside the zip).
3. Launch **`Main.ahk`**.
4. Default hotkeys: **`F1`** Start / Stop · **`F3`** Fix Roblox / Reload Offsets · **`F4`** Reload Macro.

Need help or want updates? Join the **[Sorles Discord](https://discord.gg/Ja5sH97tuK)**.

---

## Project Structure

```text
sorles/
├── Main.ahk                  # Entry point, lifecycle & --autostart-terminus CLI
├── version.txt               # Current release version
├── images/
│   └── Sorles.png            # Sorles app & tray icon
├── settings/
│   └── offsets.json          # Fallback Roblox memory offsets
├── shared/
│   ├── Fish.ahk              # Core fishing loop, bar physics & boss quirks
│   ├── BossDodge.ahk         # Live boss hazard detection & escape-sprint dodging
│   ├── TerminusAuto.ahk      # Auto Terminus Runner & depth-8 UI logger
│   ├── AdaptiveRod.ahk       # Per-rod adaptive tracking & learning
│   ├── RodRecorder.ahk       # Per-catch JSON telemetry recorder
│   ├── BlackFairy.ahk        # Black Fairy Shift minigame automation
│   ├── HarpoonSpear.ahk      # Harpoon Auto-Pull & Spear Auto-Stab
│   ├── AltarEnchant.ahk      # Keepers Altar auto-enchant
│   ├── Totem.ahk             # Multi-Totem automation
│   ├── Appraise.ahk          # Auto Appraise
│   ├── Memory.ahk / Read.ahk # Strictly read-only (PROCESS_VM_READ) memory readers
│   ├── OffsetsRemote.ahk     # Automatic Roblox build offset fetcher
│   ├── Settings.ahk          # Profile & config persistence
│   ├── Telemetry.ahk         # Non-blocking async telemetry
│   └── Webhook.ahk           # Discord webhook catch summaries
├── ui/
│   ├── Gui.ahk               # Main tabbed GUI (Home, Appraise, More, Settings, Changes, Credits)
│   ├── Components/           # Material 3 cards, switches, header, progress bar, buttons
│   └── Dialogs/              # Advanced Settings, Configs, Mutation & Update dialogs
└── library/                  # Third-party AHK v2 libraries (JSON, WinHttpRequest, DiscordBuilder)
```

---

## License & Copyright

**Sorles** is a modified fork of **[OpenMacro XTernal](https://github.com/termx3/OpenMacro-XTernal)** (by [@anorexc](https://github.com/anorexc) and [@Invermatic1](https://github.com/Invermatic1)).

- Upstream Copyright © 2026 (`@anorexc`).
- Modifications and new modules by `feedyjk`.

Licensed under the **GNU Affero General Public License, version 3.0 only (AGPL-3.0-only)** — see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE).

- **You may** use, study, modify, and redistribute it, **provided** your version is also released under AGPL-3.0 with complete corresponding source.
- **You may NOT** incorporate this code into closed-source or proprietary software, or strip copyright, license, or attribution notices.
- Third-party libraries under `library/` retain their respective licenses.
