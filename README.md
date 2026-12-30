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
  <a href="https://www.autohotkey.com/"><img src="https://img.shields.io/badge/AutoHotkey-v2%20(64--bit)-2E7D5B?style=for-the-badge" alt="AutoHotkey v2" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-AGPL--3.0-7C6F9C?style=for-the-badge" alt="License" /></a>
  <a href="https://discord.gg/zt44dNKyhP"><img src="https://img.shields.io/badge/Discord-Join-5865F2?style=for-the-badge&logo=discord&logoColor=white" alt="Discord" /></a>
</p>

<p align="center">
  <a href="https://stockfisch-stats.stockfisch.workers.dev/">
    <img src="https://stockfisch-stats.stockfisch.workers.dev/card.svg" alt="StockFisch Live Tracker" width="820" />
  </a>
</p>

<p align="center">
  <a href="#quick-start">Quick Start</a> ·
  <a href="#features">Features</a> ·
  <a href="#discord-bot-remote-control">Discord Remote</a> ·
  <a href="#supported-rods">Supported Rods</a> ·
  <a href="#hotkeys">Hotkeys</a> ·
  <a href="#themes">Themes</a> ·
  <a href="#project-structure">Structure</a>
</p>

---

## Features

| Category | What it does |
| :--- | :--- |
| **Background Mode (Virtual Controller)** | Fishes behind Chrome/Discord on **Windows Home & Pro** via a zero-DLL ViGEmBus virtual Xbox 360 controller — auto-plugs on `F1` start, auto-unplugs on stop, and keeps your real mouse and keyboard 100% free (just don't minimize Roblox). |
| **No-Memory Mode (Toggleable)** | 1-click **No-Mem** switch closes all Roblox handles and fishes via pure GDI screen vision + Benz Smith-Predictor controller (`10ms` tick, ultrawide-safe, slash-proof) with **Random Cast**, **Speed Mode**, **Scan View** overlay, and memory-feature lockout. |
| **Discord Bot Remote Control** | Control StockFisch from your phone via a private Discord channel (`!status`, `!ss` live screenshot, `!rod <name>`, `!nomem on\|off`, `!passive on\|off`, `!totem`, `!inv`, `!start`/`!stop`/`!reload`), locked to your Discord User ID. |
| **Modes & QOL** | **Passive Mode** (manual cast, auto-reel), **Compact Mode**, **Streamproof** (hide from OBS/Discord/screenshots), **Night Vision** (external gamma boost), **Anonymous Usage Stats** (opt-out), and **Inventory Exporter** (`Downloads\StockFisch_Inventory.txt`). |
| **Auto Egg Opener** | Batch-opens Kraken, Megalodon, Orca, and Whale eggs automatically and tallies every reward (`Truffle Worm x45`, etc.) live and to `egg_rewards.log`. |
| **Hunt Tracker & Treasure Maps** | Live **Hunts** popup sorted nearest-first with **Track** (pin) & **Auto** modes, custom **Waypoints**, and automatic cyan **Treasure Map** chest arrows that stay pinned until within `10m`. |
| **Boss & Hunt Quirks** | Automatic hazard dodging and special meter handling for hunt fish and Terminus bosses (Bloop, Wyvern, Charybdis, Tidecrasher Archon, Helios, Skolopendra, and more) while ignoring friendly boosts like Masterline's Heaven's Ray. |
| **Auto Terminus (25/25 Verified)** | Full 25-stage Terminus clear verified live on both Halibut Harpoon and **Black Fairy (`5m 24s` first-try in Background Mode)** with automatic retries, UI stage auto-resync, Recommended Setup popup, and Terminus Fail/Clear Discord alerts. |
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
| **Black Fairy** | Automatic Shift / Xbox **`X`** timing across all skins in both Normal and ViGEm Background Mode (plus pixel soul-bar mode in No-Memory Mode). |
| **Oppressor** | Auto-parries falling projectiles (`Marker`) and bounces (`LandingShadow`/`LandingRim`) with Shift / Xbox **`X`** while preserving fish coverage during windup. |
| **Record Breaker** | Tracks spinning vinyl `notch` vs. `highlightv2` rotation with angular lead compensation to hit **`CRIT!`** (`Shift` / Xbox **`X`**) in both Normal and ViGEm Background Mode. |
| **D.R.E.D.** | Tracks both `fish` and `glitchedfish` simultaneously — centers between both for 1.2× progress & Overdrive charges, and biases toward the second fish when split wide. |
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

## Discord Bot Remote Control

Control StockFisch from your phone in a private Discord channel (works in both Normal Mode and Background Mode). Commands are locked to **your Discord User ID only**.

### Setup (2 minutes)

1. **Create a Bot**
   - Go to the **[Discord Developer Portal](https://discord.com/developers/applications)** and click **New Application** (name it anything, e.g. `StockFisch`).
   - Open the **Bot** tab on the left.
   - Scroll down to **Privileged Gateway Intents** and turn **ON** **`Message Content Intent`**, then click **Save Changes**. *(Required — without this the bot can send messages but cannot read your `!commands`.)*
   - Scroll up, click **Reset Token**, and copy your **Bot Token** (keep it secret).
2. **Invite the Bot to Your Private Server**
   - Open **OAuth2 → URL Generator** on the left.
   - Under **Scopes**, check **`bot`**.
   - Under **Bot Permissions**, check:
     - **`View Channels`**
     - **`Send Messages`**
     - **`Read Message History`**
     - **`Attach Files`** *(needed for `!ss` screenshots)*
   - Copy the **Generated URL** at the bottom, open it in your browser, and invite the bot to your private server.
3. **Copy Your Channel ID & User ID**
   - In Discord: **User Settings → Advanced → turn ON Developer Mode**.
   - Right-click your private bot channel → **Copy Channel ID**.
   - Right-click your own username/profile → **Copy User ID**.
4. **Connect in StockFisch**
   - Open StockFisch → **Webhook** tab → click **Remote Bot**.
   - Paste **Bot Token**, **Channel ID**, and **Your User ID**.
   - Click **Test Bot** (your bot should post a message in the channel), toggle **Enable Remote Control** ON, and click **Save**.
   - Type **`!help`** in your Discord channel to confirm it replies.

### Commands

| Command | What it does |
| :--- | :--- |
| **`!help`** | Lists all remote commands |
| **`!status`** | Shows phase, equipped rod, caught/lost, rate, runtime, and active modes |
| **`!ss`** | Sends a live screenshot of Roblox (`!screen` / `!screenshot`) |
| **`!start`** / **`!stop`** / **`!reload`** | Starts, stops, or reloads StockFisch |
| **`!rod <name>`** | Waits for current catch to finish, opens Equipment Bag, switches rod, and resumes fishing |
| **`!nomem on\|off`** | Waits for current catch to finish, checks rod compatibility, toggles No-Memory Mode, and restarts (`!nomem on force` skips rod warning) |
| **`!passive on\|off`** | Toggles Passive Mode |
| **`!totem on\|off\|<name>`** | Toggles Auto-Totem or changes totem name |
| **`!inv`** | Shows the top lines from your last exported inventory (`More → Export Inv`) |

> **Troubleshooting:** If **Test Bot** works but typing `!help` gets no reply, double-check that **Message Content Intent** is ON in the Developer Portal and that **Your User ID** matches your own Discord account ID (not the bot's ID).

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
- **Homura** (purple accent `#b07cff`)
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
├── telemetry-worker/     # Open-source Cloudflare Worker + D1 anonymous user counter
├── library/              # Third-party AHK v2 libraries (JSON, HTTP, Discord)
└── tests/                # Standalone test scripts
```

---

<details>
<summary><b>FAQ &amp; Troubleshooting</b></summary>

- **How does auto-update work?** It checks the latest **GitHub Release** (cached for 5 minutes) and downloads the release `.zip`. Commits pushed to `main` are only delivered after a new release is published.
- **What do the user badges collect?** StockFisch sends a locally generated random 32-hex ID and app version every 5 minutes to [`telemetry-worker/`](telemetry-worker/src/index.js) to count total and online users. It never collects IPs, Roblox usernames, HWIDs, or configs, and can be disabled anytime under **Settings → Anonymous Stats**.
- **Why isn't my rod mode showing?** Check **Home → Status** — active rod controllers display live tags such as `Lullaby: <mode>`, `Nevermoor: Icicle`, `Wishkeeper: Gift`, or `Halibut: Target`.
- **Where do I get help?** Join the **[StockFisch Discord](https://discord.gg/zt44dNKyhP)**.

</details>

---

## License & Credits

**StockFisch** is a modified fork of **[OpenMacro XTernal](https://github.com/termx3/OpenMacro-XTernal)** by [@anorexc](https://github.com/anorexc) and [@Invermatic1](https://github.com/Invermatic1).

No-Memory Pixel Vision and Streamproof concepts are adapted from **[Benz-Fisch-Macro](https://github.com/benza505/Benz-Fisch-Macro)** (GPL-3.0). Background Mode uses the **[ViGEmBus](https://github.com/nefarius/ViGEmBus)** kernel IOCTL protocol by Nefarius Software Solutions e.U. (MIT). Terminus Kraken & Lamprey dodge improvements contributed by **[@prokiy](https://github.com/prokiy)** (PR #3).

Licensed under **AGPL-3.0-only** — see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE). If StockFisch helped you, drop a ⭐ on GitHub!
