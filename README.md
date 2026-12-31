<p align="center">
  <img src="images/StockFisch.png" alt="StockFisch" width="104" />
</p>

<h1 align="center">StockFisch</h1>

<p align="center">
  Open-source AutoHotkey v2 macro for Roblox Fisch.<br/>
  Runs in Read-Only Memory Mode or 1-click No-Memory Pixel Mode, with Background Mode, rod minigames, Auto Terminus, and Discord remote control.
</p>

<p align="center">
  <a href="https://github.com/fuyumura2ono/Stockfisch/releases/latest"><img src="https://img.shields.io/github/v/release/fuyumura2ono/Stockfisch?style=for-the-badge&color=3DDFA0&labelColor=131922&label=Release" alt="Latest Release" /></a>
  <a href="https://github.com/fuyumura2ono/Stockfisch/releases"><img src="https://img.shields.io/github/downloads/fuyumura2ono/Stockfisch/total?style=for-the-badge&color=7CC4FF&labelColor=131922&label=Downloads" alt="Total Downloads" /></a>
  <a href="https://www.autohotkey.com/"><img src="https://img.shields.io/badge/AutoHotkey-v2%2064--bit-2E7D5B?style=for-the-badge&labelColor=131922" alt="AutoHotkey v2" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-AGPL--3.0-9E86FF?style=for-the-badge&labelColor=131922" alt="AGPL-3.0 License" /></a>
  <a href="https://discord.gg/zt44dNKyhP"><img src="https://img.shields.io/badge/Discord-Join-5865F2?style=for-the-badge&logo=discord&logoColor=white&labelColor=131922" alt="Discord" /></a>
</p>

<p align="center">
  <a href="https://stockfisch-stats.stockfisch.workers.dev/">
    <img src="https://stockfisch-stats.stockfisch.workers.dev/card.svg" alt="StockFisch Live Tracker" width="820" />
  </a>
</p>

<p align="center">
  <a href="#quick-start">Quick Start</a> &nbsp;·&nbsp;
  <a href="#features">Features</a> &nbsp;·&nbsp;
  <a href="#supported-rods">Supported Rods</a> &nbsp;·&nbsp;
  <a href="#discord-remote-control">Discord Remote</a> &nbsp;·&nbsp;
  <a href="#hotkeys">Hotkeys</a> &nbsp;·&nbsp;
  <a href="#faq">FAQ</a>
</p>

---

## Quick Start

