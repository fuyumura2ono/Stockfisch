<p align="center">
  <img src="images/StockFisch.png" alt="StockFisch" width="96" />
</p>

<h1 align="center">StockFisch</h1>

<p align="center">
  An open-source, read-only memory external macro for Roblox <b>Fisch</b> with <b>Auto Terminus (Beta)</b>, <b>Hunt &amp; Boss Quirks</b>, <b>Auto-Adapt</b>, and a dark Material 3 UI.
</p>

<p align="center">
  <a href="https://github.com/fuyumura2ono/stockfisch/releases/latest"><img src="https://img.shields.io/badge/release-v0.2.70-6CD494?style=flat-square" alt="Release" /></a>
  <a href="https://www.autohotkey.com/"><img src="https://img.shields.io/badge/AutoHotkey-v2%20(64--bit)-2E7D5B?style=flat-square" alt="AutoHotkey v2" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-AGPL--3.0--only-7C6F9C?style=flat-square" alt="License" /></a>
  <a href="https://discord.gg/Ja5sH97tuK"><img src="https://img.shields.io/badge/Discord-Join%20Server-5865F2?style=flat-square&logo=discord&logoColor=white" alt="Discord" /></a>
</p>

---

## Features

- **Auto Terminus Runner (Beta)** - Equips Terminus and retries failed runs. Results vary. A full 25-stage clear remains unverified.
- **Hunt & Boss Quirks** - Automatic hazard dodging and special boss meter handling for hunt fish and Terminus bosses.
- **Auto-Adapt** - Dynamically adjusts tracking to your rod and fish behavior.
- **Black Fairy Macro** - Shift timing starts automatically with fishing across all skins.
- **Splitbranch Twig** - In **More**, enter fish names in priority order. If neither fish matches, StockFisch picks one at random.
- **Harpoon & Spear Support** - **Auto Harpoon (MK2)** roaming fish auto-aim/shoot/pull with name & rarity filter, fast Harpoon Auto-Pull (Standard & Crystal Crasher), Halibut Harpoon tracking, and Spear Auto-Stab.
- **Altar Enchant & Multi-Totem** - Auto-enchants at Keepers Altar and runs up to 2 hotbar totems automatically. Configure Auto Totem in **More**.
- **Material 3 UI** - Dark customizable interface with the **StockFisch** emerald-marble theme, live session stats, profiles, and Discord webhooks.
- **Auto Offsets** - Automatically fetches fresh Roblox build offsets while keeping your StockFisch install intact.

---

## Quick Start

1. Install **[AutoHotkey v2 (64-bit)](https://www.autohotkey.com/)**.
2. Download **`StockFisch-v0.2.70.zip`** from [Releases](https://github.com/fuyumura2ono/stockfisch/releases) and **extract** it into a folder.
3. Run **`Main.ahk`**. Optionally run **CreateShortcut.ahk** once to create a StockFisch shortcut with the logo in the same folder.
4. Default hotkeys: **`F1`** Start / Stop | **`F3`** Fix Roblox | **`F4`** Reload.

Need help or updates? Join the **[StockFisch Discord](https://discord.gg/Ja5sH97tuK)**.

---

## Project Structure

```text
StockFisch/
├── Main.ahk              # Entry point & macro lifecycle
├── version.txt           # Current release version
├── images/
│   └── StockFisch.png    # App & tray icon
├── settings/
│   └── offsets.json      # Fallback Roblox memory offsets
├── shared/               # Fishing engine, boss quirks, Auto Terminus, memory & utilities
├── ui/                   # Material 3 GUI, components & dialogs
└── library/              # Third-party AHK v2 libraries
```

---

## License & Copyright

**StockFisch** is a modified fork of **[OpenMacro XTernal](https://github.com/termx3/OpenMacro-XTernal)** (by [@anorexc](https://github.com/anorexc) and [@Invermatic1](https://github.com/Invermatic1)).

Licensed under the **GNU Affero General Public License, version 3.0 only (AGPL-3.0-only)** - see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE).
