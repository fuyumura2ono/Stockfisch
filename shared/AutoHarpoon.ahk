; ============================================================================
;  StockFisch (fork of OpenMacro XTernal)
;  SPDX-License-Identifier: AGPL-3.0-only
;  Licensed under the GNU Affero General Public License, version 3.0 ONLY.
; ============================================================================
#Requires AutoHotkey v2.0

global AUTO_HARPOON_MAX_DIST := 220.0
global AUTO_HARPOON_SHOT_COOLDOWN_MS := 600
global AUTO_HARPOON_LEAD_SEC := 0.12
global AUTO_HARPOON_MAX_LEAD_STUDS := 12.0
global AUTO_HARPOON_VIEWPORT_MARGIN := 36
global g_AutoHarpoon := CreateAutoHarpoonState()

CreateAutoHarpoonState() {
    return {
        roamingAddr: 0,
        lastShotAt: 0,
        shotsFired: 0,
        prevFishAddr: 0,
        prevPos: "",
        prevAt: 0,
        statusText: ""
    }
}

IsAutoHarpoonRuntimeEnabled() {
    global MAIN
    return MAIN.Has("auto_harpoon_enabled") && MAIN["auto_harpoon_enabled"] ? true : false
}

GetAutoHarpoonFilter() {
    global USERPREFS
    return USERPREFS.Has("auto_harpoon_filter") ? Trim(USERPREFS["auto_harpoon_filter"]) : ""
}

SetAutoHarpoonFilter(filterText) {
    global USERPREFS, SETTINGS

    clean := Trim(filterText)
    USERPREFS["auto_harpoon_filter"] := clean
    SETTINGS["user"]["auto_harpoon_filter"] := clean
    SaveSettingsFile()
}

StartAutoHarpoonCycle() {
    global Macro, g_AutoHarpoon

    EnsureRobloxForegroundCursor()
    g_AutoHarpoon := CreateAutoHarpoonState()
    Macro.cycleEnabled := true
    Macro.phase := "AUTO_HARPOON"
    SetAutoHarpoonStatus("Scanning roaming fish...")
    UpdateMacroStatus("AUTO HARPOON", "---", "---")
}

global g_HarpoonEsp := {
    gui: 0,
    accent: 0x35e67d,
    lastText: "",
    lastAngle: -999
}

StopAutoHarpoonCycle() {
    global Macro, g_AutoHarpoon, g_HarpoonEsp

    Macro.cycleEnabled := false
    Macro.phase := "OFF"
    g_AutoHarpoon.statusText := ""
    HideArrowOverlay(g_HarpoonEsp)
    UpdateHarpoonSpearStatusUi()
    UpdateMacroStatus("OFF", "---", "---")
}

SetAutoHarpoonStatus(msg) {
    global g_AutoHarpoon, HarpoonSpearStatusText

    if (g_AutoHarpoon.statusText = msg)
        return
    g_AutoHarpoon.statusText := msg
    if (IsSet(HarpoonSpearStatusText) && HarpoonSpearStatusText)
        HarpoonSpearStatusText.Value := "Status: " msg
}

