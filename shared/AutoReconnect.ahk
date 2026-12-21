#Requires AutoHotkey v2.0

global g_Reconnect := {
    path: APPDATA_DIR "\last_spot.json",
    spot: 0,
    state: "WATCH",
    lastSaveAt: 0,
    lastLaunchAt: 0,
    wasRunning: false
}

global RECONNECT_POLL_MS := 2500
global RECONNECT_MAX_WALK_DIST := 150.0
global RECONNECT_ARRIVE_DIST := 6.5

IsAutoReconnectEnabled() {
    global USERPREFS
    return USERPREFS.Has("auto_reconnect_enabled") && USERPREFS["auto_reconnect_enabled"] ? true : false
}

SetAutoReconnectEnabled(enabled) {
    global USERPREFS, SETTINGS
    val := enabled ? 1 : 0
    USERPREFS["auto_reconnect_enabled"] := val
    SETTINGS["user"]["auto_reconnect_enabled"] := val
    SaveSettingsFile()
    if (val)
        StartAutoReconnect()
    else
        StopAutoReconnect()
}

GetReconnectPrivateLink() {
    global USERPREFS
    return USERPREFS.Has("reconnect_private_link") ? Trim(USERPREFS["reconnect_private_link"]) : ""
}

SetReconnectPrivateLink(url) {
    global USERPREFS, SETTINGS
    clean := Trim(url)
    USERPREFS["reconnect_private_link"] := clean
    SETTINGS["user"]["reconnect_private_link"] := clean
    SaveSettingsFile()
}

LoadLastFishingSpot() {
    global g_Reconnect
    if (!FileExist(g_Reconnect.path))
        return
    try {
        d := JSON.parse(FileRead(g_Reconnect.path, "UTF-8"))
        if (IsObject(d) && d.Has("x") && d.Has("y") && d.Has("z") && d.Has("fx") && d.Has("fz")) {
            g_Reconnect.spot := {
                x: d["x"] + 0.0, y: d["y"] + 0.0, z: d["z"] + 0.0,
                fx: d["fx"] + 0.0, fz: d["fz"] + 0.0
            }
        }
    } catch {
    }
}

SaveLastFishingSpot(force := false) {
    global g_Reconnect
    if (!IsMemoryReady() || !IsInFischGame())
        return false
    p := GetCharacterRootPosition()
    v := ReadViewMatrix()
    if (!IsObject(p) || !IsObject(v))
        return false

    ; Camera horizontal forward from view-projection row 4 (matches Appraise.ahk).
    fx := v[13], fz := v[15]
    mag := Sqrt(fx * fx + fz * fz)
    if (mag < 0.001)
        return false
    fx /= mag, fz /= mag

    old := g_Reconnect.spot
    if (!force && IsObject(old)) {
        dx := p[1] - old.x, dz := p[3] - old.z
        dot := fx * old.fx + fz * old.fz
        if (Sqrt(dx * dx + dz * dz) < 5.0 && dot > 0.985)
            return true
    }

    g_Reconnect.spot := { x: p[1], y: p[2], z: p[3], fx: fx, fz: fz }
    try {
        EnsureAppDataDirs()
        f := FileOpen(g_Reconnect.path, "w", "UTF-8-RAW")
        f.Write(JSON.stringify(Map(
            "x", Round(p[1], 1), "y", Round(p[2], 1), "z", Round(p[3], 1),
            "fx", Round(fx, 4), "fz", Round(fz, 4)
        )))
        f.Close()
    }
    return true
}

StartAutoReconnect() {
    global g_Reconnect, RECONNECT_POLL_MS
    LoadLastFishingSpot()
    g_Reconnect.state := "WATCH"
    g_Reconnect.wasRunning := false
    SetTimer(TickAutoReconnect, RECONNECT_POLL_MS)
}

StopAutoReconnect() {
    global g_Reconnect
    SetTimer(TickAutoReconnect, 0)
    g_Reconnect.state := "WATCH"
}

FindDisconnectPrompt() {
    try {
        dm := GetDataModel()
        if (!dm)
            return 0
        prompt := FindChildPath(dm, ["CoreGui", "RobloxPromptGui", "promptOverlay", "ErrorPrompt"])
        if (!prompt || !ReadGuiObjectVisible(prompt))
            return 0
        return FindReconnectButton(prompt)
    } catch {
        return 0
    }
}

