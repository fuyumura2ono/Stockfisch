; ============================================================================
;  OpenMacro XTernal
;  SPDX-License-Identifier: AGPL-3.0-only
;  SPDX-FileCopyrightText: (c) 2026 OpenMacro XTernal (@anorexc)
;
;  Copyright (c) 2026 (@anorexc).
;  Licensed under the GNU Affero General Public License, version 3.0 ONLY.
;  Full terms: see the LICENSE file in the project root, or
;  https://www.gnu.org/licenses/agpl-3.0.txt
;
;  IF NO LICENSE FILE ACCOMPANIES THIS SOURCE, IT WAS REMOVED IN VIOLATION OF
;  THE LICENSE. Its absence does NOT place this code in the public domain and
;  does NOT waive any rights. This file remains copyrighted and AGPL-licensed.
; ============================================================================
#Requires AutoHotkey v2.0

global ROD_DATA_DIR := APPDATA_DIR "\rod-data"
global ROD_RECORDER_MAX_SAMPLES := 4000
global ROD_RECORDER_BAR_FALLBACK_WIDTH := 0.20
global ROD_RECORDER_ERR_DEADZONE := 0.005
global ROD_RECORDER_MAX_CATCHES_PER_FILE := 50

global g_RodRecSession := ""
global g_RodRecFilePath := ""
global g_RodRecCast := ""
global g_RodRecCatchJsons := []
global g_RodRecFilePart := 0
global g_RodRecLastStamp := ""
global RodRecorderStatusText := ""

IsRodRecorderEnabled() {
    global USERPREFS
    return USERPREFS.Has("rod_recorder_enabled") && USERPREFS["rod_recorder_enabled"]
}

ShouldRecordRodData() {
    return IsRodRecorderEnabled() || (IsTerminusModeRuntimeEnabled() && IsTerminusAutoSpamEnabled())
}

SetRodRecorderEnabled(enabled) {
    global USERPREFS, SETTINGS

    val := enabled ? 1 : 0
    USERPREFS["rod_recorder_enabled"] := val
    SETTINGS["user"]["rod_recorder_enabled"] := val
    SaveSettingsFile()
    if (!val)
        ResetRodRecorderBuffers()
    UpdateRodRecorderStatusUi()
}