UpdateAutoHarpoonPhase() {
    global Macro, g_AutoHarpoon, g_HarpoonEsp, ROBLOX_INSTANCE, AUTO_HARPOON_SHOT_COOLDOWN_MS

    if (!Macro.cycleEnabled || CameraDragActive() || !WinActive("ahk_exe " ROBLOX_INSTANCE) || !IsMemoryReady()) {
        HideArrowOverlay(g_HarpoonEsp)
        return
    }

    try {
        if (ProcessHarpoonMinigame()) {
            HideArrowOverlay(g_HarpoonEsp)
            SetAutoHarpoonStatus("Pulling hooked fish! [Shots:" g_AutoHarpoon.shotsFired "]")
            return
        }

        target := FindBestRoamingFishTarget()
        if (!IsObject(target)) {
            g_AutoHarpoon.prevFishAddr := 0
            g_AutoHarpoon.prevPos := ""
            HideArrowOverlay(g_HarpoonEsp)
            SetAutoHarpoonStatus("Scanning roaming fish... [Shots:" g_AutoHarpoon.shotsFired "]")
            return
        }

        if (!target.inRange) {
            g_AutoHarpoon.prevFishAddr := 0
            g_AutoHarpoon.prevPos := ""
            RenderArrowOverlay(g_HarpoonEsp, target.pos, target.name)
            SetAutoHarpoonStatus("Tracking " target.name " (" Round(target.dist) "m) [Out of range]")
            return
        }

        aimPos := ComputeAutoHarpoonLeadPos(target.addr, target.pos)
        vp := TryProjectRoamingPos(target.view, aimPos, target.viewport)
        if (!IsObject(vp))
            vp := target.vp

        screenPt := ViewportToScreen(vp[1], vp[2])
        if (IsPointOverHudUi(screenPt[1], screenPt[2])) {
            RenderArrowOverlay(g_HarpoonEsp, target.pos, target.name)
            SetAutoHarpoonStatus("Blocked by HUD: " target.name " (" Round(target.dist) "m)")
            return
        }

        ProbeHarpoonReticleOnce()
        HideArrowOverlay(g_HarpoonEsp)
        SetAutoHarpoonStatus("Aiming " target.name " (" Round(target.dist) "m) [Shots:" g_AutoHarpoon.shotsFired "]")
        FireAutoHarpoonAt(screenPt[1], screenPt[2])
    } catch {
        g_AutoHarpoon.roamingAddr := 0
        HideArrowOverlay(g_HarpoonEsp)
    }
}

ProbeHarpoonReticleOnce() {
    global APPDATA_DIR
    static logged := false
    if (logged)
        return
    logged := true
    try {
        pg := FindPlayerGui()
        if (!pg)
            return
        dir := APPDATA_DIR "\rod-data"
        if !DirExist(dir)
            DirCreate(dir)
        out := "=== HARPOON RETICLE SCAN " FormatTime(, "yyyy-MM-dd HH:mm:ss") " ===`n"
        tops := ReadChildren(pg)
        out .= "TOPS (" tops.Length "):`n"
        for top in tops {
            tNm := ReadInstanceName(top)
            tCls := ReadClassName(top)
            vis := IsTopGuiVisible(top)
            out .= "  " tNm " [" tCls "] vis=" (vis ? 1 : 0) " kids=" ReadChildren(top).Length "`n"
            tLow := StrLower(tNm)
            if (!vis || tLow = "chat" || tLow = "bubblechat" || tLow = "freecam" || tLow = "topbar" || tLow = "backpack" || tLow = "hotbar" || tLow = "wiringgui")
                continue
            stack := [{ addr: top, p: tNm, d: 0 }]
            visited := 0
            while (stack.Length && visited < 600) {
                e := stack.Pop()
                visited += 1
                cls := ReadClassName(e.addr)
                if (InStr(cls, "UI") = 1)
                    continue
                if (e.d > 0 && !ReadGuiObjectVisible(e.addr))
                    continue
                nmLow := StrLower(ReadInstanceName(e.addr))
                b := (cls = "ImageLabel" || cls = "ImageButton" || cls = "Frame" || cls = "ViewportFrame") ? ReadGuiBounds(e.addr) : 0
                isSmall := b && b.w >= 6 && b.w <= 260 && b.h >= 6 && b.h <= 260
                if (RegExMatch(nmLow, "(cross|retic|harp|aim|curs|dot|ring|hit|mark|target|lock|scope|spear|mouse|pointer|circle|center)") || (isSmall && !InStr(StrLower(e.p), "hud/"))) {
                    bs := b ? (" x=" Round(b.x) " y=" Round(b.y) " w=" Round(b.w) " h=" Round(b.h)) : ""
                    out .= "    " e.p " [" cls "]" bs "`n"
                }
                if (e.d < 5 && (cls = "ScreenGui" || cls = "Frame" || cls = "CanvasGroup" || cls = "ImageLabel" || cls = "ImageButton")) {
                    for ch in ReadChildren(e.addr)
                        stack.Push({ addr: ch, p: e.p "/" ReadInstanceName(ch), d: e.d + 1 })
                }
            }
        }
        FileAppend(out, dir "\harpoon_reticle.log", "UTF-8")
    }
}

