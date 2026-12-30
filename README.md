<p align="center">
  <img src="images/StockFisch.png" alt="StockFisch" width="112" />
</p>

<h1 align="center">StockFisch</h1>

<p align="center">
  <b>Open-source external macro for Roblox Fisch — engineered for precision, speed, and zero memory writes.</b><br/>
  Pure AutoHotkey v2 · Read-Only Memory Mode &amp; 1-Click No-Memory Pixel Vision · Virtual Controller Background Mode · Liquid Glass UI
</p>

<p align="center">
  <a href="https://github.com/fuyumura2ono/Stockfisch/releases/latest"><img src="https://img.shields.io/github/v/release/fuyumura2ono/Stockfisch?style=for-the-badge&color=3DDFA0&labelColor=131922&label=Release" alt="Latest Release" /></a>
  <a href="https://github.com/fuyumura2ono/Stockfisch/releases"><img src="https://img.shields.io/github/downloads/fuyumura2ono/Stockfisch/total?style=for-the-badge&color=7CC4FF&labelColor=131922&label=Downloads" alt="Total Downloads" /></a>
  <a href="https://www.autohotkey.com/"><img src="https://img.shields.io/badge/AutoHotkey-v2%2064--bit-2E7D5B?style=for-the-badge&labelColor=131922" alt="AutoHotkey v2" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-AGPL--3.0-9E86FF?style=for-the-badge&labelColor=131922" alt="AGPL-3.0 License" /></a>
  <a href="https://discord.gg/zt44dNKyhP"><img src="https://img.shields.io/badge/Discord-Join%20Server-5865F2?style=for-the-badge&logo=discord&logoColor=white&labelColor=131922" alt="Discord" /></a>
</p>

<p align="center">
  <a href="https://stockfisch-stats.stockfisch.workers.dev/">
    <img src="https://stockfisch-stats.stockfisch.workers.dev/card.svg" alt="StockFisch Live Tracker" width="820" />
  </a>
</p>

<p align="center">
  <a href="#-quick-start">Quick Start</a> &nbsp;·&nbsp;
  <a href="#-highlights">Highlights</a> &nbsp;·&nbsp;
  <a href="#-supported-rods">Supported Rods</a> &nbsp;·&nbsp;
  <a href="#-themes--liquid-glass">Liquid Glass &amp; Themes</a> &nbsp;·&nbsp;
  <a href="#-discord-remote-control">Discord Remote</a> &nbsp;·&nbsp;
  <a href="#-hotkeys">Hotkeys</a> &nbsp;·&nbsp;
  <a href="#-faq">FAQ</a>
</p>

---

## ✨ Highlights

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>🎮 Background Mode (ViGEmBus)</h3>
      Fish behind Chrome, Discord, or other games on <b>Windows Home &amp; Pro</b> using a zero-DLL virtual Xbox 360 controller. Auto-plugs on <code>F1</code>, auto-unplugs on stop, and leaves your real mouse &amp; keyboard 100% free — just keep Roblox unminimized.
    </td>
    <td width="50%" valign="top">
      <h3>👁️ 1-Click No-Memory Mode</h3>
      Flip <b>No-Memory Mode</b> on Home to close all Roblox handles and fish with pure GDI screen pixel vision + Benz Smith-Predictor (<code>10ms</code> tick, ultrawide-safe, slash-proof), complete with Random Cast, Speed Mode, and Scan View.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>🏆 Auto Terminus (25/25 Verified)</h3>
      Full 25-stage Terminus clears verified live on both Halibut Harpoon and <b>Black Fairy (5m 24s first-try in Background Mode)</b>, backed by millions of boss physics simulations, automatic stage resync, Recommended Setup guide, and Discord Fail/Clear alerts.
    </td>
    <td width="50%" valign="top">
      <h3>🎣 Automatic Rod Intelligence</h3>
      Zero manual rod switching. Equip <b>Oppressor</b>, <b>Record Breaker</b>, <b>D.R.E.D.</b>, <b>Black Fairy</b>, <b>Tranquility</b>, <b>Stellarwave Melody</b>, <b>Lullaby</b>, <b>Masterline</b>, <b>Nevermoor</b>, or <b>Halibut Harpoon</b> and the dedicated controller activates automatically.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>🧊 Redesigned Sidebar &amp; Liquid Glass UI</h3>
      Fixed <code>680×560</code> sidebar workspace with native typography, clickable <b>Start/Stop</b> hero card, live active-mode banner, and an iOS-inspired <b>Liquid Glass</b> mode featuring optical refraction and prismatic rainbow edges.
    </td>
    <td width="50%" valign="top">
      <h3>📱 Discord Remote &amp; Webhooks</h3>
      Run StockFisch from your phone via a private channel (<code>!status</code>, <code>!ss</code>, <code>!rod</code>, <code>!nomem</code>, <code>!totem</code>, <code>!start</code>/<code>!stop</code>) plus instant webhooks for rare catches, disconnects, low oxygen (<code>&lt;25%</code>), and Terminus runs.
    </td>
  </tr>
</table>

---

## ⚡ Quick Start

