<p align="center">
  <img src="images/StockFisch.png" alt="StockFisch" width="104" />
</p>

<h1 align="center">StockFisch</h1>

<p align="center">
  <b>Open-source external macro for Roblox Fisch — with both Read-Only Memory Mode and a 1-click No-Memory Pixel Mode.</b><br/>
  Built in pure AutoHotkey v2 with Background Mode, specialized rod controllers, boss &amp; hunt tracking, Material 3 UI, and Discord alerts.
</p>

<p align="center">
  <a href="https://github.com/fuyumura2ono/Stockfisch/releases/latest"><img src="https://img.shields.io/github/v/release/fuyumura2ono/Stockfisch?style=for-the-badge&color=6CD494&label=release" alt="Latest Release" /></a>
  <a href="https://github.com/fuyumura2ono/Stockfisch/releases"><img src="https://img.shields.io/github/downloads/fuyumura2ono/Stockfisch/total?style=for-the-badge&color=4EA8DE" alt="Downloads" /></a>
  <a href="https://www.autohotkey.com/"><img src="https://img.shields.io/badge/AutoHotkey-v2%20(64--bit)-2E7D5B?style=for-the-badge" alt="AutoHotkey v2" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-AGPL--3.0-7C6F9C?style=for-the-badge" alt="License" /></a>
  <a href="https://discord.gg/Ja5sH97tuK"><img src="https://img.shields.io/badge/Discord-Join-5865F2?style=for-the-badge&logo=discord&logoColor=white" alt="Discord" /></a>
</p>

<p align="center">
  <a href="#quick-start">Quick Start</a> ·
  <a href="#features">Features</a> ·
  <a href="#supported-rods">Supported Rods</a> ·
  <a href="#hotkeys">Hotkeys</a> ·
  <a href="#themes">Themes</a> ·
  <a href="#project-structure">Structure</a>
</p>

---

## Features

| Category | What it does |
| :--- | :--- |
| **Background Mode** | Runs Roblox + StockFisch inside a hidden Windows Child Session at **Match Monitor** resolution with optional auto-launch so your real mouse and keyboard stay completely free. |
| **No-Memory Mode (Toggleable)** | 1-click **No-Mem** switch closes all Roblox handles and fishes via pure GDI screen vision + Benz Smith-Predictor controller (`10ms` tick, ultrawide-safe, slash-proof) with **Random Cast**, **Speed Mode**, **Scan View** overlay, and memory-feature lockout. |
| **Discord Bot Remote Control** | Control StockFisch from your phone via a private Discord channel (`!status`, `!ss` live screenshot, `!rod <name>`, `!nomem on\|off`, `!passive on\|off`, `!totem`, `!inv`, `!start`/`!stop`/`!reload`), locked to your Discord User ID. |
| **Modes & QOL** | **Passive Mode** (manual cast, auto-reel), **Compact Mode**, **Streamproof** (hide from OBS/Discord/screenshots), **Night Vision** (external gamma boost), **Boat-Driving Focus Return** (edit settings without stopping WASD), and **Inventory Exporter** (`Downloads\StockFisch_Inventory.txt`). |
| **Auto Egg Opener** | Batch-opens Kraken, Megalodon, Orca, and Whale eggs automatically and tallies every reward (`Truffle Worm x45`, etc.) live and to `egg_rewards.log`. |
| **Hunt Tracker & Treasure Maps** | Live **Hunts** popup sorted nearest-first with **Track** (pin) & **Auto** modes, custom **Waypoints**, and automatic cyan **Treasure Map** chest arrows that stay pinned until within `10m`. |
| **Boss & Hunt Quirks** | Automatic hazard dodging and special meter handling for hunt fish and Terminus bosses (Bloop, Wyvern, Charybdis, Tidecrasher Archon, Helios, Skolopendra, and more) while ignoring friendly boosts like Masterline's Heaven's Ray. |
| **Auto Terminus (Beta)** | Equips Terminus and retries failed runs automatically across both standard reel and Tranquility rhythm stages. |
| **Auto Harpoon (MK2)** | Roaming fish auto-aim, shoot, and pull with name & rarity filter, HUD click-guard, crosshair red-pixel gate, and optional **AFK Swim (W/Q/E)**. |
| **Altar Enchant & Multi-Totem** | Auto-enchants at Keepers Altar (with Clean vs. Mutated Relics toggle) and rotates up to 2 hotbar totems automatically. |
| **Discord Webhooks** | Session summaries, **Report on Stop**, **Disconnect Alert**, **Rare Catch Filter** (`Mythical+` / `Exotic+` / `Secret+` / `Limited/Event`), **Low Oxygen (`<25%`)** phone notification alerts, and **Quest Progress** checklists. |
| **Auto-Adapt & Auto Offsets** | Dynamically tunes tracking to your rod and fish behavior, and pulls fresh Roblox memory offsets automatically. |
| **Auto-Update** | Checks GitHub Releases and updates in place without wiping your configs or profiles. |

