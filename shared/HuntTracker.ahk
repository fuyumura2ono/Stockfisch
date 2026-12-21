#Requires AutoHotkey v2.0

global g_HuntTracker := {
    enabled: false,
    gui: 0,
    arrowGui: 0,
    labelTxt: 0,
    target: 0,
    lastScanAt: 0,
    lastText: "",
    lastAngle: -999
}

global HUNT_SCAN_INTERVAL_MS := 1000
global HUNT_OVERLAY_TICK_MS := 33
global HUNT_EDGE_MARGIN := 64

IsHuntTrackerEnabled() {
    global USERPREFS
    return USERPREFS.Has("hunt_tracker_enabled") && USERPREFS["hunt_tracker_enabled"] ? true : false
}

SetHuntTrackerEnabled(enabled) {
    global USERPREFS, SETTINGS
    val := enabled ? 1 : 0
    USERPREFS["hunt_tracker_enabled"] := val
    SETTINGS["user"]["hunt_tracker_enabled"] := val
    SaveSettingsFile()
    if (val)
        StartHuntTracker()
    else
        StopHuntTracker()
}

ToggleHuntTracker(btn := "") {
    newVal := !IsHuntTrackerEnabled()
    SetHuntTrackerEnabled(newVal)
    if (IsObject(btn) && btn.HasOwnProp("ctrl"))
        try btn.ctrl.Value := newVal ? "Tracker: ON" : "Tracker: OFF"
}

StartHuntTracker() {
    global g_HuntTracker, HUNT_OVERLAY_TICK_MS
    g_HuntTracker.enabled := true
    g_HuntTracker.lastScanAt := 0
    EnsureHuntOverlayGui()
    SetTimer(UpdateHuntOverlay, HUNT_OVERLAY_TICK_MS)
}

StopHuntTracker() {
    global g_HuntTracker
    g_HuntTracker.enabled := false
    g_HuntTracker.target := 0
    SetTimer(UpdateHuntOverlay, 0)
    if (IsObject(g_HuntTracker.gui))
        try g_HuntTracker.gui.Hide()
    if (IsObject(g_HuntTracker.arrowGui))
        try g_HuntTracker.arrowGui.Hide()
}

EnsureHuntOverlayGui() {
    global g_HuntTracker
    if (IsObject(g_HuntTracker.gui))
        return
    ov := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 +E0x80000 -DPIScale")
    ov.BackColor := "0x010101"
    ov.MarginX := 0
    ov.MarginY := 0
    lbl := ov.AddText("x0 y0 w240 h20 Center ceef6f1 +BackgroundTrans", "")
    lbl.SetFont("s9 bold", "Segoe UI")
    WinSetTransColor("0x010101", ov.Hwnd)

    av := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 +E0x80000 -DPIScale")
    av.BackColor := "0x6cd494"
    av.MarginX := 0
    av.MarginY := 0
    WinSetTransparent(255, av.Hwnd)

    g_HuntTracker.gui := ov
    g_HuntTracker.arrowGui := av
    g_HuntTracker.labelTxt := lbl
}

SetHuntArrowAngle(hwnd, deg) {
    rad := deg * 0.017453292519943295
    ca := Cos(rad), sa := Sin(rad)
    cx := 14.0, cy := 14.0
    ; Sleek chevron-style arrow pointing along +X (0 deg), rotated to any angle.
    pts := [[12.0, 0.0], [-9.0, -9.0], [-4.5, 0.0], [-9.0, 9.0]]
    buf := Buffer(32, 0)
    for i, pt in pts {
        rx := Round(cx + pt[1] * ca - pt[2] * sa)
        ry := Round(cy + pt[1] * sa + pt[2] * ca)
        NumPut("Int", rx, "Int", ry, buf, (i - 1) * 8)
    }
    rgn := DllCall("gdi32\CreatePolygonRgn", "Ptr", buf.Ptr, "Int", 4, "Int", 2, "Ptr")
    if (rgn)
        DllCall("user32\SetWindowRgn", "Ptr", hwnd, "Ptr", rgn, "Int", 1)
}

ReadHuntInstPos(inst, depth := 0) {
    global OFFSETS
    if (depth > 3)
        return ""
    cls := ReadClassName(inst)
    if (InStr(cls, "Part") || cls = "MeshPart" || cls = "UnionOperation") {
        prim := ReadPointer(inst + (OFFSETS["PartPrimitive"] + 0))
        if (prim)
            return ReadFloats(prim + (OFFSETS["PrimitivePosition"] + 0), 3)
    }
    if (cls = "Model" || cls = "Folder" || depth = 0) {
        for ch in ReadChildren(inst) {
            p := ReadHuntInstPos(ch, depth + 1)
            if (IsObject(p))
                return p
        }
    }
    return ""
}