OpenRodDataFolder() {
    EnsureRodDataDir()
    Run("explorer.exe `"" ROD_DATA_DIR "`"")
}

ExportRodList(*) {
    global ROD_DATA_DIR, ROBLOX_INSTANCE

    if (!IsMemoryReady() || !IsInFischGame()) {
        MsgBox("Attach to Fisch first before exporting your rod list.", "Export Rods")
        return
    }

    found := Map()
    skip := Map("unequip", 1, "equip", 1, "baits", 1, "bobbers", 1, "lanterns", 1, "accessories", 1)
    addBracketOrText(raw) {
        t := Trim(NormalizeRodDisplayText(raw))
        if (t = "")
            return false
        if (RegExMatch(t, "^\[([^\[\]]+)\]$", &m)) {
            name := Trim(m[1])
            key := StrLower(name)
            if (name != "" && StrLen(name) <= 48 && !skip.Has(key)) {
                isNew := !found.Has(key)
                found[key] := name
                return isNew
            }
        }
        return false
    }
    scanRodScrollFrame(sf) {
        s2 := [sf]
        v2 := 0
        added := 0
        while (s2.Length && v2 < 50000) {
            n := s2.Pop()
            v2 += 1
            c := ReadClassName(n)
            if (c = "TextLabel" || c = "TextButton") {
                nmLow := StrLower(ReadInstanceName(n))
                if (InStr(nmLow, "enchant") || InStr(nmLow, "bait") || InStr(nmLow, "skin") || InStr(nmLow, "mutat"))
                    continue
                if (addBracketOrText(ReadGuiText(n)))
                    added += 1
            } else if (c = "Frame" || c = "ImageLabel" || c = "ImageButton" || c = "CanvasGroup" || c = "ScrollingFrame") {
                for ch in ReadChildren(n)
                    s2.Push(ch)
            }
        }
        return { added: added, visited: v2 }
    }
    addIfRod(text) {
        name := ExtractPureRodName(text)
        if (name != "")
            found[StrLower(name)] := name
    }

    debugLines := ""
    rodSf := 0
    rodSfArea := 0
    try {
        pg := FindPlayerGui()
        if (pg) {
            for top in ReadChildren(pg) {
                topName := ReadInstanceName(top)
                topLow := StrLower(topName)
                if (topLow = "chat" || topLow = "bubblechat" || topLow = "freecam" || topLow = "topbar" || topLow = "reel")
                    continue
                if (!IsTopGuiVisible(top))
                    continue
                rodLists := []
                isRodGui := false
                stack := [top]
                visited := 0
                while (stack.Length && visited < 20000) {
                    node := stack.Pop()
                    visited += 1
                    cls := ReadClassName(node)
                    if (cls = "TextLabel" || cls = "TextButton" || cls = "TextBox") {
                        txt := Trim(ReadGuiText(node))
                        if (InStr(txt, "Fishing Rods") || InStr(txt, "Search Rods"))
                            isRodGui := true
                        continue
                    }
                    if (cls = "ScrollingFrame") {
                        if (ReadGuiObjectVisible(node))
                            rodLists.Push(node)
                        continue
                    }
                    if (cls = "Frame" || cls = "CanvasGroup" || cls = "ImageLabel" || cls = "ImageButton" || cls = "ScreenGui") {
                        if (cls != "ScreenGui" && !ReadGuiObjectVisible(node))
                            continue
                        for ch in ReadChildren(node)
                            stack.Push(ch)
                    }
                }
                if (isRodGui) {
                    debugLines .= "rodGui=" topName " lists=" rodLists.Length "`n"
                    for sf in rodLists {
                        sfName := StrLower(ReadInstanceName(sf))
                        sfParent := ReadParent(sf)
                        sfParName := sfParent ? StrLower(ReadInstanceName(sfParent)) : ""
                        sfPath := sfParName "/" sfName
                        if (RegExMatch(sfPath, "(bait|bobber|lantern|accessor|skin|crate)")) {
                            debugLines .= "  SKIP sf=" sfPath "`n"
                            continue
                        }
                        sb := ReadGuiBounds(sf)
                        sArea := sb ? (sb.w * sb.h) : 0
                        if (sArea > rodSfArea) {
                            rodSf := sf
                            rodSfArea := sArea
                        }
                        res := scanRodScrollFrame(sf)
                        debugLines .= "  sf=" sfPath " area=" Round(sArea) " initial_added=" res.added " visited=" res.visited "`n"
                    }
                }
            }
        }

        ; Auto-scroll the Fishing Rods grid to capture virtualized/off-screen tiles.
        if (rodSf) {
            b := ReadGuiBounds(rodSf)
            if (b && b.w > 40 && b.h > 40) {
                if (WinExist("ahk_exe " ROBLOX_INSTANCE)) {
                    prevMouseMode := A_CoordModeMouse
                    CoordMode("Mouse", "Screen")
                    try {
                        WinActivate("ahk_exe " ROBLOX_INSTANCE)
                        WinWaitActive("ahk_exe " ROBLOX_INSTANCE, , 0.8)
                        Sleep(140)
                        pt := GuiToScreen(b.x + b.w / 2, b.y + b.h / 2)
                        if (!IsObject(pt))
                            throw Error("Could not map ScrollingFrame bounds to screen.")
                        cx := Round(pt[1])
                        cy := Round(pt[2])
                        MouseMove(cx, cy, 0)
                        Sleep(30)
                        MouseMove(cx + 1, cy, 0)
                        Sleep(30)
                        MouseMove(cx, cy, 0)
                        Sleep(90)
                        ; Jump to the top first so mid-list scrolls never miss earlier rods.
                        Loop 8 {
                            SendInput("{WheelUp 10}")
                            Sleep(45)
                        }
                        Sleep(150)
                        scanRodScrollFrame(rodSf)
                        ; Scroll down until 6 consecutive steps add 0 new rods (or 60 steps max).
                        idle := 0
                        steps := 0
                        while (steps < 60 && idle < 6) {
                            steps += 1
                            MouseMove(cx, cy, 0)
                            SendInput("{WheelDown 5}")
                            Sleep(160)
                            res := scanRodScrollFrame(rodSf)
                            idle := (res.added > 0) ? 0 : (idle + 1)
                        }
                    } finally {
                        CoordMode("Mouse", prevMouseMode)
                    }
                    debugLines .= "  autoscroll steps=" steps " total=" found.Count "`n"
                }
            }
        }

        ; Fallback: hotbar, backpack, and equipped tool.
        localPlayer := GetLocalPlayer()
        if (localPlayer) {
            backpack := FindChildByName(localPlayer, "Backpack")
            if (backpack) {
                for ch in ReadChildren(backpack) {
                    if (ReadClassName(ch) = "Tool")
                        addIfRod(ReadInstanceName(ch))
                }
            }
            char := GetCharacterModel()
            if (char) {
                for ch in ReadChildren(char) {
                    if (ReadClassName(ch) = "Tool")
                        addIfRod(ReadInstanceName(ch))
                }
            }
        }
        hotbar := GetHotbarGui()
        if (hotbar) {
            for slot in ReadChildren(hotbar) {
                if (ReadInstanceName(slot) != "ItemTemplate")
                    continue
                nm := FindChildByName(slot, "ItemName")
                if (nm)
                    addIfRod(ReadGuiText(nm))
            }
        }
    } catch as err {
        MsgBox("Failed to read rods: " err.Message, "Export Rods")
        return
    }

    if (debugLines != "") {
        EnsureRodDataDir()
        FileAppend(FormatTime(, "yyyy-MM-dd HH:mm:ss") "`n" debugLines, ROD_DATA_DIR "\export_rods_debug.log", "UTF-8")
    }

    if (found.Count = 0) {
        MsgBox("No rods detected. Open the Fishing Rods tab in your Equipment Bag in Fisch and try again.", "Export Rods")
        return
    }

    names := []
    for _, v in found
        names.Push(v)
    rawList := ""
    for i, n in names
        rawList .= (i > 1 ? "`n" : "") n
    sortedList := Sort(rawList, "C")

    EnsureRodDataDir()
    outPath := ROD_DATA_DIR "\rod_list.txt"
    f := FileOpen(outPath, "w", "UTF-8-RAW")
    f.Write(sortedList "`n")
    f.Close()
    A_Clipboard := sortedList

    MsgBox("Exported " names.Length " rod(s) to:`n" outPath "`n`nAlso copied to clipboard.", "Export Rods")
}

