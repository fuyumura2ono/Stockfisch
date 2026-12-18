; SPDX-License-Identifier: AGPL-3.0-only
#Requires AutoHotkey v2.0

global CagePanel := 0
global CageBatch := 0
global CageKeyHeld := false

OpenCrabCages() {
    global CagePanel, Macro, USERPREFS, HOTKEYS, APPEARANCE
    if CagePanel {
        CagePanel.win.Show()
        return
    }
    if (Macro.cycleEnabled || Macro.phase != "OFF") {
        MsgBox("Stop the current macro before opening Crab Cages.", "StockFisch")
        return
    }
    pal := GetMaterialPalette(APPEARANCE)
    g := Gui("+AlwaysOnTop", "StockFisch | Crab Cages")
    g.BackColor := "0x" pal.bg
    ApplyMaterialWindowChrome(g, pal)
    g.SetFont("s10 c" pal.text, "Segoe UI")
    MaterialCard(g, 12, 10, 362, 240, "Auto Crab Cages", pal)
    g.AddText("x26 y44 w160 h20 c" pal.text " +Background" pal.surface, "Cages per batch")
    count := AddMaterialEdit(g, 214, 41, 140, 23, USERPREFS["crab_cage_count"], "Number Limit4", pal, pal.surface)
    g.AddText("x26 y76 w330 h40 c" pal.text " +Background" pal.surface, "Aim at nearby water. Cages are equipped from your hotbar or inventory. Stay within reach.")
    g.AddText("x26 y118 w330 h40 c" pal.subText " +Background" pal.surface, "Holds E once all cages are ready. Jumps every minute. Stops after one batch.")
    g.AddText("x26 y160 w330 h20 c" pal.text " +Background" pal.surface, HOTKEYS["start_macro"] " starts or stops cages while this panel is open.")
    status := g.AddText("x26 y182 w334 h21 c" pal.accent " +Background" pal.surface, "Ready")
    collect := button(g, "Collect now", 26, 211, {w: 136, h: 25, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    collect.Enabled := false
    collect.OnEvent("Click", RequestCageCollection)
    CagePanel := {win:g, count:count, status:status, collect:collect}
    g.OnEvent("Close", CloseCrabCages)
    g.OnEvent("Escape", CloseCrabCages)
    ApplyMaterialControlThemes(g, pal)
    g.Show("w386 h264")
}

RequestCageCollection(*) {
    global CageBatch, CagePanel
    if (!CageBatch || CageBatch.tracked.Count != CageBatch.goal)
        return
    CageBatch.manual := true
    CagePanel.collect.Enabled := false
    CagePanel.status.Text := "Focus Fisch to collect."
}

CloseCrabCages(*) {
    global CagePanel
    StopCrabCages("Stopped")
    CagePanel.win.Destroy()
    CagePanel := 0
}

ToggleCrabCages() {
    global CagePanel, CageBatch, Macro, USERPREFS, ROBLOX_INSTANCE
    if CageBatch {
        StopCrabCages("Stopped")
        return
    }
    count := Trim(CagePanel.count.Value)
    if (!RegExMatch(count, "^\d{1,4}$") || count < 1) {
        CagePanel.status.Text := "Enter a count from 1 to 9999."
        return
    }
    if (!WinActive("ahk_exe " ROBLOX_INSTANCE) || !EnsureRobloxReady(false, true) || !IsInFischGame()) {
        CagePanel.status.Text := "Focus Fisch and try again."
        return
    }
    folder := FindChildPath(GetWorkspaceRoot(), ["active", "crabcages"])
    if !folder {
        CagePanel.status.Text := "Cage folder unavailable. Try again in Fisch."
        return
    }
    USERPREFS["crab_cage_count"] := Integer(count)
    SaveSettingsFile()
    CagePanel.count.Enabled := false
    CagePanel.status.Text := "Placing cages..."
    UpdateMacroStatus("CRAB CAGES", "---", "---")
    Macro.phase := "CAGES"
    Macro.cycleEnabled := true
    CageBatch := {goal:Integer(count), folder:folder, tracked:Map(), before:0, clicked:0,
        equipAt:0, bag:0, nextAt:0, jumpAt:A_TickCount, collecting:false, lastChange:0, remaining:0, manual:false}
    SetTimer(CrabCageTick, 200)
}

ReleaseCageKey() {
    global CageKeyHeld
    if CageKeyHeld {
        SendInput("{e up}")
        CageKeyHeld := false
    }
}

StopCrabCages(message) {
    global CageBatch, CagePanel, Macro
    SetTimer(CrabCageTick, 0)
    ReleaseCageKey()
    if !CageBatch
        return
    CageBatch := 0
    Macro.cycleEnabled := false
    Macro.phase := "OFF"
    if CagePanel {
        CagePanel.collect.Enabled := false
        CagePanel.count.Enabled := true
        CagePanel.status.Text := message
    }
}

CrabCageTick() {
    global CageBatch, CagePanel, ROBLOX_INSTANCE
    b := CageBatch
    if !b
        return
    try {
        if (!IsMemoryReady() || !IsInFischGame() || !IsCachedPath(b.folder, GetWorkspaceRoot(), ["active","crabcages"])) {
            StopCrabCages("Fisch disconnected. Batch stopped.")
            return
        }
        focused := GetFocusedTextBox()
        if (!WinActive("ahk_exe " ROBLOX_INSTANCE) || CameraDragActive()
            || (focused && (!b.bag || focused != b.bag.box))) {
            ReleaseCageKey()
            CagePanel.status.Text := "Paused. Focus Fisch and close chat."
            b.lastChange := A_TickCount
            return
        }
        now := A_TickCount
        if b.bag {
            UpdateCageInventory(b, now)
            return
        }
        if GetOpenInventory() {
            ReleaseCageKey()
            CagePanel.status.Text := "Close inventory to resume."
            return
        }
        if (now - b.jumpAt >= 60000) {
            b.jumpAt := now
            SendInput("{Space down}")
            Sleep(50)
            SendInput("{Space up}")
            b.nextAt := now + 900
        }
        if (now < b.nextAt || CageBatch != b)
            return
        cages := Map()
        for addr in ReadChildren(b.folder)
            if (ReadInstanceName(addr) = "Crab Cage")
                cages[addr] := true
        if (CageBatch != b)
            return
        if (b.tracked.Count < b.goal)
            PlaceCrabCage(b, cages, now)
        else
            CollectCrabCages(b, cages, now)
    } catch as err {
        StopCrabCages("Stopped: " err.Message)
    }
}

PlaceCrabCage(b, cages, now) {
    global CagePanel, CageBatch, ROBLOX_INSTANCE
    if b.before {
        added := 0
        for addr in cages {
            if b.before.Has(addr)
                continue
            if added {
                StopCrabCages("Multiple new cages detected. Check the water.")
                return
            }
            added := addr
        }
        if !added {
            if (now - b.clicked > 5000)
                StopCrabCages("Placement not confirmed. Check aim and stock.")
            return
        }
        b.tracked[added] := true
        b.before := 0
        b.equipAt := 0
        b.nextAt := now + 600
        if (b.tracked.Count = b.goal)
            CagePanel.collect.Enabled := true
        CagePanel.status.Text := "Placed " b.tracked.Count "/" b.goal
        return
    }
    if (GetEquippedToolName() != "Crab Cage") {
        if b.equipAt {
            if (now - b.equipAt > 3000)
                StopCrabCages("Could not equip Crab Cage.")
            return
        }
        key := GetHotbarItemSlotKey("Crab Cage")
        if !RegExMatch(key, "^(10|[0-9])$") {
            StartCageInventory(b, now, true)
            return
        }
        b.equipAt := now
        if (b = CageBatch && WinActive("ahk_exe " ROBLOX_INSTANCE))
            SelectHotbarSlot(key)
        return
    }
    if (b != CageBatch || !WinActive("ahk_exe " ROBLOX_INSTANCE) || CameraDragActive())
        return
    b.before := cages
    b.clicked := now
    Click()
}

CageReady(addr) {
    global OFFSETS
    if (!OFFSETS.Has("CageAction") || !OFFSETS.Has("CageEnabled"))
        return false
    prompt := FindChildPath(addr, ["PromptHolder", "Prompt"])
    if (!prompt || !ReadByte(prompt + OFFSETS["CageEnabled"]))
        return false
    action := Trim(ReadString(prompt + OFFSETS["CageAction"]))
    ; Empty cages also have enabled prompts, but their action is Retrieve.
    return action = "Claim"
}

CollectCrabCages(b, cages, now) {
    global CagePanel, CageBatch, CageKeyHeld, ROBLOX_INSTANCE
    remaining := 0, ready := 0
    for addr in b.tracked {
        if !cages.Has(addr)
            continue
        remaining++
        if (b.manual || CageReady(addr))
            ready++
    }
    if (b != CageBatch)
        return
    if (!b.collecting && remaining != b.goal) {
        StopCrabCages("A cage disappeared before collection.")
        return
    }
    if (!remaining) {
        StopCrabCages("Finished " b.goal " cages.")
        return
    }
    ; Equipping a cage suppresses the nearby interaction prompts.
    if (GetEquippedToolName() = "Crab Cage") {
        ReleaseCageKey()
        key := GetHotbarItemSlotKey("Crab Cage")
        if !RegExMatch(key, "^(10|[0-9])$") {
            StartCageInventory(b, now, false)
            return
        }
        if (b = CageBatch && WinActive("ahk_exe " ROBLOX_INSTANCE))
            SelectHotbarSlot(key)
        b.nextAt := now + 1000
        return
    }
    if (ready != remaining) {
        ReleaseCageKey()
        CagePanel.status.Text := "Ready " ready "/" remaining " - waiting for all cages"
        b.nextAt := now + 800
        return
    }
    ; A new prompt may require a fresh E press after the previous one vanishes.
    if (b.collecting && b.remaining != remaining) {
        ReleaseCageKey()
        b.remaining := remaining
        b.lastChange := now
        return
    }
    if (!b.collecting || b.remaining != remaining) {
        b.remaining := remaining
        b.lastChange := now
    }
    if (now - b.lastChange > 15000) {
        StopCrabCages("No collection progress. Move closer to cages.")
        return
    }
    if (b != CageBatch || !WinActive("ahk_exe " ROBLOX_INSTANCE) || CameraDragActive())
        return
    b.collecting := true
    CagePanel.collect.Enabled := false
    CagePanel.status.Text := "Collecting - " remaining " left"
    if !CageKeyHeld {
        Critical("On")
        try {
            if (b = CageBatch && WinActive("ahk_exe " ROBLOX_INSTANCE)) {
                CageKeyHeld := true
                SendInput("{e down}")
            }
        } finally {
            Critical("Off")
        }
    }
}


; Keep the inventory key local to cages. SC029 is the backtick key.
StartCageInventory(b, now, equip) {
    global CageBatch, CagePanel, ROBLOX_INSTANCE
    if (b != CageBatch || !WinActive("ahk_exe " ROBLOX_INSTANCE) || GetFocusedTextBox())
        return
    prev := A_CoordModeMouse
    CoordMode("Mouse", "Client")
    try MouseGetPos(&x, &y)
    finally CoordMode("Mouse", prev)
    b.bag := {step:"open", since:now, box:0, equip:equip, x:x, y:y, error:""}
    CagePanel.status.Text := "Searching inventory for Crab Cage..."
    if !GetOpenInventory()
        SendInput("{SC029}")
}

UpdateCageInventory(b, now) {
    global CageBatch, CagePanel, ROBLOX_INSTANCE
    bag := b.bag
    inv := GetOpenInventory()
    if (b != CageBatch || !WinActive("ahk_exe " ROBLOX_INSTANCE))
        return
    if (bag.step = "close") {
        if inv {
            if (now - bag.since > 3000)
                StopCrabCages("Inventory did not close. Check backtick.")
            return
        }
        prev := A_CoordModeMouse
        CoordMode("Mouse", "Client")
        try MouseMove(bag.x, bag.y, 0)
        finally CoordMode("Mouse", prev)
        b.bag := 0
        b.nextAt := now + 400
        if (bag.error != "")
            StopCrabCages(bag.error)
        else
            CagePanel.status.Text := bag.equip ? "Placing cages..." : "Waiting for catches..."
        return
    }
    if (now - bag.since > 4000) {
        why := bag.step = "pick" ? "Crab Cage not found in inventory." : "Cage inventory timed out: " bag.step
        FinishCageInventory(b, why)
        return
    }
    if (!inv && bag.step != "open" && bag.step != "verify") {
        FinishCageInventory(b, "Inventory closed during search.")
        return
    }
    switch bag.step {
        case "open":
            if !inv
                return
            box := FindChildPath(inv, ["Topbar", "Search", "TextBox"])
            if (!box || !ClickGuiObject(box))
                return
            bag.box := box
            bag.step := "focus"
        case "focus":
            if (GetFocusedTextBox() != bag.box)
                return
            bag.keys := BuildAltarSearchKeys("crab cage")
            bag.step := "type"
        case "type":
            if (GetFocusedTextBox() != bag.box)
                return
            ; Fisch can drop pasted text. Check focus again before each key.
            key := bag.keys.RemoveAt(1)
            if key.HasOwnProp("text")
                SendText(key.text)
            else
                SendInput(key.keys)
            if !bag.keys.Length
                bag.step := "submit"
        case "submit":
            if (GetFocusedTextBox() = bag.box)
                ReleaseFocusedTextBox()
            bag.step := "pick"
        case "pick":
            container := FindChildByName(inv, "itemContainer")
            if (!container || GetFocusedTextBox())
                return
            for tile in ReadShownInventoryTiles(container) {
                if (tile.name != "Crab Cage")
                    continue
                if (b != CageBatch || !WinActive("ahk_exe " ROBLOX_INSTANCE) || CameraDragActive())
                    return
                if !ClickInventoryTile(tile.addr, container)
                    return
                bag.step := "verify"
                break
            }
            if (bag.step = "pick")
                return
        case "verify":
            if ((GetEquippedToolName() = "Crab Cage") != bag.equip)
                return
            FinishCageInventory(b)
    }
    bag.since := now
}

FinishCageInventory(b, message := "") {
    global CageBatch, ROBLOX_INSTANCE
    bag := b.bag
    bag.error := message
    bag.step := "close"
    bag.since := A_TickCount
    if (bag.box && GetFocusedTextBox() = bag.box)
        ReleaseFocusedTextBox()
    if (b = CageBatch && WinActive("ahk_exe " ROBLOX_INSTANCE) && !GetFocusedTextBox() && GetOpenInventory())
        SendInput("{SC029}")
}
