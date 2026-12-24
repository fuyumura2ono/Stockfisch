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
global AUTO_HARPOON_SWIM_STOP_DIST := 25.0
global AUTO_HARPOON_SWIM_RESUME_DIST := 40.0
global AUTO_HARPOON_ALT_START := 8.0
global AUTO_HARPOON_ALT_STOP := 4.0
global AUTO_HARPOON_YAW_START := 0.14
global AUTO_HARPOON_YAW_STOP := 0.06
global AUTO_HARPOON_WANDER_AFTER_MS := 60000
global AUTO_HARPOON_WANDER_STUCK_MS := 10000
global g_AutoHarpoon := CreateAutoHarpoonState()

CreateAutoHarpoonState() {
    return {
        roamingAddr: 0,
        lastShotAt: 0,
        shotsFired: 0,
        prevFishAddr: 0,
        prevPos: "",
        prevAt: 0,
        crosshairGui: 0,
        crosshairFrame: 0,
        moveForwardHeld: false,
        moveUpHeld: false,
        moveDownHeld: false,
        turnLeftHeld: false,
        turnRightHeld: false,
        lastHarpoonAt: 0,
        wanderUntil: 0,
        wanderNextTurnAt: 0,
        wanderTurnUntil: 0,
        wanderTurnDir: 0,
        statusText: ""
    }
}

IsAutoHarpoonRuntimeEnabled() {
    global MAIN
    return MAIN.Has("auto_harpoon_enabled") && MAIN["auto_harpoon_enabled"] ? true : false
}

IsAutoHarpoonAfkMoveEnabled() {
    global USERPREFS
    return USERPREFS.Has("auto_harpoon_afk_move") && USERPREFS["auto_harpoon_afk_move"] ? true : false
}

SetAutoHarpoonAfkMoveEnabled(enabled) {
    global USERPREFS, SETTINGS

    val := enabled ? 1 : 0
    USERPREFS["auto_harpoon_afk_move"] := val
    SETTINGS["user"]["auto_harpoon_afk_move"] := val
    if (!val)
        ReleaseAutoHarpoonMovement()
    SaveSettingsFile()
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
    g_AutoHarpoon.lastHarpoonAt := A_TickCount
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

    ReleaseAutoHarpoonMovement()
    Macro.cycleEnabled := false
    Macro.phase := "OFF"
    g_AutoHarpoon.statusText := ""
    HideArrowOverlay(g_HarpoonEsp)
    UpdateHarpoonSpearStatusUi()
    UpdateMacroStatus("OFF", "---", "---")
}

ReleaseAutoHarpoonMovement() {
    global g_AutoHarpoon

    if (g_AutoHarpoon.moveForwardHeld) {
        SendInput("{w up}")
        g_AutoHarpoon.moveForwardHeld := false
    }
    if (g_AutoHarpoon.moveUpHeld) {
        SendInput("{e up}")
        g_AutoHarpoon.moveUpHeld := false
    }
    if (g_AutoHarpoon.moveDownHeld) {
        SendInput("{q up}")
        g_AutoHarpoon.moveDownHeld := false
    }
    if (g_AutoHarpoon.turnLeftHeld) {
        SendInput("{Left up}")
        g_AutoHarpoon.turnLeftHeld := false
    }
    if (g_AutoHarpoon.turnRightHeld) {
        SendInput("{Right up}")
        g_AutoHarpoon.turnRightHeld := false
    }
}

SetAutoHarpoonMoveKey(field, key, want) {
    global g_AutoHarpoon

    held := g_AutoHarpoon.%field%
    if (want && !held) {
        SendInput("{" key " down}")
        g_AutoHarpoon.%field% := true
    } else if (!want && held) {
        SendInput("{" key " up}")
        g_AutoHarpoon.%field% := false
    }
}