GetUserDownloadsDir() {
    guid := Buffer(16, 0)
    if (DllCall("ole32\CLSIDFromString", "WStr", "{374DE290-123F-4565-9164-39C4925E467A}", "Ptr", guid.Ptr) = 0) {
        pPath := 0
        if (DllCall("shell32\SHGetKnownFolderPath", "Ptr", guid.Ptr, "UInt", 0, "Ptr", 0, "Ptr*", &pPath) = 0 && pPath) {
            dir := StrGet(pPath, "UTF-16")
            DllCall("ole32\CoTaskMemFree", "Ptr", pPath)
            if (dir != "")
                return dir
        }
    }
    return EnvGet("USERPROFILE") "\Downloads"
}

ExportInventoryList(*) {
    global ROBLOX_INSTANCE

    if (!IsMemoryReady() || !IsInFischGame()) {
        MsgBox("Attach to Fisch first before exporting your inventory.", "Export Inventory")
        return
    }

    seenTiles := Map()

    readTileInfo(tile) {
        nameLbl := FindChildByName(tile, "ItemName")
        name := nameLbl ? Trim(NormalizeHotbarItemText(ReadGuiText(nameLbl))) : ""
        if (name = "")
            return 0

        qty := 1
        for ch in ReadChildren(tile) {
            if (ch = nameLbl)
                continue
            cls := ReadClassName(ch)
            if (cls != "TextLabel")
                continue
            txt := Trim(RegExReplace(ReadGuiText(ch), "<[^>]+>"))
            if (txt = "")
                continue
            if (RegExMatch(txt, "i)^[x×]\s*([\d,]+)$", &m) || RegExMatch(txt, "i)^([\d,]+)\s*[x×]$", &m)) {
                qty := Max(1, Integer(StrReplace(m[1], ",")))
                break
            }
            chLow := StrLower(ReadInstanceName(ch))
            if ((InStr(chLow, "stack") || InStr(chLow, "amount") || InStr(chLow, "count") || InStr(chLow, "qty"))
                && RegExMatch(txt, "([\d,]+)", &m2)) {
                qty := Max(1, Integer(StrReplace(m2[1], ",")))
                break
            }
        }
        return { name: name, count: qty }
    }

    scanTileContainer(container) {
        added := 0
        for tile in ReadChildren(container) {
            if (ReadInstanceName(tile) != "ItemTemplate" || !ReadGuiObjectVisible(tile))
                continue
            if (seenTiles.Has(tile))
                continue
            info := readTileInfo(tile)
            if (IsObject(info)) {
                seenTiles[tile] := info
                added += 1
            }
        }
        return added
    }

    readExpectedStacks(invNode) {
        stack := [invNode]
        visited := 0
        while (stack.Length && visited < 120) {
            n := stack.Pop()
            visited += 1
            cls := ReadClassName(n)
            if (cls = "TextLabel") {
                txt := Trim(RegExReplace(ReadGuiText(n), "<[^>]+>"))
                if (RegExMatch(txt, "i)(\d[\d,]*)\s*Stacks?", &m))
                    return Integer(StrReplace(m[1], ","))
                continue
            }
            if (cls = "Frame" || cls = "CanvasGroup") {
                nm := ReadInstanceName(n)
                if (nm = "itemContainer")
                    continue
                for ch in ReadChildren(n)
                    stack.Push(ch)
            }
        }
        return 0
    }

    openedByUs := false
    try {
        inv := GetOpenInventory()
        if (!inv && WinExist("ahk_exe " ROBLOX_INSTANCE)) {
            WinActivate("ahk_exe " ROBLOX_INSTANCE)
            WinWaitActive("ahk_exe " ROBLOX_INSTANCE, , 0.8)
            Sleep(80)
            ReleaseFocusedTextBox()
            SendInput("{vkC0}")
            openedByUs := true
            t0 := A_TickCount
            while ((A_TickCount - t0) < 1400) {
                inv := GetOpenInventory()
                if (inv)
                    break
                Sleep(60)
            }
            if (inv)
                Sleep(180)
        }

        if (inv) {
            container := FindChildByName(inv, "itemContainer")
            if (container) {
                expectedStacks := readExpectedStacks(inv)
                scanTileContainer(container)

                ; If the grid is virtualized (fewer loaded tiles than total stacks), auto-scroll to read all pages.
                if (expectedStacks > seenTiles.Count) {
                    b := ReadGuiBounds(container)
                    if (b && b.w > 40 && b.h > 40 && WinExist("ahk_exe " ROBLOX_INSTANCE)) {
                        prevMouseMode := A_CoordModeMouse
                        CoordMode("Mouse", "Screen")
                        try {
                            WinActivate("ahk_exe " ROBLOX_INSTANCE)
                            WinWaitActive("ahk_exe " ROBLOX_INSTANCE, , 0.8)
                            Sleep(100)
                            pt := GuiToScreen(b.x + b.w / 2, b.y + b.h / 2)
                            if (IsObject(pt)) {
                                cx := Round(pt[1]), cy := Round(pt[2])
                                MouseMove(cx, cy, 0)
                                Sleep(25)
                                MouseMove(cx + 1, cy, 0)
                                Sleep(25)
                                MouseMove(cx, cy, 0)
                                Sleep(60)
                                Loop 8 {
                                    SendInput("{WheelUp 10}")
                                    Sleep(40)
                                }
                                Sleep(120)
                                scanTileContainer(container)
                                idle := 0, steps := 0
                                while (steps < 80 && idle < 6 && seenTiles.Count < expectedStacks) {
                                    steps += 1
                                    MouseMove(cx, cy, 0)
                                    SendInput("{WheelDown 6}")
                                    Sleep(130)
                                    added := scanTileContainer(container)
                                    idle := (added > 0) ? 0 : (idle + 1)
                                }
                            }
                        } finally {
                            CoordMode("Mouse", prevMouseMode)
                        }
                    }
                }
            }
        }

        hotbar := GetHotbarGui()
        if (hotbar)
            scanTileContainer(hotbar)
    } catch as err {
        MsgBox("Failed to read inventory: " err.Message, "Export Inventory")
        return
    } finally {
        if (openedByUs && GetOpenInventory()) {
            try {
                ReleaseFocusedTextBox()
                SendInput("{vkC0}")
            }
        }
    }

    if (seenTiles.Count = 0) {
        MsgBox("No inventory items found. Open your inventory in Fisch and try again.", "Export Inventory")
        return
    }

    totals := Map()
    totalItems := 0
    for _, info in seenTiles {
        key := StrLower(info.name)
        if (!totals.Has(key))
            totals[key] := { name: info.name, count: 0 }
        totals[key].count += info.count
        totalItems += info.count
    }

    lines := ""
    for _, item in totals
        lines .= (lines = "" ? "" : "`n") item.name " x" item.count
    sortedLines := Sort(lines, "C")

    header := "StockFisch Inventory Export — " FormatTime(, "yyyy-MM-dd HH:mm:ss") "`n"
        . "Unique Items: " totals.Count " | Stacks: " seenTiles.Count " | Total Quantity: " totalItems "`n"
        . "--------------------------------------------------`n"
    fullText := header sortedLines "`n"

    dlDir := GetUserDownloadsDir()
    if (!DirExist(dlDir))
        DirCreate(dlDir)
    outPath := dlDir "\StockFisch_Inventory.txt"
    f := FileOpen(outPath, "w", "UTF-8-RAW")
    f.Write(fullText)
    f.Close()
    A_Clipboard := sortedLines

    MsgBox("Exported " totals.Count " unique item(s) (" totalItems " total) to:`n" outPath "`n`nAlso copied to clipboard.", "Export Inventory")
}