---

## Supported Rods

Specialized controllers run automatically based on your equipped rod — no manual mode switching needed:

| Rod | Handling |
| :--- | :--- |
| **Tranquility Rod** | Full 4-lane rhythm player (`a/s/d/f`) with upscroll auto-detect and live Terminus stage revalidation. |
| **Masterline Rod** | Recognizes friendly Heaven's Ray blasts so Boss Dodge stays locked on the fish while still dodging real boss lasers. |
| **Stellarwave Melody** | Reads the zodiac star bar order, waits for buttons to grow (`>= 40px`), verifies `glow` state, and retries missed clicks automatically. |
| **Lullaby Rod** | Auto-detects all 6 modes (`Resistant`, `Prismatic`, `Serene Hymn`, `Fortuitous`, `Strengthening`, `Quickening`) via metronome section count and image ID. |
| **Rod of the Nevermoor** | Catches falling icicles and prioritizes massive icicles. |
| **Santa's Wishkeeper** | Catches falling gift drops (`juiceDrop`) during the reel minigame. |
| **Halibut Harpoon** | Tracks falling targets during reeling, plus fast Harpoon Auto-Pull (Standard & Crystal Crasher) and Spear Auto-Stab. |
| **Black Fairy** | Automatic Shift timing across all skins (plus pixel soul-bar mode in No-Memory Mode). |
| **Splitbranch Twig** | Fish name priority list in **More** (falls back to random if neither matches). |

---

## Quick Start

1. Install **[AutoHotkey v2 (64-bit)](https://www.autohotkey.com/)**.
2. Download the latest **`.zip`** from **[Releases](https://github.com/fuyumura2ono/Stockfisch/releases/latest)** and extract it into its own folder.
3. Run **`Main.ahk`**.
   - Optional: run **`CreateShortcut.ahk`** once to create a desktop/folder shortcut with the StockFisch icon.
4. Press **`F1`** in Roblox to start.

> **Tip:** Friends running the macro get updates from **[GitHub Releases](https://github.com/fuyumura2ono/Stockfisch/releases)**, not raw commits on `main`.

---

## Hotkeys

| Key | Action |
| :--- | :--- |
| **`F1`** | Start / Stop macro |
| **`F3`** | Fix / refocus Roblox window |
| **`F4`** | Reload StockFisch |

---

## Themes

Dark Material 3 UI with translucent frosted-glass panels that slice the wallpaper directly behind each card, header, and tab bar:

- **StockFisch** (default emerald-marble)
- **Toradora** & **Toradora Classic**
- **Madoka** (purple accent `#b07cff`)
- Custom background images supported

---

## Project Structure

```text
StockFisch/
├── Main.ahk              # Entry point & macro lifecycle
├── CreateShortcut.ahk    # Optional shortcut creator with icon
├── version.txt           # Current release version
├── images/               # App icon & bundled theme backgrounds
├── settings/
│   └── offsets.json      # Fallback Roblox memory offsets
├── shared/               # Fishing engine, rod controllers, boss quirks,
│                         # Auto Terminus, Harpoon, Hunt Tracker, memory & updater
├── ui/                   # Material 3 GUI, frosted-glass components & dialogs
├── library/              # Third-party AHK v2 libraries (JSON, HTTP, Discord)
└── tests/                # Standalone test scripts
```

---

<details>
<summary><b>FAQ &amp; Troubleshooting</b></summary>

- **How does auto-update work?** It checks the latest **GitHub Release** (cached for 5 minutes) and downloads the release `.zip`. Commits pushed to `main` are only delivered after a new release is published.
- **Why isn't my rod mode showing?** Check **Home → Status** — active rod controllers display live tags such as `Lullaby: <mode>`, `Nevermoor: Icicle`, `Wishkeeper: Gift`, or `Halibut: Target`.
- **Where do I get help?** Join the **[StockFisch Discord](https://discord.gg/Ja5sH97tuK)**.

</details>

---

## License & Credits

**StockFisch** is a modified fork of **[OpenMacro XTernal](https://github.com/termx3/OpenMacro-XTernal)** by [@anorexc](https://github.com/anorexc) and [@Invermatic1](https://github.com/Invermatic1).

Background Mode (Windows Child Sessions), No-Memory Pixel Vision, and Streamproof concepts are adapted from **[Benz-Fisch-Macro](https://github.com/benza505/Benz-Fisch-Macro)** (GPL-3.0).

Licensed under **AGPL-3.0-only** — see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE).