1. Install **[AutoHotkey v2 (64-bit)](https://www.autohotkey.com/)**.
2. Download the latest **`.zip`** from **[Releases](https://github.com/fuyumura2ono/Stockfisch/releases/latest)** and extract it into its own folder.
3. Run **`Main.ahk`** (optional: run **`CreateShortcut.ahk`** once to make a shortcut with the icon).
4. Press **`F1`** in Roblox to start.

Memory Mode only uses `PROCESS_VM_READ` (no memory writes, no injection). If you don't want any process handle open at all, flip **No-Memory Mode** on Home.

---

## Features

<table>
  <tr>
    <td width="50%" valign="top">
      <b>Background Mode (ViGEmBus)</b><br/><br/>
      Fishes behind Chrome, Discord, or other apps on Windows Home and Pro using a virtual Xbox 360 controller. Plugs in when you press <code>F1</code>, unplugs when you stop, and leaves your mouse and keyboard free. Just don't minimize Roblox.
    </td>
    <td width="50%" valign="top">
      <b>No-Memory Mode</b><br/><br/>
      One switch closes all Roblox handles and fishes using screen pixel vision + Benz Smith-Predictor (<code>10ms</code> tick, ultrawide-safe, slash-proof). Includes Random Cast, Speed Mode, and Scan View.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <b>Auto Terminus (25/25)</b><br/><br/>
      Clears all 25 Terminus stages on Halibut Harpoon and Black Fairy (tested live at <b>5m 24s</b> first-try in Background Mode). Auto-retries failed runs, resyncs stages from UI, includes a Recommended Setup guide, and sends Fail/Clear alerts to Discord.
    </td>
    <td width="50%" valign="top">
      <b>Automatic Rod Handling</b><br/><br/>
      Detects whatever rod you have equipped (including enchants) and runs its minigame automatically. Works for Oppressor, Record Breaker, D.R.E.D., Black Fairy, Tranquility, Stellarwave Melody, Lullaby, Masterline, Nevermoor, Halibut, and more.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <b>Discord Remote &amp; Webhooks</b><br/><br/>
      Control the macro from your phone in a private Discord channel (<code>!status</code>, <code>!ss</code>, <code>!rod</code>, <code>!nomem</code>, <code>!totem</code>, <code>!start</code>/<code>!stop</code>). Webhooks cover rare catches, disconnects, low oxygen (<code>&lt;25%</code>), quest progress, and Terminus runs.
    </td>
    <td width="50%" valign="top">
      <b>Extra Modes &amp; QOL</b><br/><br/>
      Auto Appraise + Gauntlet Mutation Filter, Keepers Altar Enchant, Multi-Totem (2 hotbar slots), Auto Harpoon MK2 with AFK Swim, Auto Spear, Crab Cages, Auto Egg Opener, Hunt Tracker, Treasure Map arrows, Streamproof, Night Vision, and Auto-Update.
    </td>
  </tr>
</table>

---

## Supported Rods

StockFisch detects your equipped rod automatically and shows the active controller on **Home**.

| Rod | What it does | Background Mode |
| :--- | :--- | :---: |
| **Oppressor** | Auto-parries falling projectiles (`Marker`) and bounces (`LandingShadow` / `LandingRim`) with `Shift` or Xbox `X` while keeping the bar on the fish during windup. | Yes |
| **Record Breaker** | Tracks spinning vinyl `notch` vs. `highlightv2` with rotation lead to hit **`CRIT!`** (`Shift` / Xbox `X`). | Yes |
| **D.R.E.D.** | Tracks both `fish` and `glitchedfish` at once. Centers between both when they fit for 1.2× progress and Overdrive charges, and leans toward the second fish when they split wide. | Yes |
| **Blade of Glorp** | Pre-centers on the fish during `BeamWarning` and locks tight through the `-66%` shrunk laser window to bank the `+10%` instant progress bonus. | Yes |
| **Black Fairy** | Hits `Shift` / Xbox `X` on skillchecks across all skins (also supports pixel soul-bar timing in No-Memory Mode). | Yes |
| **Tranquility Rod** | 4-lane rhythm player (`a/s/d/f`) with upscroll detection and live Terminus stage checks. | No |
| **Masterline Rod** | Ignores friendly Heaven's Ray blasts so Boss Dodge stays on the fish while still dodging real boss lasers. | Yes |
| **Stellarwave Melody** | Reads the zodiac star order, waits for buttons to grow (`>= 40px`), checks `glow` state, and retries missed clicks. | No |
| **Lullaby Rod** | Auto-detects all 6 modes (`Resistant`, `Prismatic`, `Serene Hymn`, `Fortuitous`, `Strengthening`, `Quickening`) from metronome sections and image ID. | Yes |
| **Rod of the Nevermoor** | Catches falling icicles during reeling and prioritizes massive icicles. | Yes |
| **Santa's Wishkeeper** | Catches falling gift drops (`juiceDrop`) during reeling. | Yes |
| **Halibut Harpoon** | Tracks falling targets while reeling, plus Harpoon Auto-Pull (Standard & Crystal Crasher) and Spear Auto-Stab. | Yes |
| **Splitbranch Twig** | Fish priority list under **Extras -> Mini-Tools** (picks randomly if neither matches; uses `LB` / `RB` in Background Mode). | Yes |

---

## Discord Remote Control

Run commands from your phone in a private Discord channel. Works in Normal Mode and Background Mode, locked to **your Discord User ID**.

| Command | Action |
| :--- | :--- |
| **`!help`** | Lists all remote commands |
| **`!status`** | Current phase, rod, caught/lost, rate, runtime, and active modes |
| **`!ss`** | Sends a live screenshot of Roblox (`!screen` / `!screenshot`) |
| **`!start`** / **`!stop`** / **`!reload`** | Starts, stops, or reloads StockFisch |
| **`!rod <name>`** | Finishes current catch, opens Equipment Bag, switches rod, and resumes |
| **`!nomem on\|off`** | Finishes current catch, checks rod support, toggles No-Memory Mode (`!nomem on force` skips warning) |
| **`!passive on\|off`** | Toggles Passive Mode |
| **`!totem on\|off\|<name>`** | Toggles Auto-Totem or changes the totem name |
| **`!inv`** | Shows the top lines from your last exported inventory |

<details>
<summary><b>Setup (2 minutes)</b></summary>

1. **Create a Bot** in the **[Discord Developer Portal](https://discord.com/developers/applications)** -> **New Application** -> **Bot**.
   - Under **Privileged Gateway Intents**, turn ON **`Message Content Intent`** and save (needed to read `!commands`).
   - Click **Reset Token** and copy the **Bot Token**.
2. **Invite the Bot** via **OAuth2 -> URL Generator**:
   - **Scopes:** `bot`
   - **Permissions:** `View Channels`, `Send Messages`, `Read Message History`, `Attach Files` (for `!ss`).
   - Open the generated URL and invite it to your private server.
3. **Copy Your IDs** (turn ON **User Settings -> Advanced -> Developer Mode** in Discord):
   - Right-click your private channel -> **Copy Channel ID**.
   - Right-click your own profile -> **Copy User ID**.
4. **Connect in StockFisch** -> **Webhook** -> **Remote Bot**:
   - Paste **Bot Token**, **Channel ID**, and **Your User ID**.
   - Click **Test Bot**, turn ON **Enable Remote Control**, save, and type **`!help`** in your channel.

</details>

---

## Hotkeys

Remap any of these under **Settings -> Hotkeys**.

| Key | Action |
| :---: | :--- |
| **`F1`** | Start / Stop macro |
| **`F3`** | Fix / refocus Roblox window |
| **`F4`** | Reload StockFisch |

---

## FAQ

<details>
<summary><b>How does Auto-Update work?</b></summary>

StockFisch checks GitHub Releases (cached for 5 minutes) and updates in place without touching your configs or profiles.

</details>

<details>
<summary><b>What does the Live Tracker collect?</b></summary>

It sends a locally generated random 32-hex ID and app version every 5 minutes to [`telemetry-worker/`](telemetry-worker/src/index.js) to count active and total users. No IPs, Roblox usernames, HWIDs, or configs are collected. You can turn it off under **Settings -> Anonymous Stats**.

</details>

<details>
<summary><b>Project Structure</b></summary>

```text
StockFisch/
├── Main.ahk              # Entry point & macro loop
├── CreateShortcut.ahk    # Optional shortcut creator
├── version.txt           # Current version
├── images/               # App icon & theme images
├── settings/
│   └── offsets.json      # Fallback Roblox memory offsets
├── shared/               # Fishing engine, rod controllers, boss dodges,
│                         # Auto Terminus, Harpoon, Hunt Tracker, memory & updater
├── ui/                   # Sidebar GUI, custom controls & popups
├── telemetry-worker/     # Open-source Cloudflare Worker + D1 user counter
├── library/              # Third-party AHK v2 libraries (JSON, HTTP, Discord)
└── tests/                # Standalone physics & rod test suites
```

</details>

---

## License & Credits

**StockFisch** is a modified fork of **[OpenMacro XTernal](https://github.com/termx3/OpenMacro-XTernal)** by [@anorexc](https://github.com/anorexc) and [@Invermatic1](https://github.com/Invermatic1).

- No-Memory Pixel Vision & Streamproof adapted from **[Benz-Fisch-Macro](https://github.com/benza505/Benz-Fisch-Macro)** (GPL-3.0).
- Background Mode uses the **[ViGEmBus](https://github.com/nefarius/ViGEmBus)** kernel IOCTL protocol by Nefarius Software Solutions e.U. (MIT).
- Terminus Kraken/Lamprey dodge fixes and Recommended Setup popup by **[@prokiy](https://github.com/prokiy)** (PR #3 & PR #5).

Licensed under **AGPL-3.0-only** — see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE). Drop a star on GitHub or join the **[Discord](https://discord.gg/zt44dNKyhP)** if you need help.