EnsureRodDataDir() {
    global ROD_DATA_DIR
    if (!DirExist(ROD_DATA_DIR))
        DirCreate(ROD_DATA_DIR)
}

ResetRodRecorderBuffers() {
    global g_RodRecCast
    g_RodRecCast := ""
}

RecorderBeginCast() {
    global g_RodRecCast, Macro

    if (!ShouldRecordRodData()) {
        g_RodRecCast := ""
        return
    }
    g_RodRecCast := {
        rod: ResolveCurrentRodForRecorder(),
        castStartedAt: Macro.castStartedAt,
        shakeCount: 0,
        barWidth: 0.0,
        liveBarWidth: 0.0,
        minBarWidth: 0.0,
        fishWidth: 0.0,
        lastFishPos: "",
        lastBarPos: "",
        lastProgress: "",
        lastErrorSign: 0,
        overshoots: 0,
        edgeHits: 0,
        inBarTicks: 0,
        holdTicks: 0,
        sumAbsError: 0.0,
        maxAbsError: 0.0,
        maxBarSpeed: 0.0,
        maxFishSpeed: 0.0,
        samples: []
    }
}

RecorderCountShake() {
    global g_RodRecCast
    if (IsObject(g_RodRecCast))
        g_RodRecCast.shakeCount += 1
}