GetAutoHarpoonMoveTags() {
    global g_AutoHarpoon
    s := ""
    if (g_AutoHarpoon.moveForwardHeld)
        s .= "W"
    if (g_AutoHarpoon.turnLeftHeld)
        s .= "L"
    if (g_AutoHarpoon.turnRightHeld)
        s .= "R"
    if (g_AutoHarpoon.moveUpHeld)
        s .= "E"
    if (g_AutoHarpoon.moveDownHeld)
        s .= "Q"
    return s
}

UpdateAutoHarpoonAfkMovement(target) {
    global g_AutoHarpoon
    global AUTO_HARPOON_SWIM_STOP_DIST, AUTO_HARPOON_SWIM_RESUME_DIST
    global AUTO_HARPOON_ALT_START, AUTO_HARPOON_ALT_STOP
    global AUTO_HARPOON_YAW_START, AUTO_HARPOON_YAW_STOP

    if (!IsAutoHarpoonAfkMoveEnabled()) {
        ReleaseAutoHarpoonMovement()
        return
    }
    rootPos := GetCharacterRootPosition()
    if (!IsObject(rootPos) || !IsObject(target.view) || target.view.Length < 16) {
        ReleaseAutoHarpoonMovement()
        return
    }

    dx := target.pos[1] - rootPos[1]
    dy := target.pos[2] - rootPos[2]
    dz := target.pos[3] - rootPos[3]
    horizDist := Sqrt(dx * dx + dz * dz)

    v := target.view
    fLen := Sqrt(v[13] * v[13] + v[15] * v[15])
    rLen := Sqrt(v[1] * v[1] + v[3] * v[3])
    fx := fLen > 0.001 ? v[13] / fLen : 0.0
    fz := fLen > 0.001 ? v[15] / fLen : -1.0
    rx := rLen > 0.001 ? v[1] / rLen : 1.0
    rz := rLen > 0.001 ? v[3] / rLen : 0.0
    fwdDot := dx * fx + dz * fz
    rightDot := dx * rx + dz * rz
    yawErr := DllCall("msvcrt\atan2", "Double", rightDot, "Double", fwdDot, "Double")

    yawThreshRight := g_AutoHarpoon.turnRightHeld ? AUTO_HARPOON_YAW_STOP : AUTO_HARPOON_YAW_START
    yawThreshLeft := g_AutoHarpoon.turnLeftHeld ? AUTO_HARPOON_YAW_STOP : AUTO_HARPOON_YAW_START
    wantRight := (yawErr > yawThreshRight)
    wantLeft := (yawErr < -yawThreshLeft)

    distThresh := g_AutoHarpoon.moveForwardHeld ? AUTO_HARPOON_SWIM_STOP_DIST : AUTO_HARPOON_SWIM_RESUME_DIST
    wantForward := (horizDist > distThresh) && (Abs(yawErr) < 1.57)

    upThresh := g_AutoHarpoon.moveUpHeld ? AUTO_HARPOON_ALT_STOP : AUTO_HARPOON_ALT_START
    downThresh := g_AutoHarpoon.moveDownHeld ? AUTO_HARPOON_ALT_STOP : AUTO_HARPOON_ALT_START
    wantUp := (dy > upThresh)
    wantDown := (dy < -downThresh)

    SetAutoHarpoonMoveKey("turnLeftHeld", "Left", wantLeft)
    SetAutoHarpoonMoveKey("turnRightHeld", "Right", wantRight)
    SetAutoHarpoonMoveKey("moveForwardHeld", "w", wantForward)
    SetAutoHarpoonMoveKey("moveUpHeld", "e", wantUp)
    SetAutoHarpoonMoveKey("moveDownHeld", "q", wantDown)
}

