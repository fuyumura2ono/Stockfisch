; SPDX-License-Identifier: AGPL-3.0-only
#Requires AutoHotkey v2.0

global EggPanel := 0
global EggBatch := 0

OpenAutoEgg() {
    global EggPanel, Macro, HOTKEYS, APPEARANCE
    if EggPanel {
        EggPanel.win.Show()
        return
    }
    if (Macro.cycleEnabled || Macro.phase != "OFF") {
        MsgBox("Stop the current macro before opening Auto Egg Opener.", "StockFisch")
        return
    }
    pal := GetMaterialPalette(APPEARANCE)
    g := Gui("+AlwaysOnTop", "StockFisch | Auto Egg Opener")
    g.BackColor := "0x" pal.bg
    ApplyMaterialWindowChrome(g, pal)
    g.SetFont("s9 c" pal.text, "Segoe UI")
    MaterialCard(g, 12, 10, 362, 314, "Auto Egg Opener", pal, -1, -1, true)

    g.AddText("x26 y44 w120 h20 c" pal.subText " +Background" pal.surface, "Egg filter")
    filterEdit := AddMaterialEdit(g, 154, 41, 200, 22, "egg", "", pal, pal.surface)

    g.AddText("x26 y74 w120 h20 c" pal.subText " +Background" pal.surface, "Max to open (0=all)")
    countEdit := AddMaterialEdit(g, 154, 71, 200, 22, "0", "Number Limit4", pal, pal.surface)

    g.AddText("x26 y104 w120 h20 c" pal.subText " +Background" pal.surface, "Open delay (ms)")
    delayEdit := AddMaterialEdit(g, 154, 101, 200, 22, "1050", "Number Limit5", pal, pal.surface)

    g.AddText("x26 y132 w328 h32 c" pal.subText " +Background" pal.surface, "Selects an egg, closes bag, clicks to open, then repeats. Type 'kraken egg' or leave 'egg' for all.")
    g.AddText("x26 y168 w328 h18 c" pal.text " +Background" pal.surface, HOTKEYS["start_macro"] " starts or stops while this panel is open.")
    status := g.AddText("x26 y188 w236 h20 c" pal.accent " +Background" pal.surface, "Ready")
    status.SetFont("s9 bold")
    logLink := g.AddText("x270 y188 w84 h20 Right c" pal.subText " +Background" pal.surface, "Open log")
    logLink.SetFont("s8 underline")
    logLink.OnEvent("Click", OpenAutoEggLog)

    rewardBox := g.AddEdit("x26 y212 w328 h96 ReadOnly Multi VScroll -WantReturn c" pal.text " Background" pal.inputBg, "")
    rewardBox.SetFont("s8", "Consolas")

    EggPanel := {win: g, filter: filterEdit, count: countEdit, delay: delayEdit, status: status, log: rewardBox}
    g.OnEvent("Close", CloseAutoEgg)
    g.OnEvent("Escape", CloseAutoEgg)
    ApplyMaterialControlThemes(g, pal)
    g.Show("w386 h336")
}

GetAutoEggLogPath() {
    global APPDATA_DIR
    return APPDATA_DIR "\egg_rewards.log"
}

OpenAutoEggLog(*) {
    path := GetAutoEggLogPath()
    if !FileExist(path)
        FileAppend("", path, "UTF-8")
    try Run('notepad.exe "' path '"')
}

IsEggRewardText(text) {
    clean := Trim(RegExReplace(text, "\s+", " "))
    if (clean = "" || StrLen(clean) < 4)
        return false
    low := StrLower(clean)
    if (InStr(low, "doing this too fast") || RegExMatch(clean, "^\d+(:\d+)+$"))
        return false
    ; Skip the HUD wallet counter (e.g. "404,845,713 C$").
    if (RegExMatch(clean, "^[\d,]+\s*C\$$"))
        return false
    if (RegExMatch(low, "^received\s+"))
        return true
    return RegExMatch(low, "truffle worm|cosmetic case|skin crate|king of the kraken|blubbernaut") ? true : false
}

ParseEggReward(text) {
    clean := Trim(RegExReplace(text, "[!]+$", ""))
    clean := Trim(RegExReplace(clean, "^(?i)received\s+", ""))
    clean := Trim(RegExReplace(clean, "\s+", " "))
    if (RegExMatch(clean, "^(?:[x×]?\s*([\d,]+)\s*[x×]?)\s+(.+)$", &m)) {
        qty := Integer(StrReplace(m[1], ","))
        item := Trim(m[2])
        if (qty > 0 && item != "")
            return {name: item, qty: qty}
    }
    return {name: clean, qty: 1}
}

FormatEggRewardTotals(counts) {
    out := ""
    for item, qty in counts
        out .= item " x" qty "`r`n"
    return out
}