RecorderSampleTick(ctx, fishPos, barPos, progress, isHolding) {
    global g_RodRecCast, Macro, MAIN, ROD_RECORDER_MAX_SAMPLES, ROD_RECORDER_BAR_FALLBACK_WIDTH

    if (!ShouldRecordRodData() || !IsObject(g_RodRecCast))
        return
    if (g_RodRecCast.samples.Length >= ROD_RECORDER_MAX_SAMPLES)
        return

    RecorderCaptureFrameWidths(ctx)
    barSpeed := IsNumber(g_RodRecCast.lastBarPos) ? Abs(barPos - g_RodRecCast.lastBarPos) : 0.0
    fishSpeed := IsNumber(g_RodRecCast.lastFishPos) ? Abs(fishPos - g_RodRecCast.lastFishPos) : 0.0
    g_RodRecCast.lastBarPos := barPos
    g_RodRecCast.lastFishPos := fishPos
    if (progress != "")
        g_RodRecCast.lastProgress := progress

    err := fishPos - barPos
    absErr := Abs(err)
    bwRef := (g_RodRecCast.liveBarWidth > 0 ? g_RodRecCast.liveBarWidth : (g_RodRecCast.barWidth > 0 ? g_RodRecCast.barWidth : ROD_RECORDER_BAR_FALLBACK_WIDTH))
    halfW := bwRef / 2.0
    RecorderUpdateMetrics(err, absErr, halfW, barPos, barSpeed, fishSpeed, isHolding)

    tMs := Macro.fishingStartedAt ? (A_TickCount - Macro.fishingStartedAt) : 0
    progVal := (progress = "" ? 0.0 : Round(progress + 0.0, 1))
    g_RodRecCast.samples.Push([tMs, Round(fishPos, 4), Round(barPos, 4), progVal, isHolding ? 1 : 0])
}