1. Install **[AutoHotkey v2 (64-bit)](https://www.autohotkey.com/)**.
2. Download the latest **`.zip`** from **[Releases](https://github.com/fuyumura2ono/Stockfisch/releases/latest)** and extract it into its own folder.
3. Launch **`Main.ahk`** *(optional: run **`CreateShortcut.ahk`** once to add a shortcut with the StockFisch icon)*.
4. Press **`F1`** in Roblox to start fishing.

> [!NOTE]
> **100% Read-Only & Open Source.** Memory Mode uses strictly `PROCESS_VM_READ` (zero writes, zero injection), and No-Memory Mode uses zero process handles. Every line of code is open under AGPL-3.0.

---

## 🎣 Supported Rods

Controllers detect your equipped rod automatically — including enchanted prefixes — and show their live badge right on **Home**.

| Rod | Automatic Behavior | Background Mode |
| :--- | :--- | :---: |
| **Oppressor** | Auto-parries falling projectiles (`Marker`) and bounces (`LandingShadow`/`LandingRim`) with `Shift` / Xbox `X` while keeping fish covered during windup. | ✅ |
| **Record Breaker** | Tracks spinning vinyl `notch` vs. `highlightv2` with angular lead compensation to land **`CRIT!`** (`Shift` / Xbox `X`) reliably. | ✅ |
| **D.R.E.D.** | Tracks both `fish` and `glitchedfish` simultaneously — centers between both for 1.2× progress & Overdrive charges, and biases toward the second fish when split wide. | ✅ |
| **Black Fairy** | Automatic `Shift` / Xbox `X` skillcheck timing across all skins (plus pixel soul-bar support in No-Memory Mode). | ✅ |
| **Tranquility Rod** | Full 4-lane rhythm player (`a/s/d/f`) with upscroll auto-detect and live Terminus stage revalidation. | — |
| **Masterline Rod** | Ignores friendly Heaven's Ray blasts so Boss Dodge stays locked on the fish while still dodging real boss lasers. | ✅ |
| **Stellarwave Melody** | Reads zodiac star order, waits for grown buttons (`>= 40px`), verifies `glow` state, and retries missed clicks automatically. | — |
| **Lullaby Rod** | Auto-detects all 6 modes (`Resistant`, `Prismatic`, `Serene Hymn`, `Fortuitous`, `Strengthening`, `Quickening`) via metronome section count & image ID. | ✅ |
| **Rod of the Nevermoor** | Catches falling icicles during reeling and prioritizes massive icicles. | ✅ |
| **Santa's Wishkeeper** | Catches falling gift drops (`juiceDrop`) during the reel minigame. | ✅ |
| **Halibut Harpoon** | Tracks falling targets while reeling, plus fast Harpoon Auto-Pull (Standard & Crystal Crasher) and Spear Auto-Stab. | ✅ |
| **Splitbranch Twig** | Custom fish priority list under **Extras → Mini-Tools** (falls back gracefully if neither matches). | — |

---

## 🧩 Full Feature Breakdown

| Area | Included Capabilities |
| :--- | :--- |
| **Fishing & Tuning** | **Auto-Adapt PID** (scales to any rod & bar width), **PID Tuning** popup (8 live sliders), **Passive Mode** (manual cast, auto-reel), **Auto Offsets** fetcher, **Config Profiles** with import/export. |
| **Bosses, Hunts & Maps** | Automatic hazard dodging for hunt fish & all Terminus bosses (Bloop, Wyvern, Kraken, Charybdis, Tidecrasher Archon, Helios, Lamprey, Skolopendra, Olympian Devil), live **Hunt Tracker** (`Track` / `Auto` / custom Waypoints), and pinned cyan **Treasure Map** arrows. |
| **Dedicated Modes** | **Auto Terminus** (25-stage loop + Recommended Setup), **Auto Appraise** + **Gauntlet Mutation Filter**, **Keepers Altar Enchant** (Clean vs. Mutated Relics), **Multi-Totem** (rotates up to 2 hotbar totems), **Auto Harpoon (MK2)** with AFK Swim (`W/Q/E`), **Auto Spear**, **Crab Cages**, and **Auto Egg Opener** (live reward tally + `egg_rewards.log`). |
| **Privacy & QOL** | **Streamproof** (hides GUI from OBS/Discord/screenshots), **Night Vision** (external gamma boost), **Always on Top**, **Auto-Update** in place without wiping configs, **Inventory Exporter** (`Downloads\StockFisch_Inventory.txt`), and opt-out **Anonymous Usage Stats**. |
| **Discord Webhooks** | Session summaries, **Report on Stop**, **Disconnect Alert**, **Rare Catch Filter** (`Mythical+` / `Exotic+` / `Secret+` / `Limited/Event`), **Low Oxygen (`<25%`)** alerts, **Quest Progress** checklists, and **Terminus Fail / Clear** reports. |

---

## 🧊 Themes & Liquid Glass

Customize **Appearance** directly under **Settings** with real-time wallpaper slicing, custom colors, and four backdrop styles (`Solid`, `Accent Glow`, `Frosted Glass`, and `Liquid Glass`):

| Preset | Vibe |
| :--- | :--- |
| **StockFisch** | Deep emerald-slate default palette with crisp accent highlights |
| **Liquid Glass** | iOS-inspired translucent glass lenses, luminous ambient studio glow, and prismatic rainbow rims |
| **Toradora / Toradora Classic** | Frosted glass cards over bundled wallpaper |
| **Homura** | Frosted glass cards with purple `#b07cff` accents |
| **Custom** | Pick any accent, background, text, or border hex + your own background image |

---

## 📱 Discord Remote Control

Control StockFisch from your phone in a private Discord channel (works in both Normal and Background Mode). Every command is strictly locked to **your Discord User ID**.

| Command | Action |
| :--- | :--- |
| **`!help`** | Lists all available remote commands |
| **`!status`** | Shows phase, equipped rod, caught/lost, rate, runtime, and active modes |
| **`!ss`** | Sends a live screenshot of Roblox (`!screen` / `!screenshot`) |
| **`!start`** / **`!stop`** / **`!reload`** | Starts, stops, or reloads StockFisch |
| **`!rod <name>`** | Finishes current catch, opens Equipment Bag, swaps rod, and resumes |
| **`!nomem on\|off`** | Finishes current catch, checks rod compatibility, toggles No-Memory Mode (`!nomem on force` skips warning) |
| **`!passive on\|off`** | Toggles Passive Mode |
| **`!totem on\|off\|<name>`** | Toggles Auto-Totem or updates the totem name |
| **`!inv`** | Displays the top lines of your latest exported inventory |

<details>
<summary><b>2-Minute Discord Remote Bot Setup</b></summary>

1. **Create a Bot** in the **[Discord Developer Portal](https://discord.com/developers/applications)** → **New Application** → **Bot** tab.
   - Scroll to **Privileged Gateway Intents**, enable **`Message Content Intent`**, and click **Save Changes** *(required to read `!commands`)*.
   - Click **Reset Token** and copy your **Bot Token** (keep it private).
2. **Invite to Your Private Server** via **OAuth2 → URL Generator**:
   - **Scopes:** `bot`
   - **Permissions:** `View Channels`, `Send Messages`, `Read Message History`, `Attach Files` *(for `!ss`)*.
   - Open the generated URL and invite the bot to your private server.
3. **Grab Your IDs** (enable **User Settings → Advanced → Developer Mode** in Discord):
   - Right-click your private channel → **Copy Channel ID**.
   - Right-click your own profile → **Copy User ID**.
4. **Connect in StockFisch** → **Webhook** → **Remote Bot**:
   - Paste **Bot Token**, **Channel ID**, and **Your User ID**.
   - Click **Test Bot**, toggle **Enable Remote Control** ON, click **Save**, and send **`!help`** in Discord.

</details>

---

## ⌨️ Hotkeys

All hotkeys can be remapped anytime under **Settings → Hotkeys**.

| Default Key | Action |
| :---: | :--- |
| **`F1`** | Start / Stop macro |
| **`F3`** | Fix / refocus Roblox window |
| **`F4`** | Reload StockFisch |

---

## ❓ FAQ

<details>
<summary><b>How does Auto-Update work?</b></summary>

StockFisch checks the latest **GitHub Release** (cached for 5 minutes) and updates cleanly in place without touching your configs or profiles.

</details>

<details>
<summary><b>What does the Live Tracker collect?</b></summary>

StockFisch sends a locally generated random 32-hex ID and app version every 5 minutes to [`telemetry-worker/`](telemetry-worker/src/index.js) to count active and total users. It never collects IPs, Roblox usernames, HWIDs, or configs, and can be turned off anytime under **Settings → Anonymous Stats**.

</details>

<details>
<summary><b>Project Structure</b></summary>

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
├── ui/                   # Sidebar GUI, Liquid Glass components & popups
├── telemetry-worker/     # Open-source Cloudflare Worker + D1 user counter
├── library/              # Third-party AHK v2 libraries (JSON, HTTP, Discord)
└── tests/                # Standalone physics & controller test suites
```

</details>

---

## 📜 License & Credits

**StockFisch** is a modified fork of **[OpenMacro XTernal](https://github.com/termx3/OpenMacro-XTernal)** by [@anorexc](https://github.com/anorexc) and [@Invermatic1](https://github.com/Invermatic1).

- No-Memory Pixel Vision & Streamproof adapted from **[Benz-Fisch-Macro](https://github.com/benza505/Benz-Fisch-Macro)** (GPL-3.0).
- Background Mode uses the **[ViGEmBus](https://github.com/nefarius/ViGEmBus)** kernel IOCTL protocol by Nefarius Software Solutions e.U. (MIT).
- Terminus Kraken/Lamprey dodge fixes & Recommended Setup popup contributed by **[@prokiy](https://github.com/prokiy)** (PR #3 & PR #5).

Licensed under **AGPL-3.0-only** — see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE).

<p align="center">
  If StockFisch saved you hours of grinding, drop a ⭐ on GitHub or hop into the <a href="https://discord.gg/zt44dNKyhP"><b>Discord</b></a>!
</p>
