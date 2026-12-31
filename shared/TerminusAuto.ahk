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

global TERMINUS_ITEM_NAME := "Terminus"
global TERMINUS_SEARCH_QUERY := "terminus"
global TERMINUS_REOPEN_IDLE_MS := 2800
global TERMINUS_LOBBY_VISIBLE_MS := 1200
global TERMINUS_STEP_TIMEOUT_MS := 1500
global TERMINUS_USE_RETRY_MS := 1400
global TERMINUS_SEARCH_SETTLE_MS := 450
global TERMINUS_EMPTY_SEARCH_TIMEOUT_MS := 1800
global TERMINUS_KEY_GAP_MS := 45
global TERMINUS_MAX_RETRIES := 5
global TERMINUS_DEEP_POLL_MS := 250
global TERMINUS_DEEP_MAX_DEPTH := 8
global TERMINUS_DEEP_MAX_NODES := 500
global TERMINUS_DEEP_LOG_PATH := ROD_DATA_DIR "\terminus_deep_ui.log"
global g_TerminusAuto := CreateTerminusAutoState()

IsTerminusAutoSpamEnabled() {
    global USERPREFS
    return USERPREFS.Has("terminus_auto_spam_enabled") && USERPREFS["terminus_auto_spam_enabled"] ? true : false
}

SetTerminusAutoSpamEnabled(enabled) {
    global USERPREFS, SETTINGS, MAIN
    global TerminusModeToggle, AutoAppraise, AltarEnchantToggle

    val := enabled ? 1 : 0
    USERPREFS["terminus_auto_spam_enabled"] := val
    SETTINGS["user"]["terminus_auto_spam_enabled"] := val
    SaveSettingsFile()
    if (!val) {
        try UpdateActiveModeBanner()
        return
    }

    MAIN["terminus_mode_enabled"] := 1
    MAIN["auto_appraise_enabled"] := 0
    MAIN["altar_enchant_enabled"] := 0
    if (IsSet(TerminusModeToggle) && TerminusModeToggle)
        TerminusModeToggle.Value := 1
    if (IsSet(AutoAppraise) && AutoAppraise)
        AutoAppraise.Value := 0
    if (IsSet(AltarEnchantToggle) && AltarEnchantToggle)
        AltarEnchantToggle.Value := 0
    try UpdateActiveModeBanner()
}

IsTerminusStopOnClearEnabled() {
    global USERPREFS
    return (IsSet(USERPREFS) && USERPREFS.Has("terminus_stop_on_clear") && USERPREFS["terminus_stop_on_clear"]) ? true : false
}

SetTerminusStopOnClearEnabled(enabled) {
    global USERPREFS, SETTINGS
    val := enabled ? 1 : 0
    USERPREFS["terminus_stop_on_clear"] := val
    SETTINGS["user"]["terminus_stop_on_clear"] := val
    SaveSettingsFile()
}