RecorderCaptureFrameWidths(ctx) {
    global g_RodRecCast

    if (!IsObject(ctx))
        return
    if (ctx.playerbar) {
        try {
            bSize := ctx.HasOwnProp("playerSize") ? ctx.playerSize : ReadFrameSize(ctx.playerbar)
            if (IsReasonableGuiScale(bSize.X) && bSize.X > 0.02 && bSize.X < 0.95) {
                bw := Round(bSize.X, 4)
                if (g_RodRecCast.barWidth <= 0)
                    g_RodRecCast.barWidth := bw
                g_RodRecCast.liveBarWidth := bw
                if (g_RodRecCast.minBarWidth <= 0 || bw < g_RodRecCast.minBarWidth)
                    g_RodRecCast.minBarWidth := bw
            }
        }
    }
    if (g_RodRecCast.fishWidth <= 0 && ctx.fish) {
        try {
            fSize := ctx.HasOwnProp("fishSize") ? ctx.fishSize : ReadFrameSize(ctx.fish)
            if (IsReasonableGuiScale(fSize.X) && fSize.X > 0)
                g_RodRecCast.fishWidth := Round(fSize.X, 4)
        }
    }
}

RecorderUpdateMetrics(err, absErr, halfW, barPos, barSpeed, fishSpeed, isHolding) {
    global g_RodRecCast, MAIN, ROD_RECORDER_ERR_DEADZONE

    g_RodRecCast.sumAbsError += absErr
    if (absErr > g_RodRecCast.maxAbsError)
        g_RodRecCast.maxAbsError := absErr
    if (absErr <= halfW)
        g_RodRecCast.inBarTicks += 1
    if (isHolding)
        g_RodRecCast.holdTicks += 1
    if (barSpeed > g_RodRecCast.maxBarSpeed)
        g_RodRecCast.maxBarSpeed := barSpeed
    if (fishSpeed > g_RodRecCast.maxFishSpeed)
        g_RodRecCast.maxFishSpeed := fishSpeed

    edgeMargin := MAIN["edge_boundary"] + 0.0
    if (barPos < edgeMargin || barPos > (1.0 - edgeMargin))
        g_RodRecCast.edgeHits += 1

    sign := (err > ROD_RECORDER_ERR_DEADZONE) ? 1 : ((err < -ROD_RECORDER_ERR_DEADZONE) ? -1 : 0)
    if (sign != 0 && g_RodRecCast.lastErrorSign != 0 && sign != g_RodRecCast.lastErrorSign)
        g_RodRecCast.overshoots += 1
    if (sign != 0)
        g_RodRecCast.lastErrorSign := sign
}