AppendAutoEggReward(batch, eggName, text) {
    global EggPanel
    if !IsEggRewardText(text)
        return
    clean := Trim(RegExReplace(text, "\s+", " "))
    parsed := ParseEggReward(clean)
    batch.rewardCounts[parsed.name] := batch.rewardCounts.Get(parsed.name, 0) + parsed.qty
    stamp := FormatTime(, "yyyy-MM-dd HH:mm:ss")
    try FileAppend("[" stamp "] " eggName " -> " parsed.name " x" parsed.qty "`r`n", GetAutoEggLogPath(), "UTF-8")
    if EggPanel {
        try EggPanel.log.Value := FormatEggRewardTotals(batch.rewardCounts)
    }
}

SnapshotEggNotifLabels() {
    seen := Map()
    try {
        pg := FindPlayerGui()
        if (!pg)
            return seen
        for root in ReadChildren(pg) {
            try {
                switch ReadInstanceName(root) {
                    case "hud", "notifications", "toasts", "announcements":
                        CollectEggNotifLabels(root, 0, 5, seen)
                }
            }
        }
    }
    return seen
}

CollectEggNotifLabels(node, depth, maxDepth, seen) {
    global OFFSETS
    if (depth > maxDepth)
        return
    if (depth > 0 && OFFSETS.Has("FrameVisible") && !ReadByte(node + OFFSETS["FrameVisible"]))
        return
    cls := ReadClassName(node)
    if (cls = "TextLabel") {
        clean := Trim(RegExReplace(ReadGuiText(node), "<[^>]+>"))
        if (StrLen(clean) >= 3 && StrLen(clean) <= 180)
            seen[clean] := true
        return
    }
    if (cls != "ScreenGui" && cls != "Frame" && cls != "CanvasGroup" && cls != "ScrollingFrame" && cls != "Folder")
        return
    for ch in ReadChildren(node)
        CollectEggNotifLabels(ch, depth + 1, maxDepth, seen)
}

CloseAutoEgg(*) {
    global EggPanel
    StopAutoEgg("Stopped")
    EggPanel.win.Destroy()
    EggPanel := 0
}

ToggleAutoEgg() {
    global EggPanel, EggBatch, Macro, ROBLOX_INSTANCE
    if EggBatch {
        StopAutoEgg("Stopped (opened " EggBatch.opened ").")
        return
    }
    filter := StrLower(Trim(EggPanel.filter.Value))
    if (filter = "") {
        EggPanel.status.Text := "Enter an egg name or 'egg'."
        return
    }
    goalStr := Trim(EggPanel.count.Value)
    goal := (goalStr = "" || !RegExMatch(goalStr, "^\d{1,4}$")) ? 0 : Integer(goalStr)
    delayStr := Trim(EggPanel.delay.Value)
    delayMs := (delayStr = "" || !RegExMatch(delayStr, "^\d{1,5}$")) ? 700 : Max(200, Integer(delayStr))

    if (!WinActive("ahk_exe " ROBLOX_INSTANCE) || !EnsureRobloxReady(false, true) || !IsInFischGame()) {
        EggPanel.status.Text := "Focus Fisch and try again."
        return
    }
    EggPanel.filter.Enabled := false
    EggPanel.count.Enabled := false
    EggPanel.delay.Enabled := false
    EggPanel.status.Text := "Starting..."
    UpdateMacroStatus("AUTO EGGS", "---", "---")
    Macro.phase := "EGGS"
    Macro.cycleEnabled := true
    EggBatch := {
        filter: filter,
        goal: goal,
        delayMs: delayMs,
        opened: 0,
        step: "open_bag",
        since: A_TickCount,
        box: 0,
        keys: [],
        pickedName: "",
        typedOnce: false,
        emptyScans: 0,
        preLabels: Map(),
        loggedThisEgg: Map(),
        rewardCounts: Map()
    }
    if EggPanel
        EggPanel.log.Value := ""
    SetTimer(AutoEggTick, 120)
}

StopAutoEgg(message := "Stopped") {
    global EggBatch, EggPanel, Macro
    SetTimer(AutoEggTick, 0)
    if !EggBatch
        return
    if (EggBatch.rewardCounts.Count > 0) {
        summary := FormatEggRewardTotals(EggBatch.rewardCounts)
        try FileAppend("--- Summary (" EggBatch.opened " eggs) ---`r`n" summary "`r`n", GetAutoEggLogPath(), "UTF-8")
        if EggPanel
            try EggPanel.log.Value := summary
    }
    EggBatch := 0
    Macro.cycleEnabled := false
    Macro.phase := "OFF"
    UpdateMacroStatus("OFF", "---", "---")
    if EggPanel {
        EggPanel.filter.Enabled := true
        EggPanel.count.Enabled := true
        EggPanel.delay.Enabled := true
        EggPanel.status.Text := message
    }
}

