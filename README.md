<p align="center">
  <img src="images/Sorles.png" alt="Sorles" width="96" />
</p>

<h1 align="center">Sorles</h1>

<p align="center">
  A sleek, open-source external macro for Roblox <b>Fisch</b> — 100% read-only memory based, featuring <b>Auto Terminus (Beta)</b>, <b>Hunt &amp; Boss Quirks</b>, <b>Adaptive Rod Tracking</b>, and a dark Material 3 UI.
</p>

<p align="center">
  Forked from <a href="https://github.com/termx3/OpenMacro-XTernal">OpenMacro XTernal</a> (by <a href="https://github.com/anorexc">@anorexc</a> &amp; <a href="https://github.com/Invermatic1">@Invermatic1</a>) · <a href="https://discord.gg/Ja5sH97tuK">Join Discord</a>
</p>

---

## Features

- **Auto Terminus Runner (Beta)** (*More Features* tab)
  - Hands-free Terminus Challenge runner: automatically equips & uses Terminus from your hotbar or inventory, retries cleanly after losses, and logs depth-8 boss UI telemetry (`rod-data/terminus_deep_ui.log`) + per-catch JSON (`shared/RodRecorder.ahk`).
  - **Stages 1–21 verified** (Bloop Fish, Profane Leviathan Whip, Ancient Kraken Fling, Veiled Charybdis, Helios Sunray, Kerauno Wyrm); Stages 22–25 in active beta.
  - Supports `--autostart-terminus` CLI launch for unattended testing.
- **Hunt & Boss Quirks (Dodge & Meters)** (*More Features* tab)
  - Live auto-dodge with escape-sprint clearing for lasers, wyverns, whirlpools, `Helios Sunray` (`Spotlight`/`SunRay`/`ScorchMark`), `Kerauno Wyrm` lightning telegraphs, and boss projectiles.
  - Handles boss meter mechanics (Bloop Fish Break Meter dipping, Veiled Charybdis danger dipping, Ancient Kraken Fling recovery).
- **Auto-Adapt Rod Controller** (*Main* tab)
  - Dynamically scales tracking from each rod's bar width, fish speed, and live acceleration, with velocity anti-aliasing and soft wall-pin landing.
- **Black Fairy Macro** (*More Features* tab)
  - Pure-memory Shift timing minigame automation tuned for both high-FPS and low-FPS PCs.
- **Halibut Harpoon, Harpoon Auto-Pull & Spear Auto-Stab** (*More Features* tab)
  - Auto-catches Halibut Harpoon warnings, handles Harpoon `PULL!` buttons (including Crystal Crasher 2-click mode), and Spear Fishing left/right clicks.
- **Altar Enchant (Master Switch)** (*More Features* tab)
  - Auto-equips highest-stacked Enchant Relics at Keepers Altar and stops automatically at max power.
- **Multi-Totem Support** (*More Features* & *Advanced Settings*)
  - Supports all hotbar totems with `Totem 1` + optional `Totem 2` (`On Expire` or `Interval` mode).
- **Material 3 UI & Customization** (*Settings* tab)
  - Dark Material 3 cards, toggle switches, hover highlights, color picker, window opacity, Always on Top toggle, and 6 themes (`Material Dark`, `Material Rose`, `Material Mint`, `Catppuccin`, `Tokyo Night`, `OLED Black`).
- **Async Non-Blocking Telemetry & Reliability**
  - Heartbeats run asynchronously and defer during active catches (eliminating 5-minute mid-catch freezes).
  - App auto-update is disabled so upstream releases won't overwrite Sorles (Roblox memory offsets still update automatically).

## How to Use
1. Install **AutoHotkey v2** (64-bit).
2. Download and **extract** the release zip into a folder (don't run it from inside the zip).
3. Run **`Main.ahk`**.

---

## Contributors

- **feedyjk** — Creator, lead developer & tester
- **Antigravity** — AI co-developer (Auto Terminus, Boss Dodge, Adaptive Rod, UI & debugging)
- **[@anorexc](https://github.com/anorexc) & [@Invermatic1](https://github.com/Invermatic1)** — Upstream OpenMacro XTernal

## License & Copyright

**Sorles** is a modified fork of **OpenMacro XTernal**.

- Upstream Copyright © 2026 (`@anorexc`).
- Modifications and new modules by `feedyjk` & `Antigravity`.

Licensed under the **GNU Affero General Public License, version 3.0 only (AGPL-3.0-only)** — see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE).

- **You may** use, study, modify, and redistribute it, **provided** your version is also released under AGPL-3.0 with complete corresponding source.
- **You may NOT** incorporate this code into closed-source or proprietary software, or strip copyright, license, or attribution notices.
- Third-party libraries under `library/` retain their respective licenses.