RecorderFinishCatch(outcome, finalProgress := "") {
    global g_RodRecCast, Macro, Controller

    if (!ShouldRecordRodData() || !IsObject(g_RodRecCast)) {
        g_RodRecCast := ""
        return
    }
    if (g_RodRecCast.samples.Length = 0) {
        g_RodRecCast := ""
        return
    }

    currentRod := ResolveCurrentRodForRecorder()
    if (currentRod != "" && currentRod != "Unknown")
        g_RodRecCast.rod := currentRod

    EnsureRodSessionInitialized(g_RodRecCast.rod)
    rec := BuildCatchRecord(g_RodRecCast, outcome, finalProgress)
    g_RodRecSession["catches"].Push(rec)
    g_RodRecCatchJsons.Push(JSON.stringify(rec))
    g_RodRecCast := ""
    FlushRodSessionToDisk()
    UpdateRodRecorderStatusUi()
}

ResolveCurrentRodForRecorder() {
    global ROD

    if (IsMemoryReady() && IsInFischGame()) {
        try ReadHotbarRodNow()
        try {
            equipped := GetEquippedToolName()
            pure := ExtractPureRodName(equipped)
            if (pure != "")
                return pure
        }
    }
    return (ROD != "" ? ROD : "Unknown")
}

BuildCatchRecord(c, outcome, finalProgress) {
    global Macro, Controller

    n := Max(1, c.samples.Length)
    prog := (finalProgress != "" ? finalProgress : (c.lastProgress != "" ? c.lastProgress : 0))
    castHold := (Macro.castReleasedAt && c.castStartedAt) ? (Macro.castReleasedAt - c.castStartedAt) : 0
    biteWait := (Macro.fishingStartedAt && Macro.castReleasedAt) ? (Macro.fishingStartedAt - Macro.castReleasedAt) : 0
    reelMs := Macro.fishingStartedAt ? (A_TickCount - Macro.fishingStartedAt) : 0

    return Map(
        "index", g_RodRecSession["catches"].Length + 1,
        "rod", c.rod,
        "controller", IsObject(Controller) ? Controller.__Class : "Unknown",
        "outcome", outcome,
        "final_progress", Round(prog + 0.0, 1),
        "bar_width", c.barWidth,
        "min_bar_width", c.minBarWidth,
        "fish_width", c.fishWidth,
        "timings_ms", Map("cast_hold", castHold, "bite_wait", biteWait, "reel_duration", reelMs, "shake_count", c.shakeCount),
        "tuning", SnapshotRodTuning(),
        "metrics", Map(
            "sample_count", c.samples.Length,
            "avg_abs_error", Round(c.sumAbsError / n, 4),
            "max_abs_error", Round(c.maxAbsError, 4),
            "in_bar_pct", Round((c.inBarTicks / n) * 100.0, 1),
            "overshoots", c.overshoots,
            "edge_hits", c.edgeHits,
            "hold_ratio", Round(c.holdTicks / n, 3),
            "max_bar_speed", Round(c.maxBarSpeed, 4),
            "max_fish_speed", Round(c.maxFishSpeed, 4)
        ),
        "samples", c.samples
    )
}