FindActiveHuntTarget() {
    static ZONE_KW := "i)(the depths - serpent|megalodon|orca|whale shark|whale migration|kraken|leviathan|scylla|bloop|isob|shark hunt|nuke|phantom|lovestorm|colossal|mosslurker|narwhal|hunt|event)"
    static TOP_KW := "i)(depthsevent|megalodon|krakenevent|whaleevent|orcaevent|scyllaevent|huntevent|leviathanevent|bloopevent)"
    static SKIP := Map("whales pool", 1, "the depths", 1, "sharksanctuary", 1, "scylladoorarena", 1, "ancientisle", 1)

    dm := GetDataModel()
    ws := dm ? FindChildByName(dm, "Workspace") : 0
    if (!ws)
        return 0

    ppos := GetCharacterRootPosition()
    best := 0
    bestDist := 1e12
    consider(ch, nm) {
        if (SKIP.Has(StrLower(nm)))
            return
        pos := ReadHuntInstPos(ch)
        if (!IsObject(pos))
            return
        dist := 0.0
        if (IsObject(ppos)) {
            dx := pos[1] - ppos[1], dy := pos[2] - ppos[2], dz := pos[3] - ppos[3]
            dist := Sqrt(dx*dx + dy*dy + dz*dz)
        }
        if (!IsObject(best) || dist < bestDist) {
            best := { addr: ch, name: nm, pos: pos }
            bestDist := dist
        }
    }

    zones := FindChildPath(ws, ["zones", "fishing"])
    if (zones) {
        for ch in ReadChildren(zones) {
            nm := ReadInstanceName(ch)
            if (RegExMatch(nm, ZONE_KW))
                consider(ch, nm)
        }
    }
    if (IsObject(best))
        return best

    ; Check Workspace top-level event parts (replicated before/independently of zone parts).
    for ch in ReadChildren(ws) {
        nm := ReadInstanceName(ch)
        if (RegExMatch(nm, TOP_KW))
            consider(ch, nm)
    }
    if (IsObject(best))
        return best

    ; Check RemoteStreamedInstances for persistent/distant hunt markers.
    rsi := FindChildByName(ws, "RemoteStreamedInstances")
    if (rsi) {
        for ch in ReadChildren(rsi) {
            nm := ReadInstanceName(ch)
            if (RegExMatch(nm, ZONE_KW) || RegExMatch(nm, TOP_KW))
                consider(ch, nm)
        }
        if (IsObject(best))
            return best
    }

    ; Fallback: active / active/bosses folders.
    active := FindChildByName(ws, "active")
    if (active) {
        for ch in ReadChildren(active) {
            nm := ReadInstanceName(ch)
            if (RegExMatch(nm, ZONE_KW))
                consider(ch, nm)
        }
        bosses := FindChildByName(active, "bosses")
        if (bosses) {
            for ch in ReadChildren(bosses) {
                nm := ReadInstanceName(ch)
                if (RegExMatch(nm, ZONE_KW))
                    consider(ch, nm)
            }
        }
    }
    return best
}

HuntDirectionAngle(dx, dy) {
    return Round(DllCall("msvcrt\atan2", "Double", dy, "Double", dx, "Double") * 57.295779513)
}

HideHuntOverlays() {
    global g_HuntTracker
    if (IsObject(g_HuntTracker.gui))
        try g_HuntTracker.gui.Hide()
    if (IsObject(g_HuntTracker.arrowGui))
        try g_HuntTracker.arrowGui.Hide()
}