FindReconnectButton(node, depth := 0) {
    if (depth > 10)
        return 0
    for ch in ReadChildren(node) {
        cls := ReadClassName(ch)
        nm := StrLower(ReadInstanceName(ch))
        if ((cls = "TextButton" || cls = "ImageButton") && InStr(nm, "reconnect"))
            return ch
        if (cls = "TextButton" || cls = "TextLabel") {
            t := StrLower(Trim(ReadGuiText(ch)))
            if (t = "reconnect" || InStr(t, "reconnect")) {
                if (cls = "TextButton")
                    return ch
                p := ReadParent(ch)
                while (p) {
                    pCls := ReadClassName(p)
                    if (pCls = "TextButton" || pCls = "ImageButton")
                        return p
                    p := ReadParent(p)
                }
                return ch
            }
        }
        if (cls = "Frame" || cls = "TextButton" || cls = "ImageButton" || cls = "ImageLabel" || cls = "CanvasGroup") {
            f := FindReconnectButton(ch, depth + 1)
            if (f)
                return f
        }
    }
    return 0
}

RotateCameraTowardVector(targetX, targetZ, timeoutMs := 3500, tolDeg := 6.0) {
    global ROBLOX_INSTANCE
    tLen := Sqrt(targetX * targetX + targetZ * targetZ)
    if (tLen < 0.001)
        return false
    tx := targetX / tLen, tz := targetZ / tLen

    if (!WinActive("ahk_exe " ROBLOX_INSTANCE)) {
        WinActivate("ahk_exe " ROBLOX_INSTANCE)
        Sleep(80)
    }

    wx := 0, wy := 0, ww := 0, wh := 0
    WinGetClientPos(&wx, &wy, &ww, &wh, "ahk_exe " ROBLOX_INSTANCE)
    if (ww <= 0 || wh <= 0)
        return false

    cx := Round(wx + ww / 2), cy := Round(wy + wh / 2)
    MouseMove(cx, cy, 0)
    SendInput("{RButton down}")
    Sleep(35)
    start := A_TickCount
    try {
        while ((A_TickCount - start) < timeoutMs) {
            v := ReadViewMatrix()
            if (!IsObject(v))
                break
            fx := v[13], fz := v[15]
            rx := v[1], rz := v[3]
            fLen := Sqrt(fx * fx + fz * fz)
            rLen := Sqrt(rx * rx + rz * rz)
            if (fLen < 0.001 || rLen < 0.001)
                break
            fx /= fLen, fz /= fLen, rx /= rLen, rz /= rLen
            fwd := tx * fx + tz * fz
            rgt := tx * rx + tz * rz
            errDeg := DllCall("msvcrt\atan2", "Double", rgt, "Double", fwd, "Double") * 57.295779513
            if (Abs(errDeg) <= tolDeg)
                return true
            step := Round(Max(-110, Min(110, errDeg * 2.8)))
            if (step = 0)
                step := (errDeg > 0) ? 1 : -1
            DllCall("user32\mouse_event", "UInt", 0x0001, "Int", step, "Int", 0, "UInt", 0, "UPtr", 0)
            Sleep(28)
        }
    } finally {
        SendInput("{RButton up}")
    }
    return false
}