IsPointOverHudUi(sx, sy) {
    global ROBLOX_INSTANCE
    wx := 0, wy := 0, ww := 0, wh := 0
    WinGetClientPos(&wx, &wy, &ww, &wh, "ahk_exe " ROBLOX_INSTANCE)
    ; Bottom hotbar safe zone.
    if (wh > 0 && sy >= (wy + wh - 115))
        return true
    ; Top-middle Shop / Menu / Aquariums bar safe zone.
    if (ww > 0 && wh > 0 && sy <= (wy + 82) && sx >= (wx + ww * 0.25) && sx <= (wx + ww * 0.75))
        return true
    try {
        hotbar := GetHotbarGui()
        if (hotbar) {
            for slot in ReadChildren(hotbar) {
                if (ReadInstanceName(slot) != "ItemTemplate")
                    continue
                b := ReadGuiBounds(slot)
                if (b && sx >= (wx + b.x - 8) && sx <= (wx + b.x + b.w + 8) && sy >= (wy + b.y - 8) && sy <= (wy + b.y + b.h + 8))
                    return true
            }
        }
    }
    return false
}

FireAutoHarpoonAt(sx, sy) {
    global g_AutoHarpoon, AUTO_HARPOON_SHOT_COOLDOWN_MS

    prevMode := A_CoordModeMouse
    CoordMode("Mouse", "Screen")
    try {
        if CameraDragActive()
            return
        MouseMove(Round(sx), Round(sy), 0)
        now := A_TickCount
        if ((now - g_AutoHarpoon.lastShotAt) >= AUTO_HARPOON_SHOT_COOLDOWN_MS) {
            Sleep(12)
            if CameraDragActive()
                return
            Click()
            g_AutoHarpoon.lastShotAt := A_TickCount
            g_AutoHarpoon.shotsFired += 1
        }
    } finally {
        CoordMode("Mouse", prevMode)
    }
}

GetRoamingFishFolder() {
    global g_AutoHarpoon

    dm := GetDataModel()
    ws := dm ? FindChildByName(dm, "Workspace") : 0
    if (!ws)
        return 0
    if (!IsCachedPath(g_AutoHarpoon.roamingAddr, ws, ["active", "roamingFish"]))
        g_AutoHarpoon.roamingAddr := FindChildPath(ws, ["active", "roamingFish"])
    return g_AutoHarpoon.roamingAddr
}

GetCharacterRootPosition() {
    global OFFSETS

    char := GetCharacterModel()
    if (!char)
        return ""
    root := FindChildByName(char, "HumanoidRootPart")
    if (!root)
        return ""
    prim := ReadPointer(root + (OFFSETS["PartPrimitive"] + 0))
    return prim ? ReadFloats(prim + (OFFSETS["PrimitivePosition"] + 0), 3) : ""
}

FindBestRoamingFishTarget() {
    global AUTO_HARPOON_MAX_DIST

    rf := GetRoamingFishFolder()
    if (!rf)
        return ""
    view := ReadViewMatrix()
    viewport := ReadViewportSize()
    if (!IsObject(viewport) || viewport.Length < 2 || viewport[1] <= 0 || viewport[2] <= 0)
        return ""
    rootPos := GetCharacterRootPosition()
    tokens := ParseAutoHarpoonFilterTokens(GetAutoHarpoonFilter())

    best := ""
    bestScore := 999999.0
    espBest := ""
    espBestDist := 999999.0
    cx := viewport[1] * 0.5
    cy := viewport[2] * 0.5

    for rarityNode in ReadChildren(rf) {
        rarityName := ReadInstanceName(rarityNode)
        for fishModel in ReadChildren(rarityNode) {
            rawName := ReadInstanceName(fishModel)
            fishName := CleanRoamingFishName(rawName)
            if (!MatchesAutoHarpoonFilter(fishName, rarityName, tokens))
                continue
            pos := ReadRoamingFishPosition(fishModel)
            if (!IsObject(pos))
                continue
            dist := IsObject(rootPos) ? Dist3D(rootPos, pos) : 0.0
            if (dist < espBestDist) {
                espBestDist := dist
                espBest := { addr: fishModel, name: fishName, rarity: rarityName, pos: pos, dist: dist, vp: "", view: view, viewport: viewport, inRange: false }
            }
            if (dist > AUTO_HARPOON_MAX_DIST)
                continue
            vp := TryProjectRoamingPos(view, pos, viewport)
            if (!IsObject(vp))
                continue
            screenDist := Sqrt((vp[1] - cx) ** 2 + (vp[2] - cy) ** 2)
            score := (dist * 2.0) + (screenDist * 0.25)
            if (score < bestScore) {
                bestScore := score
                best := { addr: fishModel, name: fishName, rarity: rarityName, pos: pos, dist: dist, vp: vp, view: view, viewport: viewport, inRange: true }
            }
        }
    }
    return IsObject(best) ? best : espBest
}