UpdateHuntOverlay() {
    global g_HuntTracker, ROBLOX_INSTANCE, HUNT_SCAN_INTERVAL_MS, HUNT_EDGE_MARGIN

    if (!g_HuntTracker.enabled || !IsMemoryReady() || !WinActive("ahk_exe " ROBLOX_INSTANCE)) {
        HideHuntOverlays()
        return
    }

    try {
        now := A_TickCount
        if ((now - g_HuntTracker.lastScanAt) >= HUNT_SCAN_INTERVAL_MS || !IsObject(g_HuntTracker.target)) {
            g_HuntTracker.lastScanAt := now
            live := FindActiveHuntTarget()
            if (IsObject(live)) {
                live.cached := false
                live.cachedAt := 0
                g_HuntTracker.target := live
            } else if (IsObject(g_HuntTracker.target)) {
                tgtOld := g_HuntTracker.target
                pposNow := GetCharacterRootPosition()
                distNow := 999999.0
                if (IsObject(pposNow) && IsObject(tgtOld.pos)) {
                    dx0 := tgtOld.pos[1] - pposNow[1], dy0 := tgtOld.pos[2] - pposNow[2], dz0 := tgtOld.pos[3] - pposNow[3]
                    distNow := Sqrt(dx0*dx0 + dy0*dy0 + dz0*dz0)
                }
                ; If gone while inside streaming range (<850m), the hunt ended/was caught.
                if (distNow < 850.0) {
                    g_HuntTracker.target := 0
                } else {
                    if (!tgtOld.cached)
                        tgtOld.cachedAt := now
                    tgtOld.cached := true
                    if (tgtOld.cachedAt && (now - tgtOld.cachedAt) >= 600000)
                        g_HuntTracker.target := 0
                }
            }
        }

        tgt := g_HuntTracker.target
        if (!IsObject(tgt)) {
            HideHuntOverlays()
            return
        }

        if (!tgt.cached) {
            pos := ReadHuntInstPos(tgt.addr)
            if (IsObject(pos)) {
                tgt.pos := pos
            } else {
                tgt.cached := true
                pos := tgt.pos
            }
        } else {
            pos := tgt.pos
        }
        if (!IsObject(pos)) {
            g_HuntTracker.target := 0
            HideHuntOverlays()
            return
        }

        ppos := GetCharacterRootPosition()
        distStr := ""
        if (IsObject(ppos)) {
            dx3 := pos[1] - ppos[1], dy3 := pos[2] - ppos[2], dz3 := pos[3] - ppos[3]
            distStr := " (" (tgt.cached ? "~" : "") Round(Sqrt(dx3*dx3 + dy3*dy3 + dz3*dz3)) "m)"
        }

        view := ReadViewMatrix()
        viewport := ReadViewportSize()
        if (!IsObject(view) || !IsObject(viewport) || viewport[1] <= 0 || viewport[2] <= 0) {
            HideHuntOverlays()
            return
        }

        depth := view[13] * pos[1] + view[14] * pos[2] + view[15] * pos[3] + view[16]
        clipX := view[1] * pos[1] + view[2] * pos[2] + view[3] * pos[3] + view[4]
        clipY := view[5] * pos[1] + view[6] * pos[2] + view[7] * pos[3] + view[8]

        wx := 0, wy := 0, ww := 0, wh := 0
        WinGetClientPos(&wx, &wy, &ww, &wh, "ahk_exe " ROBLOX_INSTANCE)
        if (ww <= 0 || wh <= 0)
            return

        cx := ww / 2.0
        cy := wh / 2.0
        ovW := 240, ovH := 20, avS := 28
        marginX := Max(HUNT_EDGE_MARGIN, ovW // 2 + 8)
        marginY := HUNT_EDGE_MARGIN
        halfW := Max(1.0, ww / 2.0 - marginX)
        halfH := Max(1.0, wh / 2.0 - marginY)

        if (depth >= 0.1) {
            sx := (clipX / depth + 1.0) * ww / 2.0
            sy := (1.0 - clipY / depth) * wh / 2.0
            onScreen := (sx >= marginX && sx <= ww - marginX && sy >= marginY && sy <= wh - marginY)
        } else {
            onScreen := false
            sx := cx
            sy := cy
        }

        if (onScreen) {
            ax := wx + sx - avS / 2
            ay := wy + sy - avS
            px := wx + sx - ovW / 2
            py := ay + avS + 2
            angle := 90
        } else {
            ; Use raw view-space (right, -up) for smooth tracking across left/right/top/bottom edges.
            dx := clipX
            dy := -clipY
            if (depth < 0.1 && Abs(dx) < 0.01 && Abs(dy) < 0.01)
                dy := 1.0
            else if (depth < 0.1 && Abs(dx) < 0.2 * Abs(depth) && dy < 0.0)
                dy := -dy
            scaleX := (Abs(dx) > 0.0001) ? (halfW / Abs(dx)) : 999999.0
            scaleY := (Abs(dy) > 0.0001) ? (halfH / Abs(dy)) : 999999.0
            s := Min(scaleX, scaleY)
            tx := wx + cx + dx * s
            ty := wy + cy + dy * s
            ax := tx - avS / 2
            ay := ty - avS / 2
            px := tx - ovW / 2
            py := ay + avS + 2
            angle := HuntDirectionAngle(dx, dy)
        }

        if (Abs(angle - g_HuntTracker.lastAngle) >= 2) {
            g_HuntTracker.lastAngle := angle
            SetHuntArrowAngle(g_HuntTracker.arrowGui.Hwnd, angle)
        }
        text := tgt.name distStr
        if (g_HuntTracker.lastText != text) {
            g_HuntTracker.lastText := text
            g_HuntTracker.labelTxt.Value := text
        }
        g_HuntTracker.arrowGui.Show("NoActivate x" Round(ax) " y" Round(ay) " w" avS " h" avS)
        g_HuntTracker.gui.Show("NoActivate x" Round(px) " y" Round(py) " w" ovW " h" ovH)
    } catch {
        HideHuntOverlays()
    }
}