AutoEggTick() {
    global EggBatch, EggPanel, ROBLOX_INSTANCE
    b := EggBatch
    if !b
        return
    try {
        if (!IsMemoryReady() || !IsInFischGame()) {
            StopAutoEgg("Fisch disconnected.")
            return
        }
        if !WinActive("ahk_exe " ROBLOX_INSTANCE)
            return

        now := A_TickCount
        inv := GetOpenInventory()

        switch b.step {
            case "open_bag":
                if (b.goal > 0 && b.opened >= b.goal) {
                    StopAutoEgg("Done! Opened " b.opened " egg(s).")
                    return
                }
                if !inv {
                    SendInput("{SC029}")
                    b.since := now
                    b.step := "wait_bag"
                    EggPanel.status.Text := "Opening bag (" b.opened " opened)..."
                    return
                }
                ; Reuse current search text if already searched.
                if (b.typedOnce) {
                    b.step := "pick"
                    b.since := now
                    b.emptyScans := 0
                    return
                }
                b.step := "click_search"
                b.since := now

            case "wait_bag":
                if inv {
                    b.step := b.typedOnce ? "pick" : "click_search"
                    b.since := now
                    b.emptyScans := 0
                } else if (now - b.since > 2500) {
                    SendInput("{SC029}")
                    b.since := now
                }

            case "click_search":
                if !inv {
                    b.step := "open_bag"
                    return
                }
                box := FindChildPath(inv, ["Topbar", "Search", "TextBox"])
                if (!box) {
                    if (now - b.since > 3000)
                        StopAutoEgg("Inventory search box not found.")
                    return
                }
                curTxt := StrLower(Trim(ReadGuiText(box)))
                if (curTxt = b.filter) {
                    if (GetFocusedTextBox() = box)
                        ReleaseFocusedTextBox()
                    b.typedOnce := true
                    b.step := "pick"
                    b.emptyScans := 0
                    b.since := now
                    return
                }
                if !ClickGuiObject(box)
                    return
                b.box := box
                b.step := "focus_search"
                b.since := now

            case "focus_search":
                if (GetFocusedTextBox() != b.box) {
                    if (now - b.since > 2000)
                        b.step := "click_search"
                    return
                }
                SendInput("^a{BackSpace}")
                b.keys := BuildAltarSearchKeys(b.filter)
                b.step := "type_search"
                b.since := now

            case "type_search":
                if (GetFocusedTextBox() != b.box) {
                    b.step := "click_search"
                    return
                }
                if (b.keys.Length) {
                    key := b.keys.RemoveAt(1)
                    if key.HasOwnProp("text")
                        SendText(key.text)
                    else
                        SendInput(key.keys)
                    b.since := now
                    return
                }
                ReleaseFocusedTextBox()
                b.typedOnce := true
                b.emptyScans := 0
                b.step := "pick"
                b.since := now

            case "pick":
                if !inv {
                    b.step := "open_bag"
                    return
                }
                if GetFocusedTextBox() {
                    ReleaseFocusedTextBox()
                    return
                }
                container := FindChildByName(inv, "itemContainer")
                if !container
                    return
                picked := false
                for tile in ReadShownInventoryTiles(container) {
                    tName := StrLower(Trim(tile.name))
                    if (tName = "" || !InStr(tName, b.filter))
                        continue
                    if (CameraDragActive())
                        return
                    if !ClickInventoryTile(tile.addr, container)
                        return
                    b.pickedName := tile.name
                    b.step := "wait_equip"
                    b.since := now
                    EggPanel.status.Text := "Selecting " tile.name "..."
                    picked := true
                    break
                }
                if !picked {
                    b.emptyScans += 1
                    if (b.emptyScans >= 6)
                        StopAutoEgg("Done! Opened " b.opened " egg(s).")
                }

            case "wait_equip":
                eq := StrLower(Trim(GetEquippedToolName()))
                if (InStr(eq, b.filter) || (now - b.since > 900)) {
                    b.step := "close_bag"
                    b.since := now
                    if inv
                        SendInput("{SC029}")
                }

            case "close_bag":
                if inv {
                    if (now - b.since > 2000) {
                        SendInput("{SC029}")
                        b.since := now
                    }
                    return
                }
                b.step := "use_egg"
                b.since := now + 100

            case "use_egg":
                if (now < b.since)
                    return
                if CameraDragActive()
                    return
                b.preLabels := SnapshotEggNotifLabels()
                b.loggedThisEgg := Map()
                MoveCursorToGameCentre()
                Sleep(40)
                Click()
                b.opened += 1
                EggPanel.status.Text := "Opened " b.opened (b.goal > 0 ? "/" b.goal : "") " (" b.pickedName ")"
                UpdateMacroStatus("AUTO EGGS (" b.opened ")", "---", "---")
                b.step := "cooldown"
                b.since := A_TickCount + b.delayMs

            case "cooldown":
                curLabels := SnapshotEggNotifLabels()
                for lbl in curLabels {
                    if (!b.preLabels.Has(lbl) && !b.loggedThisEgg.Has(lbl)) {
                        b.loggedThisEgg[lbl] := true
                        AppendAutoEggReward(b, b.pickedName, lbl)
                    }
                }
                if (now < b.since)
                    return
                b.step := "open_bag"
                b.since := now
        }
    } catch as err {
        StopAutoEgg("Error: " err.Message)
    }
}