ReadRoamingFishPosition(fishModel) {
    global OFFSETS

    part := FindChildByName(fishModel, "Center")
    if (!part)
        part := FindChildByName(fishModel, "Hitbox")
    if (!part)
        return ""
    prim := ReadPointer(part + (OFFSETS["PartPrimitive"] + 0))
    return prim ? ReadFloats(prim + (OFFSETS["PrimitivePosition"] + 0), 3) : ""
}

TryProjectRoamingPos(view, pos, viewport) {
    try {
        vp := ProjectToViewport(view, pos)
        return IsViewportPointUsable(vp, viewport) ? vp : ""
    } catch {
        return ""
    }
}

IsViewportPointUsable(vp, viewport) {
    global AUTO_HARPOON_VIEWPORT_MARGIN
    if (!IsObject(vp) || vp.Length < 2)
        return false
    m := AUTO_HARPOON_VIEWPORT_MARGIN
    return (vp[1] >= m && vp[1] <= (viewport[1] - m) && vp[2] >= m && vp[2] <= (viewport[2] - m))
}

ComputeAutoHarpoonLeadPos(fishAddr, pos) {
    global g_AutoHarpoon, AUTO_HARPOON_LEAD_SEC, AUTO_HARPOON_MAX_LEAD_STUDS

    now := A_TickCount
    out := [pos[1], pos[2], pos[3]]
    if (g_AutoHarpoon.prevFishAddr = fishAddr && IsObject(g_AutoHarpoon.prevPos)) {
        dt := (now - g_AutoHarpoon.prevAt) / 1000.0
        if (dt >= 0.015 && dt <= 0.35) {
            dx := ((pos[1] - g_AutoHarpoon.prevPos[1]) / dt) * AUTO_HARPOON_LEAD_SEC
            dy := ((pos[2] - g_AutoHarpoon.prevPos[2]) / dt) * AUTO_HARPOON_LEAD_SEC
            dz := ((pos[3] - g_AutoHarpoon.prevPos[3]) / dt) * AUTO_HARPOON_LEAD_SEC
            mag := Sqrt(dx * dx + dy * dy + dz * dz)
            if (mag > AUTO_HARPOON_MAX_LEAD_STUDS && mag > 0.001) {
                scale := AUTO_HARPOON_MAX_LEAD_STUDS / mag
                dx *= scale, dy *= scale, dz *= scale
            }
            out := [pos[1] + dx, pos[2] + dy, pos[3] + dz]
        }
    }
    g_AutoHarpoon.prevFishAddr := fishAddr
    g_AutoHarpoon.prevPos := pos
    g_AutoHarpoon.prevAt := now
    return out
}

CleanRoamingFishName(rawName) {
    pos := InStr(rawName, "_", , -1)
    return (pos > 1) ? SubStr(rawName, 1, pos - 1) : rawName
}

ParseAutoHarpoonFilterTokens(filterText) {
    tokens := []
    if (filterText = "")
        return tokens
    for part in StrSplit(filterText, ",") {
        t := StrLower(Trim(part))
        if (t != "")
            tokens.Push(t)
    }
    return tokens
}

MatchesAutoHarpoonFilter(fishName, rarityName, tokens) {
    if (tokens.Length = 0)
        return true
    lf := StrLower(fishName)
    lr := StrLower(rarityName)
    for t in tokens {
        if (InStr(lf, t) || InStr(lr, t))
            return true
    }
    return false
}

Dist3D(a, b) {
    dx := a[1] - b[1], dy := a[2] - b[2], dz := a[3] - b[3]
    return Sqrt(dx * dx + dy * dy + dz * dz)
}