UpdateAutoHarpoonWander() {
    global g_AutoHarpoon

    now := A_TickCount
    if (now >= g_AutoHarpoon.wanderNextTurnAt) {
        g_AutoHarpoon.wanderTurnDir := Random(0, 1) ? 1 : -1
        g_AutoHarpoon.wanderTurnUntil := now + Random(450, 1000)
        g_AutoHarpoon.wanderNextTurnAt := now + Random(2500, 4500)
    }
    turning := (now < g_AutoHarpoon.wanderTurnUntil)
    SetAutoHarpoonMoveKey("moveForwardHeld", "w", true)
    SetAutoHarpoonMoveKey("moveUpHeld", "e", false)
    SetAutoHarpoonMoveKey("moveDownHeld", "q", false)
    SetAutoHarpoonMoveKey("turnLeftHeld", "Left", turning && g_AutoHarpoon.wanderTurnDir < 0)
    SetAutoHarpoonMoveKey("turnRightHeld", "Right", turning && g_AutoHarpoon.wanderTurnDir > 0)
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
    global AUTO_HARPOON_WANDER_AFTER_MS, AUTO_HARPOON_WANDER_STUCK_MS

    if (!Macro.cycleEnabled || CameraDragActive() || !WinActive("ahk_exe " ROBLOX_INSTANCE) || !IsMemoryReady()) {
        ReleaseAutoHarpoonMovement()
        HideArrowOverlay(g_HarpoonEsp)
        return
    }

    try {
        now := A_TickCount
        if (ProcessHarpoonMinigame()) {
            g_AutoHarpoon.lastHarpoonAt := now
            g_AutoHarpoon.wanderUntil := 0
            ReleaseAutoHarpoonMovement()
            HideArrowOverlay(g_HarpoonEsp)
            SetAutoHarpoonStatus("Pulling hooked fish! [Shots:" g_AutoHarpoon.shotsFired "]")
            return
        }

        if (IsAutoHarpoonAfkMoveEnabled() && now < g_AutoHarpoon.wanderUntil) {
            HideArrowOverlay(g_HarpoonEsp)
            UpdateAutoHarpoonWander()
            SetAutoHarpoonStatus("Wandering (unstuck) [" GetAutoHarpoonMoveTags() "]")
            return
        }

        target := FindBestRoamingFishTarget()
        if (!IsObject(target)) {
            g_AutoHarpoon.prevFishAddr := 0
            g_AutoHarpoon.prevPos := ""
            HideArrowOverlay(g_HarpoonEsp)
            if (IsAutoHarpoonAfkMoveEnabled() && (now - g_AutoHarpoon.lastHarpoonAt) >= AUTO_HARPOON_WANDER_AFTER_MS) {
                UpdateAutoHarpoonWander()
                SetAutoHarpoonStatus("Wandering (no fish 60s+) [" GetAutoHarpoonMoveTags() "]")
            } else {
                ReleaseAutoHarpoonMovement()
                SetAutoHarpoonStatus("Scanning roaming fish... [Shots:" g_AutoHarpoon.shotsFired "]")
            }
            return
        }

        if (IsAutoHarpoonAfkMoveEnabled() && (now - g_AutoHarpoon.lastHarpoonAt) >= AUTO_HARPOON_WANDER_AFTER_MS) {
            g_AutoHarpoon.wanderUntil := now + AUTO_HARPOON_WANDER_STUCK_MS
            g_AutoHarpoon.lastHarpoonAt := now
            HideArrowOverlay(g_HarpoonEsp)
            UpdateAutoHarpoonWander()
            SetAutoHarpoonStatus("Wandering (unstuck) [" GetAutoHarpoonMoveTags() "]")
            return
        }

        UpdateAutoHarpoonAfkMovement(target)

        if (!target.inRange) {
            g_AutoHarpoon.prevFishAddr := 0
            g_AutoHarpoon.prevPos := ""
            RenderArrowOverlay(g_HarpoonEsp, target.pos, target.name)
            mv := GetAutoHarpoonMoveTags()
            SetAutoHarpoonStatus("Tracking " target.name " (" Round(target.dist) "m)" (mv != "" ? " [" mv "]" : " [Out of range]"))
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

        MoveAutoHarpoonCursor(screenPt[1], screenPt[2])
        Sleep(18)
        if (!IsHarpoonReticleRed(screenPt[1], screenPt[2])) {
            RenderArrowOverlay(g_HarpoonEsp, target.pos, target.name)
            SetAutoHarpoonStatus("No red reticle: " target.name " (" Round(target.dist) "m)")
            return
        }

        HideArrowOverlay(g_HarpoonEsp)
        SetAutoHarpoonStatus("Locked " target.name " (" Round(target.dist) "m) [Shots:" g_AutoHarpoon.shotsFired "]")
        ClickAutoHarpoon()
    } catch {
        g_AutoHarpoon.roamingAddr := 0
        ReleaseAutoHarpoonMovement()
        HideArrowOverlay(g_HarpoonEsp)
    }
}

GetHarpoonCrosshairFrame() {
    global g_AutoHarpoon

    pg := FindPlayerGui()
    if (!pg)
        return 0
    if (!IsCachedPath(g_AutoHarpoon.crosshairGui, pg, ["HarpoonCrosshair"])) {
        g_AutoHarpoon.crosshairGui := FindChildByName(pg, "HarpoonCrosshair")
        g_AutoHarpoon.crosshairFrame := 0
    }
    gui := g_AutoHarpoon.crosshairGui
    if (!gui || !IsTopGuiVisible(gui))
        return 0
    if (!IsCachedPath(g_AutoHarpoon.crosshairFrame, gui, ["Frame"]))
        g_AutoHarpoon.crosshairFrame := FindChildByName(gui, "Frame")
    return g_AutoHarpoon.crosshairFrame
}

IsPixelRedReticle(sx, sy) {
    try {
        c := PixelGetColor(Round(sx), Round(sy), "RGB")
        r := (c >> 16) & 0xFF
        g := (c >> 8) & 0xFF
        b := c & 0xFF
        return (r >= 200 && g <= 105 && b <= 105)
    }
    return false
}

IsHarpoonReticleRed(fallbackX, fallbackY) {
    global ROBLOX_INSTANCE

    frame := GetHarpoonCrosshairFrame()
    if (!frame || !ReadGuiObjectVisible(frame))
        return false

    wx := 0, wy := 0, ww := 0, wh := 0
    WinGetClientPos(&wx, &wy, &ww, &wh, "ahk_exe " ROBLOX_INSTANCE)
    b := ReadGuiBounds(frame)
    cx := b ? (wx + b.x + b.w * 0.5) : fallbackX
    cy := b ? (wy + b.y + b.h * 0.5) : fallbackY
    halfW := b ? Max(2, b.w * 0.35) : 4
    halfH := b ? Max(2, b.h * 0.35) : 4

    prevMode := A_CoordModePixel
    CoordMode("Pixel", "Screen")
    try {
        pts := [
            [cx, cy],
            [cx - halfW, cy],
            [cx + halfW, cy],
            [cx, cy - halfH],
            [cx, cy + halfH]
        ]
        for pt in pts {
            if (IsPixelRedReticle(pt[1], pt[2]))
                return true
        }
    } finally {
        CoordMode("Pixel", prevMode)
    }
    return false
}

MoveAutoHarpoonCursor(sx, sy) {
    prevMode := A_CoordModeMouse
    CoordMode("Mouse", "Screen")
    try {
        if CameraDragActive()
            return
        MouseMove(Round(sx), Round(sy), 0)
    } finally {
        CoordMode("Mouse", prevMode)
    }
}

ClickAutoHarpoon() {
    global g_AutoHarpoon, AUTO_HARPOON_SHOT_COOLDOWN_MS

    now := A_TickCount
    if ((now - g_AutoHarpoon.lastShotAt) >= AUTO_HARPOON_SHOT_COOLDOWN_MS) {
        if CameraDragActive()
            return
        Click()
        g_AutoHarpoon.lastShotAt := A_TickCount
        g_AutoHarpoon.shotsFired += 1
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