ReturnToSavedSpotAndFish() {
    global g_Reconnect, Macro, ROBLOX_INSTANCE, RECONNECT_MAX_WALK_DIST, RECONNECT_ARRIVE_DIST
    spot := g_Reconnect.spot
    if (!IsObject(spot))
        return false

    if (!WinActive("ahk_exe " ROBLOX_INSTANCE)) {
        WinActivate("ahk_exe " ROBLOX_INSTANCE)
        Sleep(150)
    }

    p := GetCharacterRootPosition()
    if (!IsObject(p))
        return false
    dx := spot.x - p[1], dz := spot.z - p[3]
    dist := Sqrt(dx * dx + dz * dz)
    if (dist > RECONNECT_MAX_WALK_DIST) {
        SendInstantAlert("Auto Reconnect", "Reconnected too far from fishing spot (" Round(dist) "m > " Round(RECONNECT_MAX_WALK_DIST) "m). Not walking.", 0xFF9F43)
        return false
    }

    ; 1) Walk back if not already at spot.
    if (dist > RECONNECT_ARRIVE_DIST) {
        RotateCameraTowardVector(dx, dz, 3500, 8.0)
        SendInput("{w down}")
        walkStart := A_TickCount
        lastCheck := walkStart
        lastPos := p
        try {
            while ((A_TickCount - walkStart) < 15000) {
                Sleep(90)
                p := GetCharacterRootPosition()
                if (!IsObject(p))
                    break
                dx := spot.x - p[1], dz := spot.z - p[3]
                dist := Sqrt(dx * dx + dz * dz)
                if (dist <= RECONNECT_ARRIVE_DIST)
                    break
                if ((A_TickCount - lastCheck) >= 2000) {
                    moved := Sqrt((p[1] - lastPos[1]) ** 2 + (p[3] - lastPos[3]) ** 2)
                    if (moved < 1.0)
                        break
                    lastPos := p
                    lastCheck := A_TickCount
                    SendInput("{w up}")
                    RotateCameraTowardVector(dx, dz, 2000, 8.0)
                    SendInput("{w down}")
                }
            }
        } finally {
            SendInput("{w up}")
        }
        Sleep(200)
    }

    ; 2) Aim back toward the water using saved horizontal direction.
    RotateCameraTowardVector(spot.fx, spot.fz, 3500, 5.0)
    Sleep(250)

    ; 3) Equip rod (slot 1), sync rod/watchers, and resume full macro cycle (including Black Fairy).
    SendInput("{1}")
    Sleep(450)
    try ReadHotbarRodNow()
    MoveCursorToGameCentre()
    Macro.cycleEnabled := true
    StartBlackFairyMacro()
    SyncHarpoonSpearWatcher()
    if (IsTerminusModeRuntimeEnabled())
        StartTerminusCycle()
    else
        StartMacroCycle()
    SendInstantAlert("Auto Reconnect", "Reconnected, walked back to spot, aimed at water, and resumed fishing!", 0x6CD494)
    return true
}

TickAutoReconnect() {
    global g_Reconnect, Macro, ROBLOX_INSTANCE

    if (!IsAutoReconnectEnabled())
        return

    now := A_TickCount
    if (Macro.cycleEnabled && (Macro.phase = "CAST" || Macro.phase = "CASTED" || Macro.phase = "SHAKE" || Macro.phase = "REEL")) {
        g_Reconnect.wasRunning := true
        if ((now - g_Reconnect.lastSaveAt) >= 2000) {
            g_Reconnect.lastSaveAt := now
            SaveLastFishingSpot(false)
        }
    }

    if (g_Reconnect.state = "WATCH") {
        rblxAlive := WinExist("ahk_exe " ROBLOX_INSTANCE) ? true : false
        discBtn := (rblxAlive && IsMemoryReady()) ? FindDisconnectPrompt() : 0

        if ((!rblxAlive && g_Reconnect.wasRunning) || discBtn) {
            if ((now - g_Reconnect.lastLaunchAt) < 20000)
                return
            g_Reconnect.lastLaunchAt := now
            g_Reconnect.state := "WAITING_JOIN"
            Macro.cycleEnabled := false
            SendInstantAlert("Disconnected", "Detected Roblox disconnect. Attempting reconnect...", 0xFF9F43)

            priv := GetReconnectPrivateLink()
            if (priv != "") {
                try Run(priv)
            } else if (discBtn) {
                try {
                    b := ReadGuiBounds(discBtn)
                    if (b && b.w > 10 && b.h > 10) {
                        WinActivate("ahk_exe " ROBLOX_INSTANCE)
                        Sleep(120)
                        wx := 0, wy := 0
                        WinGetClientPos(&wx, &wy, , , "ahk_exe " ROBLOX_INSTANCE)
                        prevMode := A_CoordModeMouse
                        CoordMode("Mouse", "Screen")
                        try {
                            MouseMove(Round(wx + b.x + b.w / 2), Round(wy + b.y + b.h / 2), 0)
                            Sleep(50)
                            Click()
                        } finally {
                            CoordMode("Mouse", prevMode)
                        }
                    }
                }
            }
        }
    } else if (g_Reconnect.state = "WAITING_JOIN") {
        if ((now - g_Reconnect.lastLaunchAt) < 6000)
            return
        if (WinExist("ahk_exe " ROBLOX_INSTANCE)) {
            try {
                if (!IsMemoryReady())
                    AttachToRoblox()
            } catch {
                return
            }
            if (IsMemoryReady() && IsInFischGame() && !FindDisconnectPrompt()) {
                Sleep(3000)
                g_Reconnect.state := "WATCH"
                g_Reconnect.wasRunning := false
                ReturnToSavedSpotAndFish()
            }
        } else if ((now - g_Reconnect.lastLaunchAt) >= 120000) {
            g_Reconnect.state := "WATCH"
            g_Reconnect.wasRunning := false
        }
    }
}

