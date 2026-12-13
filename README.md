# xternal-but-kinda-better

A modified version of OpenMacro XTernal for Roblox Fisch with extra rod support, altar recharging, and reliability fixes — still 100% read-only memory based.

Built on top of [OpenMacro XTernal](https://github.com/termx3/OpenMacro-XTernal) ([@anorexc](https://github.com/anorexc) and [@Invermatic1](https://github.com/Invermatic1)).

---

## Features Added

- **Black Fairy Macro** (*More Features* tab)
  - Toggle it on to auto-hit the Shift timing minigame using memory reads (works with any skin and runs together with your `F1` start hotkey).
  - Tuned to stay accurate on both high-FPS and laggy/low-FPS PCs.
- **Halibut Harpoon Support**
  - Automatically detects the harpoon warning and moves the bar over to catch the progress boost while staying near the fish.
- **Altar Enchant (Master Switch)** (*More Features* tab)
  - Switch this on instead of fishing when standing at Keepers Altar and press `F1`.
  - Automatically opens your bag (`` ` ``), searches `enchant relic stack:>=100` (with fallback if you have smaller stacks), equips the highest-stacked Enchant Relic, enchants at the altar, and stops by itself once your rod is at maximum power.
- **Multi-Totem Support** (*More Features* & *Advanced Settings*)
  - Works with all hotbar totems (not just Aurora) and supports picking up to two totems (`Totem 1` + optional `Totem 2`) with `On Expire` or `Interval` mode.
- **Harpoon Auto-Pull & Spear Auto-Stab** (*More Features* tab)
  - Pure-memory detection for harpoon `PULL!` buttons (supports Standard 1-click and **Crystal Crasher** 2-click mode) and Spear Fishing left/right clicking while Roblox is focused.
- **Material UI & Customization** (*Settings* tab)
  - Redesigned dark Material UI with rounded cards, toggle switches, hover highlights, dark-themed inputs, native color picker, corner/surface styles, window opacity, Always on Top toggle, and 6 new themes (`Material Dark`, `Material Rose`, `Material Mint`, `Catppuccin`, `Tokyo Night`, `OLED Black`).
- **Fixes & Improvements**
  - Auto-recovers if a cast click drops instead of getting stuck casting.
  - Fixes `"You're not in Fisch yet"` when multiple Roblox processes are open, plus checks to prevent rare reel tracking drops.
  - Lighter background polling and auto-fitted window positioning for smaller/high-DPI screens.
  - App auto-update is disabled so upstream releases won't wipe custom changes (Roblox offsets still update automatically).

## How to Use
1. Install **AutoHotkey v2** (64-bit).
2. Download and **extract** the release zip into a folder (don't run it from inside the zip).
3. Run **`Main.ahk`**.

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