SnapshotRodTuning() {
    global MAIN
    snap := Map()
    for _, key in ["update_rate", "prediction_strength", "neutral_duty_cycle", "close_threshold", "velocity_damping", "proportional_gain", "derivative_gain", "edge_boundary", "fishing_action_delay_ms", "completion_threshold", "resilience", "cast_mode"] {
        if (MAIN.Has(key))
            snap[key] := MAIN[key]
    }
    return snap
}

EnsureRodSessionInitialized(rodName) {
    global g_RodRecSession, g_RodRecFilePath, g_RodRecCatchJsons, FULL_VER, ROD_DATA_DIR
    global ROD_RECORDER_MAX_CATCHES_PER_FILE, g_RodRecFilePart, g_RodRecLastStamp

    safeRod := RegExReplace(rodName, "[^A-Za-z0-9_-]+", "_")
    safeRod := Trim(safeRod, "_")
    if (safeRod = "")
        safeRod := "Unknown"

    if (IsObject(g_RodRecSession) && g_RodRecSession["rod"] = rodName && g_RodRecFilePath != "" && g_RodRecSession["catches"].Length < ROD_RECORDER_MAX_CATCHES_PER_FILE)
        return

    EnsureRodDataDir()
    stamp := FormatTime(, "yyyyMMdd_HHmmss")
    if (stamp = g_RodRecLastStamp) {
        g_RodRecFilePart += 1
    } else {
        g_RodRecLastStamp := stamp
        g_RodRecFilePart := 1
    }
    suffix := (g_RodRecFilePart > 1 ? "_p" g_RodRecFilePart : "")
    g_RodRecFilePath := ROD_DATA_DIR "\" safeRod "_" stamp suffix ".json"
    g_RodRecCatchJsons := []
    g_RodRecSession := Map(
        "version", FULL_VER,
        "rod", rodName,
        "started_at", FormatTime(, "yyyy-MM-dd HH:mm:ss"),
        "sample_fields", ["t_ms", "fish_x", "bar_x", "progress", "hold"],
        "catches", []
    )
}

FlushRodSessionToDisk() {
    global g_RodRecSession, g_RodRecFilePath, g_RodRecCatchJsons

    if (!IsObject(g_RodRecSession) || g_RodRecFilePath = "")
        return false
    try {
        ; Serialize each catch once (O(1) per stage) so 25-stage Terminus runs stay hitch-free.
        if (g_RodRecCatchJsons.Length = g_RodRecSession["catches"].Length && g_RodRecCatchJsons.Length > 0) {
            hdr := Map(
                "version", g_RodRecSession["version"],
                "rod", g_RodRecSession["rod"],
                "started_at", g_RodRecSession["started_at"],
                "sample_fields", g_RodRecSession["sample_fields"]
            )
            prefix := RTrim(JSON.stringify(hdr, 2), " `t`r`n}")
            joined := ""
            for idx, item in g_RodRecCatchJsons
                joined .= (idx > 1 ? ",`n    " : "`n    ") item
            payload := prefix ",`n  `"catches`": [" joined "`n  ]`n}"
        } else {
            payload := JSON.stringify(g_RodRecSession)
        }
        file := FileOpen(g_RodRecFilePath, "w", "UTF-8")
        file.Write(payload)
        file.Close()
        return true
    } catch {
        return false
    }
}

UpdateRodRecorderStatusUi() {
    global RodRecorderStatusText, g_RodRecSession

    if !(IsSet(RodRecorderStatusText) && RodRecorderStatusText)
        return
    if (!ShouldRecordRodData()) {
        RodRecorderStatusText.Value := "Status: Off (enable to log catches to JSON)"
        return
    }
    count := IsObject(g_RodRecSession) ? g_RodRecSession["catches"].Length : 0
    rod := IsObject(g_RodRecSession) ? g_RodRecSession["rod"] : "Waiting for catch..."
    RodRecorderStatusText.Value := count > 0
        ? "Status: Recording (" count " saved for " rod ")"
        : "Status: Armed (waiting for first reel)"
}