OpenReconnectDialog(*) {
    global g_Reconnect, APPEARANCE
    static hwnd := 0

    if (hwnd && WinExist("ahk_id " hwnd)) {
        WinActivate("ahk_id " hwnd)
        return
    }
    LoadLastFishingSpot()
    pal := GetMaterialPalette(APPEARANCE)
    panel := Gui("+AlwaysOnTop", "StockFisch | Auto Reconnect")
    panel.BackColor := "0x" pal.bg
    ApplyMaterialWindowChrome(panel, pal)
    panel.SetFont("s9 c" pal.text, "Segoe UI")

    MaterialCard(panel, 12, 10, 406, 174, "Auto Reconnect & Return", pal)
    sw := MaterialSwitch(panel, 26, 40, IsAutoReconnectEnabled(), pal.surface, pal)
    panel.AddText("x72 y41 w320 h19 c" pal.text " +Background" pal.surface, "Enable Auto Reconnect & Return to Spot")

    panel.AddText("x26 y74 w90 h18 c" pal.subText " +Background" pal.surface, "Private Link")
    linkEdit := AddMaterialEdit(panel, 112, 70, 292, 22, GetReconnectPrivateLink(), "", pal, pal.surface)
    panel.AddText("x26 y98 w378 h15 c" pal.subText " +Background" pal.surface, "Optional roblox:// or share link. Blank clicks Reconnect button.").SetFont("s8")

    spotTxt := panel.AddText("x26 y120 w378 h18 c" pal.accent " +Background" pal.surface, "")
    spotTxt.SetFont("s8 bold")
    updateSpotTxt() {
        if (IsObject(g_Reconnect.spot)) {
            s := g_Reconnect.spot
            ang := Round(DllCall("msvcrt\atan2", "Double", s.fz, "Double", s.fx, "Double") * 57.295779513)
            spotTxt.Value := "Saved: (" Round(s.x) ", " Round(s.y) ", " Round(s.z) ")  |  Aim: " ang " deg"
        } else {
            spotTxt.Value := "Saved: none (auto-saves while fishing)"
        }
    }
    updateSpotTxt()

    saveSpotBtn := button(panel, "Save Spot Here", 26, 146, {w: 132, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    testWalkBtn := button(panel, "Test Return", 170, 146, {w: 112, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    saveBtn := button(panel, "Save", 294, 146, {w: 110, h: 26, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})

    onSaveSpot(*) {
        if (SaveLastFishingSpot(true))
            updateSpotTxt()
        else
            MsgBox("Attach to Fisch first.", "Auto Reconnect")
    }
    onSave(*) {
        SetReconnectPrivateLink(linkEdit.Value)
        SetAutoReconnectEnabled(sw.Value)
        hwnd := 0
        panel.Destroy()
    }
    onClose(*) {
        hwnd := 0
        panel.Destroy()
    }

    saveSpotBtn.OnEvent("Click", onSaveSpot)
    testWalkBtn.OnEvent("Click", (*) => ReturnToSavedSpotAndFish())
    saveBtn.OnEvent("Click", onSave)
    sw.OnEvent("Click", (ctrl, *) => SetAutoReconnectEnabled(ctrl.Value))
    panel.OnEvent("Escape", onClose)
    panel.OnEvent("Close", onClose)

    ApplyMaterialControlThemes(panel, pal)
    hwnd := panel.Hwnd
    panel.Show("w430 h196")
}