FormatTerminusDuration(sec) {
    s := Max(0, Integer(sec))
    if (s < 60)
        return s "s"
    return (s // 60) "m " Format("{:02d}", Mod(s, 60)) "s"
}

GetTerminusStats() {
    global USERPREFS
    passed := (IsSet(USERPREFS) && USERPREFS.Has("terminus_passed_count")) ? Integer(USERPREFS["terminus_passed_count"]) : 0
    failed := (IsSet(USERPREFS) && USERPREFS.Has("terminus_failed_count")) ? Integer(USERPREFS["terminus_failed_count"]) : 0
    rawRods := (IsSet(USERPREFS) && USERPREFS.Has("terminus_passed_rods")) ? Trim(USERPREFS["terminus_passed_rods"]) : ""
    rods := []
    if (rawRods != "") {
        for part in StrSplit(rawRods, "|") {
            p := Trim(part)
            if (p != "")
                rods.Push(p)
        }
    }
    pbs := Map()
    rawPbs := (IsSet(USERPREFS) && USERPREFS.Has("terminus_rod_pbs")) ? Trim(USERPREFS["terminus_rod_pbs"]) : ""
    if (rawPbs != "") {
        for part in StrSplit(rawPbs, "|") {
            eq := InStr(part, "=")
            if (!eq)
                continue
            rKey := Trim(SubStr(part, 1, eq - 1))
            valStr := Trim(SubStr(part, eq + 1))
            colon := InStr(valStr, ":")
            st := colon ? Integer(SubStr(valStr, 1, colon - 1)) : Integer(valStr)
            sec := colon ? Integer(SubStr(valStr, colon + 1)) : 0
            if (rKey != "")
                pbs[rKey] := { stage: st, sec: sec }
        }
    }
    deaths := Map()
    rawDeaths := (IsSet(USERPREFS) && USERPREFS.Has("terminus_stage_deaths")) ? Trim(USERPREFS["terminus_stage_deaths"]) : ""
    if (rawDeaths != "") {
        for part in StrSplit(rawDeaths, "|") {
            eq := InStr(part, "=")
            if (!eq)
                continue
            stKey := Integer(Trim(SubStr(part, 1, eq - 1)))
            cnt := Integer(Trim(SubStr(part, eq + 1)))
            if (stKey > 0 && cnt > 0)
                deaths[stKey] := cnt
        }
    }
    return { passed: passed, failed: failed, rods: rods, pbs: pbs, deaths: deaths }
}

_SaveTerminusPbsMap(pbs) {
    global USERPREFS, SETTINGS
    out := ""
    for rKey, entry in pbs
        out .= (out != "" ? "|" : "") rKey "=" entry.stage ":" entry.sec
    USERPREFS["terminus_rod_pbs"] := out
    SETTINGS["user"]["terminus_rod_pbs"] := out
}

_SaveTerminusDeathsMap(deaths) {
    global USERPREFS, SETTINGS
    out := ""
    for stKey, cnt in deaths
        out .= (out != "" ? "|" : "") stKey "=" cnt
    USERPREFS["terminus_stage_deaths"] := out
    SETTINGS["user"]["terminus_stage_deaths"] := out
}

UpdateTerminusRodPB(rodName, stage, clearSec := 0, saveNow := true) {
    global USERPREFS, SETTINGS
    rName := Trim(rodName)
    if (rName = "" || stage <= 0 || !IsSet(USERPREFS) || !(USERPREFS is Map))
        return false
    stats := GetTerminusStats()
    matchKey := rName
    for k in stats.pbs {
        if (StrLower(k) = StrLower(rName)) {
            matchKey := k
            break
        }
    }
    cur := stats.pbs.Has(matchKey) ? stats.pbs[matchKey] : { stage: 0, sec: 0 }
    changed := false
    if (stage > cur.stage) {
        cur.stage := stage
        changed := true
    }
    if (stage = 25 && clearSec > 0 && (cur.sec = 0 || clearSec < cur.sec)) {
        cur.sec := clearSec
        changed := true
    }
    if (changed) {
        stats.pbs[matchKey] := cur
        _SaveTerminusPbsMap(stats.pbs)
        if (saveNow)
            try SaveSettingsFile()
    }
    return changed
}

RecordTerminusOutcome(stage, outcome, rodName := "") {
    global USERPREFS, SETTINGS, ROD, g_TerminusAuto

    if (!IsSet(USERPREFS) || !(USERPREFS is Map) || !IsSet(SETTINGS) || !(SETTINGS is Map))
        return

    rName := Trim(rodName != "" ? rodName : (IsSet(ROD) ? ROD : ""))
    changed := false
    if (outcome = "lost") {
        nextFail := (USERPREFS.Has("terminus_failed_count") ? Integer(USERPREFS["terminus_failed_count"]) : 0) + 1
        USERPREFS["terminus_failed_count"] := nextFail
        SETTINGS["user"]["terminus_failed_count"] := nextFail
        if (stage > 0) {
            stats := GetTerminusStats()
            stats.deaths[stage] := (stats.deaths.Has(stage) ? stats.deaths[stage] : 0) + 1
            _SaveTerminusDeathsMap(stats.deaths)
            if (rName != "")
                UpdateTerminusRodPB(rName, stage, 0, false)
        }
        changed := true
    } else if (outcome = "caught" && stage = 25) {
        nextPass := (USERPREFS.Has("terminus_passed_count") ? Integer(USERPREFS["terminus_passed_count"]) : 0) + 1
        USERPREFS["terminus_passed_count"] := nextPass
        SETTINGS["user"]["terminus_passed_count"] := nextPass
        changed := true

        clearSec := (IsSet(g_TerminusAuto) && g_TerminusAuto.HasOwnProp("runStartedAt") && g_TerminusAuto.runStartedAt)
            ? Max(1, Round((A_TickCount - g_TerminusAuto.runStartedAt) / 1000)) : 0
        if (rName != "") {
            stats := GetTerminusStats()
            exists := false
            for existing in stats.rods {
                if (StrLower(existing) = StrLower(rName)) {
                    exists := true
                    break
                }
            }
            if (!exists) {
                stats.rods.Push(rName)
                joined := ""
                for idx, item in stats.rods
                    joined .= (idx > 1 ? "|" : "") item
                USERPREFS["terminus_passed_rods"] := joined
                SETTINGS["user"]["terminus_passed_rods"] := joined
            }
            UpdateTerminusRodPB(rName, 25, clearSec, false)
        }
    }

    if (changed) {
        try SaveSettingsFile()
        try RefreshHomeStatTiles(true)
    }
}

ResetTerminusStats(wipeAll := false) {
    global USERPREFS, SETTINGS
    if (!IsSet(USERPREFS) || !(USERPREFS is Map) || !IsSet(SETTINGS) || !(SETTINGS is Map))
        return
    USERPREFS["terminus_passed_count"] := 0
    USERPREFS["terminus_failed_count"] := 0
    USERPREFS["terminus_stage_deaths"] := ""
    SETTINGS["user"]["terminus_passed_count"] := 0
    SETTINGS["user"]["terminus_failed_count"] := 0
    SETTINGS["user"]["terminus_stage_deaths"] := ""
    if (wipeAll) {
        USERPREFS["terminus_passed_rods"] := ""
        USERPREFS["terminus_rod_pbs"] := ""
        SETTINGS["user"]["terminus_passed_rods"] := ""
        SETTINGS["user"]["terminus_rod_pbs"] := ""
    }
    try SaveSettingsFile()
    try RefreshHomeStatTiles(true)
}

GetTerminusLiveStatusSummary() {
    global g_TerminusAuto
    st := (IsSet(g_TerminusAuto) && IsObject(g_TerminusAuto)) ? g_TerminusAuto.stageIdx : 0
    boss := (st > 0) ? GetTerminusStageBossName(st) : ""
    elapsed := (IsSet(g_TerminusAuto) && g_TerminusAuto.HasOwnProp("runStartedAt") && g_TerminusAuto.runStartedAt)
        ? Max(0, Round((A_TickCount - g_TerminusAuto.runStartedAt) / 1000)) : 0
    hazard := GetLiveBossHazardTag()
    return { stage: st, boss: boss, elapsedSec: elapsed, hazard: hazard }
}

CreateTerminusAutoState() {
    return {
        state: "IDLE",
        stateSince: 0,
        idleSince: 0,
        lobbyReadySince: 0,
        runCount: 0,
        runStartedAt: 0,
        stageIdx: 0,
        lateStage: 0,
        lastStageLost: false,
        retries: 0,
        hotbarTried: false,
        searchTyped: false,
        searchBox: 0,
        keys: [],
        lastKeyAt: 0,
        lastUseAt: 0,
        lastDeepPollAt: 0,
        lastScanMs: 0,
        stageSeenPaths: Map(),
        statusText: ""
    }
}

ResetTerminusAutoState() {
    FlushTerminusDeepLog()
    global g_TerminusAuto
    g_TerminusAuto := CreateTerminusAutoState()
}

SetTerminusAutoState(newState, statusMsg := "") {
    global g_TerminusAuto

    g_TerminusAuto.state := newState
    g_TerminusAuto.stateSince := A_TickCount
    if (statusMsg != "") {
        g_TerminusAuto.statusText := statusMsg
        UpdateMacroStatus("TERMINUS " statusMsg, "---", "---")
    }
}

OnTerminusMinigameActive() {
    global g_TerminusAuto

    g_TerminusAuto.idleSince := 0
    g_TerminusAuto.lobbyReadySince := 0
    g_TerminusAuto.state := "IDLE"
    g_TerminusAuto.retries := 0
    g_TerminusAuto.statusText := ""
}

IsTerminusLobbyReady() {
    hotbar := GetHotbarGui()
    if (!hotbar)
        return false
    return IsGuiChainVisible(hotbar)
}

IsHoldingTerminusItem() {
    global TERMINUS_SEARCH_QUERY

    name := StrLower(Trim(GetEquippedToolName()))
    if (name = "")
        return false
    return (name = TERMINUS_SEARCH_QUERY || InStr(name, TERMINUS_SEARCH_QUERY)) ? true : false
}

FindHotbarTerminusSlot() {
    global TERMINUS_SEARCH_QUERY

    hotbar := GetHotbarGui()
    if (!hotbar)
        return ""

    partialSlot := ""
    for itemAddr in ReadChildren(hotbar) {
        if (ReadClassName(itemAddr) != "ImageButton" || ReadInstanceName(itemAddr) != "ItemTemplate")
            continue

        itemName := StrLower(Trim(ReadHotbarItemName(itemAddr)))
        if (itemName = "")
            continue
        slotKey := ReadHotbarItemSlotKey(itemAddr)
        if (slotKey = "")
            continue
        if (itemName = TERMINUS_SEARCH_QUERY)
            return slotKey
        if (partialSlot = "" && InStr(itemName, TERMINUS_SEARCH_QUERY))
            partialSlot := slotKey
    }
    return partialSlot
}

FindTerminusInventoryTile(tiles) {
    global TERMINUS_SEARCH_QUERY

    partialAddr := 0
    for tile in tiles {
        name := StrLower(Trim(tile.name))
        if (name = "")
            continue
        if (name = TERMINUS_SEARCH_QUERY)
            return tile.addr
        if (!partialAddr && InStr(name, TERMINUS_SEARCH_QUERY))
            partialAddr := tile.addr
    }
    return partialAddr
}

ToggleTerminusInventory() {
    global INVENTORY_TOGGLE_KEY
    ReleaseFocusedTextBox()
    SendInput(INVENTORY_TOGGLE_KEY)
}

CloseTerminusInventoryIfOpen() {
    if (!GetOpenInventory())
        return false
    ToggleTerminusInventory()
    return true
}

UpdateTerminusAutoSpam() {
    global g_TerminusAuto

    if (!g_TerminusAuto.idleSince)
        g_TerminusAuto.idleSince := A_TickCount

    switch g_TerminusAuto.state {
        case "IDLE": UpdateTerminusAutoIdle()
        case "PREPARE": UpdateTerminusAutoPrepare()
        case "OPEN": UpdateTerminusAutoOpen()
        case "SEARCH": UpdateTerminusAutoSearch()
        case "TYPE": UpdateTerminusAutoType()
        case "TYPING": UpdateTerminusAutoTyping()
        case "PICK": UpdateTerminusAutoPick()
        case "EQUIP": UpdateTerminusAutoEquip()
        case "USE": UpdateTerminusAutoUse()
    }
}

UpdateTerminusAutoIdle() {
    FlushTerminusDeepLog()
    global g_TerminusAuto, Macro, TERMINUS_REOPEN_IDLE_MS, TERMINUS_LOBBY_VISIBLE_MS

    if (!IsTerminusLobbyReady()) {
        g_TerminusAuto.lobbyReadySince := 0
        if ((A_TickCount - g_TerminusAuto.idleSince) >= TERMINUS_REOPEN_IDLE_MS) {
            Macro.hotbarAddr := 0
            Macro.inventoryAddr := 0
        }
        return
    }
    if (!g_TerminusAuto.lobbyReadySince)
        g_TerminusAuto.lobbyReadySince := A_TickCount

    now := A_TickCount
    if ((now - g_TerminusAuto.idleSince) < TERMINUS_REOPEN_IDLE_MS)
        return
    if ((now - g_TerminusAuto.lobbyReadySince) < TERMINUS_LOBBY_VISIBLE_MS)
        return

    g_TerminusAuto.runCount += 1
    g_TerminusAuto.stageIdx := 0
    g_TerminusAuto.lateStage := 0
    g_TerminusAuto.lastStageLost := false
    g_TerminusAuto.retries := 0
    g_TerminusAuto.hotbarTried := false
    g_TerminusAuto.searchTyped := false
    SetTerminusAutoState("PREPARE", "Run #" g_TerminusAuto.runCount)
}

UpdateTerminusAutoPrepare() {
    global g_TerminusAuto

    if (IsHoldingTerminusItem()) {
        CloseTerminusInventoryIfOpen()
        g_TerminusAuto.lastUseAt := 0
        SetTerminusAutoState("USE", "Using")
        return
    }

    if (!g_TerminusAuto.hotbarTried) {
        slotKey := FindHotbarTerminusSlot()
        if (slotKey != "") {
            g_TerminusAuto.hotbarTried := true
            SelectHotbarSlot(slotKey)
            g_TerminusAuto.stateSince := A_TickCount
            return
        }
    } else if ((A_TickCount - g_TerminusAuto.stateSince) < 350) {
        return
    }

    if (!GetOpenInventory())
        ToggleTerminusInventory()
    SetTerminusAutoState("OPEN", "Opening Bag")
}

UpdateTerminusAutoOpen() {
    global g_TerminusAuto, TERMINUS_STEP_TIMEOUT_MS, TERMINUS_MAX_RETRIES

    if (GetOpenInventory()) {
        SetTerminusAutoState(g_TerminusAuto.searchTyped ? "PICK" : "SEARCH")
        return
    }
    if ((A_TickCount - g_TerminusAuto.stateSince) < TERMINUS_STEP_TIMEOUT_MS)
        return

    g_TerminusAuto.retries += 1
    if (g_TerminusAuto.retries > TERMINUS_MAX_RETRIES) {
        StopTerminusAutoSpam("Stopped: Could not open inventory.")
        return
    }
    ToggleTerminusInventory()
    SetTerminusAutoState("OPEN")
}

UpdateTerminusAutoSearch() {
    global g_TerminusAuto, TERMINUS_STEP_TIMEOUT_MS, TERMINUS_MAX_RETRIES

    inv := GetOpenInventory()
    if (!inv) {
        SetTerminusAutoState("OPEN")
        return
    }

    searchBox := FindChildPath(inv, ["Topbar", "Search", "TextBox"])
    if (searchBox) {
        g_TerminusAuto.searchBox := searchBox
        ClickGuiObject(searchBox)
        SetTerminusAutoState("TYPE", "Searching")
        return
    }

    if ((A_TickCount - g_TerminusAuto.stateSince) < TERMINUS_STEP_TIMEOUT_MS)
        return
    g_TerminusAuto.retries += 1
    if (g_TerminusAuto.retries > TERMINUS_MAX_RETRIES) {
        StopTerminusAutoSpam("Stopped: Search box not found.")
        return
    }
    SetTerminusAutoState("SEARCH")
}

UpdateTerminusAutoType() {
    global g_TerminusAuto, TERMINUS_SEARCH_QUERY, TERMINUS_STEP_TIMEOUT_MS, TERMINUS_MAX_RETRIES

    if (GetFocusedTextBox() = g_TerminusAuto.searchBox) {
        g_TerminusAuto.keys := BuildAltarSearchKeys(TERMINUS_SEARCH_QUERY)
        g_TerminusAuto.lastKeyAt := 0
        SetTerminusAutoState("TYPING")
        return
    }
    if ((A_TickCount - g_TerminusAuto.stateSince) < TERMINUS_STEP_TIMEOUT_MS)
        return

    g_TerminusAuto.retries += 1
    if (g_TerminusAuto.retries > TERMINUS_MAX_RETRIES) {
        StopTerminusAutoSpam("Stopped: Search box lost focus.")
        return
    }
    SetTerminusAutoState("SEARCH")
}

UpdateTerminusAutoTyping() {
    global g_TerminusAuto, TERMINUS_KEY_GAP_MS

    if ((A_TickCount - g_TerminusAuto.lastKeyAt) < TERMINUS_KEY_GAP_MS)
        return
    if (GetFocusedTextBox() != g_TerminusAuto.searchBox) {
        g_TerminusAuto.searchTyped := false
        SetTerminusAutoState("SEARCH")
        return
    }
    if (g_TerminusAuto.keys.Length = 0) {
        g_TerminusAuto.searchTyped := true
        ReleaseFocusedTextBox()
        SetTerminusAutoState("PICK")
        return
    }

    key := g_TerminusAuto.keys.RemoveAt(1)
    if (key.HasOwnProp("text"))
        SendText(key.text)
    else
        SendInput(key.keys)
    g_TerminusAuto.lastKeyAt := A_TickCount
}

UpdateTerminusAutoPick() {
    global g_TerminusAuto, TERMINUS_SEARCH_SETTLE_MS, TERMINUS_EMPTY_SEARCH_TIMEOUT_MS

    inv := GetOpenInventory()
    if (!inv) {
        SetTerminusAutoState("OPEN")
        return
    }
    if ((A_TickCount - g_TerminusAuto.stateSince) < TERMINUS_SEARCH_SETTLE_MS)
        return

    container := FindChildPath(inv, ["itemContainer"])
    if (!container) {
        StopTerminusAutoSpam("Stopped: Inventory items not found.")
        return
    }
    tiles := ReadShownInventoryTiles(container)
    tileAddr := FindTerminusInventoryTile(tiles)
    if (tileAddr) {
        ClickInventoryTile(tileAddr, container)
        SetTerminusAutoState("EQUIP", "Equipping")
        return
    }

    if ((A_TickCount - g_TerminusAuto.stateSince) >= TERMINUS_EMPTY_SEARCH_TIMEOUT_MS) {
        CloseTerminusInventoryIfOpen()
        StopTerminusAutoSpam("Stopped: No Terminus item found.")
    }
}

UpdateTerminusAutoEquip() {
    global g_TerminusAuto, TERMINUS_STEP_TIMEOUT_MS, TERMINUS_MAX_RETRIES

    if (IsHoldingTerminusItem()) {
        CloseTerminusInventoryIfOpen()
        g_TerminusAuto.lastUseAt := 0
        SetTerminusAutoState("USE", "Using")
        return
    }
    if ((A_TickCount - g_TerminusAuto.stateSince) < TERMINUS_STEP_TIMEOUT_MS)
        return

    g_TerminusAuto.retries += 1
    if (g_TerminusAuto.retries > TERMINUS_MAX_RETRIES) {
        StopTerminusAutoSpam("Stopped: Failed to equip Terminus.")
        return
    }
    SetTerminusAutoState("PICK")
}

UpdateTerminusAutoUse() {
    global g_TerminusAuto, TERMINUS_USE_RETRY_MS, TERMINUS_MAX_RETRIES

    if (CloseTerminusInventoryIfOpen())
        return
    if (!IsHoldingTerminusItem()) {
        SetTerminusAutoState("PREPARE")
        return
    }
    if (g_TerminusAuto.lastUseAt && (A_TickCount - g_TerminusAuto.lastUseAt) < TERMINUS_USE_RETRY_MS)
        return

    g_TerminusAuto.retries += 1
    if (g_TerminusAuto.retries > TERMINUS_MAX_RETRIES) {
        StopTerminusAutoSpam("Stopped: Terminus did not start.")
        return
    }
    EnsureRobloxForegroundCursor()
    MoveCursorToGameCentre()
    Click()
    g_TerminusAuto.lastUseAt := A_TickCount
}

StopTerminusAutoSpam(reason) {
    global Macro

    AppendTerminusDeepLog("=== [" FormatTime(, "yyyy-MM-dd HH:mm:ss") "] " reason " ===")
    Macro.stoppedByFault := true
    Macro.lastFaultMessage := reason
    StopMacroCycle("OFF")
    UpdateMacroStatus(reason, "---", "---")
}

global g_TerminusDeepBuffer := ""

AppendTerminusDeepLog(text, defer := false) {
    global g_TerminusDeepBuffer
    if (text = "")
        return
    g_TerminusDeepBuffer .= text "`n"
    if (!defer || StrLen(g_TerminusDeepBuffer) >= 65536)
        FlushTerminusDeepLog()
}

FlushTerminusDeepLog(*) {
    global g_TerminusDeepBuffer, TERMINUS_DEEP_LOG_PATH
    if (g_TerminusDeepBuffer = "")
        return
    batch := g_TerminusDeepBuffer
    g_TerminusDeepBuffer := ""
    try {
        EnsureRodDataDir()
        FileAppend(batch, TERMINUS_DEEP_LOG_PATH, "UTF-8")
    }
}

IsTerminusCosmeticClass(cls) {
    static skip := Map(
        "UIStroke", 1, "UICorner", 1, "UIGradient", 1, "UIPadding", 1,
        "UIListLayout", 1, "UIAspectRatioConstraint", 1, "UIGridLayout", 1,
        "UIScale", 1, "UISizeConstraint", 1, "UITextSizeConstraint", 1
    )
    return skip.Has(cls)
}

SanitizeTerminusLogText(txt) {
    txt := StrReplace(txt, "`r", " ")
    txt := StrReplace(txt, "`n", " ")
    txt := RegExReplace(txt, "\s+", " ")
    return SubStr(Trim(txt), 1, 80)
}

ReadTerminusBannerText() {
    playerGui := FindPlayerGui()
    if (!playerGui)
        return ""

    queue := [playerGui]
    idx := 1
    title := ""
    while (idx <= queue.Length && idx <= 250) {
        cur := queue[idx]
        idx += 1
        try {
            cls := ReadClassName(cur)
            if (idx > 2 && cls != "Folder" && !IsScreenGuiOrVisibleObject(cur))
                continue
            if (cls = "TextLabel") {
                txt := SanitizeTerminusLogText(ReadGuiText(cur))
                if (ReadTerminusBannerStage(txt))
                    return txt
                if (title = "" && InStr(txt, "terminus") && !InStr(txt, "interact to start"))
                    title := txt
            }
            for ch in ReadChildren(cur)
                queue.Push(ch)
        }
    }
    return title
}

ReadTerminusBannerStage(text) {
    return RegExMatch(text, "i)^(?:stage\s+)?([1-9]|1\d|2[0-5])\s*/\s*25$", &stage) ? Integer(stage[1]) : 0
}

LogTerminusStageStart(activePhase) {
    global g_TerminusAuto, ROD

    if (!IsTerminusAutoSpamEnabled()) {
        ; Manual Terminus has no automatic run counter.
        st := ReadTerminusBannerStage(ReadTerminusBannerText())
        if (st = 1 || !g_TerminusAuto.runStartedAt)
            g_TerminusAuto.runStartedAt := A_TickCount
        g_TerminusAuto.stageIdx := st
        if (st > 0 && ROD != "")
            UpdateTerminusRodPB(ROD, st)
        return
    }
    if (g_TerminusAuto.runCount = 0)
        g_TerminusAuto.runCount := 1
    g_TerminusAuto.stageSeenPaths := Map()
    g_TerminusAuto.lastDeepPollAt := 0
    g_TerminusAuto.lastScanMs := 0
    banner := ReadTerminusBannerText()
    bannerStage := ReadTerminusBannerStage(banner)
    ; A retry can start before the lobby has been visible long enough to detect.
    runEnded := g_TerminusAuto.lastStageLost || g_TerminusAuto.stageIdx >= 25
    if (g_TerminusAuto.stageIdx > 0 && (bannerStage = 1 || (!bannerStage && runEnded))) {
        g_TerminusAuto.runCount += 1
        g_TerminusAuto.stageIdx := 0
        g_TerminusAuto.runStartedAt := A_TickCount
    }
    stage := bannerStage ? bannerStage : g_TerminusAuto.stageIdx + 1
    if (stage = 1 || !g_TerminusAuto.runStartedAt)
        g_TerminusAuto.runStartedAt := A_TickCount
    g_TerminusAuto.stageIdx := stage
    if (stage > 0 && ROD != "")
        UpdateTerminusRodPB(ROD, stage)
    g_TerminusAuto.lateStage := (bannerStage >= 22 && bannerStage <= 25) ? bannerStage : 0
    g_TerminusAuto.lastStageLost := false
    stamp := FormatTime(, "yyyy-MM-dd HH:mm:ss")
    line := "=== [" stamp "] RUN #" g_TerminusAuto.runCount " STAGE #" g_TerminusAuto.stageIdx
        . " START phase=" activePhase " rod=" (ROD != "" ? ROD : "Unknown")
        . (banner != "" ? " banner=" banner : "") " ==="
    AppendTerminusDeepLog(line)
}

LogTerminusStageEnd(outcome, finalProgress) {
    global g_TerminusAuto, g_RodRecCast, Macro

    stage := g_TerminusAuto.stageIdx
    if (stage <= 0)
        return
    RecordTerminusOutcome(stage, outcome)
    SendTerminusStageWebhook(stage, outcome, Round(Macro.stagePeakProgress, 1), Max(1, g_TerminusAuto.runCount))
    if (outcome = "caught" && stage = 25 && IsTerminusStopOnClearEnabled())
        SetTimer(() => StopMacroCycle("OFF"), -80)

    if (!IsTerminusAutoSpamEnabled())
        return
    g_TerminusAuto.lastStageLost := outcome = "lost"
    g_TerminusAuto.lateStage := 0
    minW := IsObject(g_RodRecCast) ? Round(g_RodRecCast.minBarWidth, 4) : 0.0
    progStr := (finalProgress = "" ? "n/a" : Round(finalProgress + 0.0, 1))
    stamp := FormatTime(, "yyyy-MM-dd HH:mm:ss")
    line := "=== [" stamp "] RUN #" g_TerminusAuto.runCount " STAGE #" stage
        . " END outcome=" outcome " prog=" progStr " peak=" Round(Macro.stagePeakProgress, 1)
        . " minBarW=" minW " ==="
    AppendTerminusDeepLog(line)
}

GetTerminusStageBossName(stage) {
    static names := Map(
        1, "Frostwyrm",
        7, "Bloop Fish",
        12, "Profane Leviathan",
        14, "Ancient Kraken",
        15, "Skeletal Leviathan",
        16, "Ancestral Abaia",
        17, "Veiled Charybdis",
        18, "Photic Terrosunder",
        19, "Tidecrasher Archon",
        20, "Helios Sunray",
        21, "Kerauno Wyrm",
        22, "Legionnaire Lamprey",
        23, "Styx Angler",
        24, "Skolopendra",
        25, "Olympian Devil"
    )
    return names.Has(stage) ? names[stage] : ""
}

SendTerminusStageWebhook(stage, outcome, peakProg, runNum) {
    global WEBHOOK, ROD

    if (!IsSet(WEBHOOK) || !(WEBHOOK is Map))
        return
    if (!WEBHOOK.Has("webhook_alert_terminus") || !WEBHOOK["webhook_alert_terminus"])
        return

    boss := GetTerminusStageBossName(stage)
    stageLabel := "Stage " stage "/25" (boss != "" ? " (" boss ")" : "")
    rodLabel := (ROD != "") ? ROD : "Unknown"

    if (outcome = "lost") {
        SendInstantAlert(
            "Terminus Failed — " stageLabel,
            "Run: **#" runNum "** | Peak Progress: **" peakProg "%** | Rod: **" rodLabel "**",
            0xE74C3C
        )
    } else if (outcome = "caught" && stage = 25) {
        SendInstantAlert(
            "Terminus 25/25 CLEARED!",
            "Defeated **Olympian Devil** on Run **#" runNum "** with **" rodLabel "**!",
            0x6CD494
        )
    }
}

PollTerminusDeepUiLogger(ctx) {
    global g_TerminusAuto, Macro, TERMINUS_DEEP_POLL_MS, TERMINUS_DEEP_MAX_NODES

    if (!IsTerminusAutoSpamEnabled())
        return
    now := A_TickCount
    if (g_TerminusAuto.lastDeepPollAt && (now - g_TerminusAuto.lastDeepPollAt) < TERMINUS_DEEP_POLL_MS)
        return
    g_TerminusAuto.lastDeepPollAt := now

    tMs := Macro.fishingStartedAt ? (now - Macro.fishingStartedAt) : 0
    lines := []
    budget := { count: 0, limit: TERMINUS_DEEP_MAX_NODES }
    reelGui := IsCachedAddrValid(Macro.reelGuiAddr, "reel") ? Macro.reelGuiAddr : GetReelGui()
    ; Keep meter samples frequent while reducing full UI scans on early stages.
    if (g_TerminusAuto.lateStage || !g_TerminusAuto.stageSeenPaths.Count || tMs - g_TerminusAuto.lastScanMs >= 1000) {
        g_TerminusAuto.lastScanMs := tMs
        if (reelGui)
            DumpTerminusSubtreeDeep(reelGui, "reel", 0, tMs, budget, lines)
        CollectTerminusExtraScreenGuis(tMs, budget, lines)
    }
    SyncTerminusStageFromUi(ctx, reelGui)
    AppendTerminusBloopTelemetry(ctx, tMs, lines)
    AppendTerminusCharybdisTelemetry(ctx, tMs, lines)
    if (lines.Length > 0)
        AppendTerminusDeepLog(JoinTerminusLines(lines), true)
}

; Re-anchor stageIdx from unambiguous boss UI signatures if a fast retry (e.g.
; Charybdis danger=1.0 death -> FrostWyrm) happened inside the same reel session
; without triggering a stage-end boundary.
SyncTerminusStageFromUi(ctx, reelGui) {
    global g_TerminusAuto, Macro, ROD

    if (!IsObject(ctx))
        return
    detected := 0
    if (ctx.playerbar) {
        ice := ReelChild(ctx, "playerbar", "FrostWyrmIceOverlay")
        if (ice && ReadGuiObjectVisible(ice))
            detected := 1
    }
    if (!detected && ctx.bar) {
        atk := ReelChild(ctx, "bar", "AttackContainer")
        las := ReelChild(ctx, "bar", "laserContainer")
        ; Stage 20 (Helios) spawns AttackContainer while Masterline Rod spawns its own
        ; friendly laserContainer on every stage — never misidentify Helios as Stage 25.
        isMasterline := (IsSet(ROD) && InStr(ROD, "Masterline")) ? true : false
        hasOlympianOnly := (ReelChild(ctx, "bar", "Trap") || (reelGui && FindChildByName(reelGui, "ZeusOrb_1"))) ? true : false
        if (atk && las && g_TerminusAuto.stageIdx != 20 && (!isMasterline || g_TerminusAuto.stageIdx >= 24 || hasOlympianOnly))
            detected := 25
    }
    if (!detected && reelGui) {
        dr := FindChildByName(reelGui, "darkreel")
        if (dr && IsScreenGuiOrVisibleObject(dr))
            detected := 24
    }
    if (!detected && ctx.bar) {
        ch := TickCharybdisState(ctx)
        if (ch && ch.fill != "")
            detected := 17
    }
    if (!detected && ctx.playerbar) {
        bl := TickBloopState(ctx)
        if (bl && bl.charge != "")
            detected := 7
    }
    if (!detected || detected = g_TerminusAuto.stageIdx)
        return
    prev := g_TerminusAuto.stageIdx
    if (detected = 1 && prev > 1) {
        RecordTerminusOutcome(prev, "lost")
        SendTerminusStageWebhook(prev, "lost", Round(Macro.stagePeakProgress, 1), Max(1, g_TerminusAuto.runCount))
        g_TerminusAuto.runCount += 1
        g_TerminusAuto.runStartedAt := A_TickCount
    }
    g_TerminusAuto.stageIdx := detected
    g_TerminusAuto.lateStage := (detected >= 22 && detected <= 25) ? detected : 0
    AppendTerminusDeepLog("=== RESYNC STAGE #" prev " -> #" detected " (RUN #" g_TerminusAuto.runCount ") ===", true)
}

AppendTerminusBloopTelemetry(ctx, tMs, lines) {
    global Macro, Controller

    if (!IsObject(ctx) || !ctx.playerbar)
        return
    st := TickBloopState(ctx)
    if (!st)
        return
    fillStr := (st.fill = "" ? "n/a" : Round(st.fill, 3))
    chgStr := (st.charge = "" ? "n/a" : Round(st.charge, 3))
    dip := (IsObject(Controller) && Controller.HasOwnProp("bloopDipUntil") && Controller.bloopDipUntil) ? 1 : 0
    lines.Push("t=" tMs " bloop smooth=" fillStr " charge=" chgStr " warn=" (st.warn ? 1 : 0) " lock=" (st.locked ? 1 : 0) " prog=" (Macro.progressPercent = "" ? "n/a" : Macro.progressPercent) " dip=" dip)
}

AppendTerminusCharybdisTelemetry(ctx, tMs, lines) {
    global Macro, Controller

    if (!IsObject(ctx) || !ctx.bar)
        return
    st := TickCharybdisState(ctx)
    if (!st)
        return
    fillStr := (st.fill = "" ? "n/a" : Round(st.fill, 3))
    dip := (IsObject(Controller) && Controller.HasOwnProp("charybdisDipUntil") && Controller.charybdisDipUntil) ? 1 : 0
    lines.Push("t=" tMs " charybdis danger=" fillStr " warn=" (st.warn ? 1 : 0) " prog=" (Macro.progressPercent = "" ? "n/a" : Macro.progressPercent) " dip=" dip)
}

CollectTerminusExtraScreenGuis(tMs, budget, lines) {
    static keywords := ["boss", "terminus", "hunt", "event", "attack", "hazard", "challenge", "alert", "meter", "bloop"]

    playerGui := FindPlayerGui()
    if (!playerGui)
        return
    for sg in ReadChildren(playerGui) {
        if (budget.count >= budget.limit)
            return
        try {
            if (ReadClassName(sg) != "ScreenGui" || !IsScreenGuiOrVisibleObject(sg))
                continue
            nm := ReadInstanceName(sg)
            low := StrLower(nm)
            if (low = "reel" || low = "admineventui" || low = "timeevent" || low = "skinalertui" || low = "challenges")
                continue
            for kw in keywords {
                if (InStr(low, kw)) {
                    DumpTerminusSubtreeDeep(sg, nm, 0, tMs, budget, lines)
                    break
                }
            }
        }
    }
}

DumpTerminusSubtreeDeep(nodeAddr, path, depth, tMs, budget, lines) {
    global g_TerminusAuto, TERMINUS_DEEP_MAX_DEPTH

    if (!nodeAddr || depth > TERMINUS_DEEP_MAX_DEPTH || budget.count >= budget.limit)
        return
    budget.count += 1
    try {
        cls := ReadClassName(nodeAddr)
        if (cls = "Sound" || IsTerminusCosmeticClass(cls))
            return
        vis := IsScreenGuiOrVisibleObject(nodeAddr) ? 1 : 0
        key := path "|" vis
        if (!g_TerminusAuto.stageSeenPaths.Has(key)) {
            g_TerminusAuto.stageSeenPaths[key] := true
            lines.Push(FormatTerminusDeepNodeLine(nodeAddr, path, depth, tMs, cls, vis))
        }
        if (depth >= TERMINUS_DEEP_MAX_DEPTH)
            return
        for ch in ReadChildren(nodeAddr) {
            if (budget.count >= budget.limit)
                return
            chName := ReadInstanceName(ch)
            DumpTerminusSubtreeDeep(ch, path "/" (chName != "" ? chName : "?"), depth + 1, tMs, budget, lines)
        }
    }
}


FormatTerminusDeepNodeLine(nodeAddr, path, depth, tMs, cls, vis) {
    px := "?", py := "?", sx := "?", sy := "?", txt := ""
    try {
        p := ReadFramePosition(nodeAddr)
        px := Round(p.X, 4), py := Round(p.Y, 4)
    }
    try {
        ys := ReadFrameScaleY(nodeAddr)
        if (ys != "")
            py := Round(ys, 4)
    }
    try {
        s := ReadFrameSize(nodeAddr)
        sx := Round(s.X, 4), sy := Round(s.Y, 4)
    }
    if (cls = "TextLabel" || cls = "TextButton" || cls = "TextBox") {
        try txt := SanitizeTerminusLogText(ReadGuiText(nodeAddr))
    }
    return "t=" tMs " d=" depth " path=" path " cls=" cls " vis=" vis
        . " pos=(" px "," py ") size=(" sx "," sy ")" (txt != "" ? " txt=" txt : "")
}

JoinTerminusLines(lines) {
    out := ""
    for i, line in lines
        out .= (i > 1 ? "`n" : "") line
    return out
}
