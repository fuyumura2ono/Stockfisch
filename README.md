# xternal-but-kinda-better

**My personal fork of OpenMacro XTernal for Roblox Fisch — pure-memory, read-only, no external Python/OpenCV bloat.**

Built on top of [OpenMacro XTernal](https://github.com/termx3/OpenMacro-XTernal) (originally by [@anorexc](https://github.com/anorexc) and [@Invermatic1](https://github.com/Invermatic1)). All original AGPL-3.0 licensing and credits stay intact below.

---

## What I Added

### 1. Black Fairy Macro (Pure Memory, Skin-Independent)
- Added a **Black Fairy Macro** toggle in the **More Features** tab (saved automatically across restarts) that runs and stops alongside your main macro hotkey (`F1` by default).
- Reads `skillcheck > Indicator` and `PC_Shift` positions directly from `PlayerGui` memory (while filtering out `Burst`) instead of screen capture, so it works regardless of rod skin, resolution, or UI layout.
- Uses adaptive polling (`40 ms` idle -> `5 ms` during active skillchecks) with velocity lead prediction and crossing detection to hit dead-center on the target and only sends `LShift` while Roblox is focused.

### 2. Halibut Harpoon Minigame Support
- Added `Halibut Harpoon` rod recognition plus pure-memory tracking of `warningContainer` (`!`) and falling `harpoonContainer` nodes inside `reel > bar`.
- Automatically slides `playerbar` just far enough to overlap the harpoon drop zone while staying as close to `fish` as possible, then snaps straight back onto `fish` once the harpoons clear.
- Includes a lightweight `50 ms` fallback detector on the base controller so skinned Halibut Harpoons or multi-rod hotbars still catch harpoons automatically.

### 3. Altar Enchant Master Switch
- Added an **Altar Enchant (Master Switch)** toggle in **More Features** (mutually exclusive with Auto Appraise, just like a master mode switch).
- When switched on, pressing your start hotkey (`F1`) automatically equips Enchant Relics (opening inventory with `` ` ``, searching `enchant relic stack>=100` with fallback to `mutation:no enchant relic`, clicking and closing inventory), presses `E` at the Keepers Altar, clicks **Enchant Fishing Rod** / **Enchant**, and stops automatically from memory as soon as `"already at maximum power"` appears.

### 4. Reliability, Speed & Multi-PC Portability
- **Cast-hold stall fix:** Automatically detects dropped cast clicks (`1.2s` without the power bar appearing), releases, re-equips your rod, and re-casts instead of hanging in `CASTING`.
- **Lower CPU/lag:** Dirty-checked main UI status labels to avoid hundreds of redundant Win32 repaints per second, and throttled background stray-inventory (`150 ms`), altar (`50 ms`), and fallback UI tree scans.
- **Portable across PCs & DPI scaling:** Clamped main and Advanced Settings window spawn positions inside the active monitor work area so they don't clip off smaller (`1366x768` / `1280x720`) or `125%-150%` DPI laptop screens, guarded image loads, and kept everything strictly relative to `A_ScriptDir` / `%APPDATA%`.
- Updated the in-app **Changelog** tab with the changes.

## Setup (Any Windows PC)
1. Install **AutoHotkey v2** (64-bit).
2. Clone or download this folder anywhere on your PC.
3. Run `Main.ahk` (offsets auto-fetch on attach; user settings & configs store in `%APPDATA%\OpenMacro\XTernal`).

[OpenMacro Discord](https://discord.gg/openmacro)

---

## What is XTernal?

XTernal is a free, open source external macro for the Roblox game **Fisch**. Unlike traditional pixel search based macros, XTernal reads Roblox's internal memory directly making it more reliable, more consistent, and harder to desync from the game's actual state.

## What is OpenMacro?

OpenMacro is a software brand building automation tools for Roblox. XTernal is our free, open source offering for the community and is actively maintained.

## How does it work?

XTernal operates externally to Roblox, reading game memory to react to real ingame state rather than guessing based on timers or screen capture. This gives it a significant consistency advantage over traditional macro approaches.

## FAQ

**Q: Is XTernal free?**
A: Yes. XTernal is completely free and open-source under the AGPL-3.0 license.

**Q: Where can I get support?**
A: Join our [Discord server](https://discord.gg/openmacro) for help, updates, and the community.

**Q: What game does XTernal support?**
A: XTernal is built specifically for **Fisch** on Roblox.

---

## License & Copyright

Copyright © 2026 (@anorexc). All rights reserved except as expressly granted
below.

XTernal is licensed under the **GNU Affero General Public License, version 3.0
only (AGPL-3.0-only)** — see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE).

What this means:
- **You may** use, study, modify, and redistribute it, **provided** your version
  is also released under AGPL-3.0 with complete corresponding source.
- **AGPL §13:** if you run a modified version that users interact with over a
  network, you must make that version's complete source available to them.
- **You may NOT** incorporate this code into closed-source or proprietary
  software, or strip the copyright, license, or attribution notices.
- The `library/` directory contains third-party code under its own licenses;
  the above applies only to the original XTernal source (`Main.ahk`, `shared/`,
  `ui/`).

Removing the `LICENSE`/`NOTICE` files or in-file headers does not waive any
rights or place the code in the public domain. For any use not permitted by
AGPL-3.0, you must obtain separate written permission from the copyright holder.

Contributions are accepted under the [Contributor License Agreement](CLA.md);
see [`CONTRIBUTING.md`](CONTRIBUTING.md).

---

*XTernal is part of the OpenMacro product suite. For other tools, visit our Discord.*

---
