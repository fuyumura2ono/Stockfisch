#Requires AutoHotkey v2.0

global g_HuntTracker := {
    enabled: false,
    gui: 0,
    arrowTxt: 0,
    labelTxt: 0,
    target: 0,
    lastScanAt: 0,
    lastText: ""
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
    if (IsObject(g_HuntTracker.gui)) {
        try g_HuntTracker.gui.Hide()
    }
}

EnsureHuntOverlayGui() {
    global g_HuntTracker
    if (IsObject(g_HuntTracker.gui))
        return
    ov := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 +E0x80000 -DPIScale")
    ov.BackColor := "0x010101"
    ov.MarginX := 0
    ov.MarginY := 0
    arrow := ov.AddText("x0 y0 w240 h28 Center c6cd494 +BackgroundTrans", "v")
    arrow.SetFont("s15 bold", "Consolas")
    lbl := ov.AddText("x0 y28 w240 h20 Center ceef6f1 +BackgroundTrans", "")
    lbl.SetFont("s9 bold", "Segoe UI")
    WinSetTransColor("0x010101", ov.Hwnd)
    g_HuntTracker.gui := ov
    g_HuntTracker.arrowTxt := arrow
    g_HuntTracker.labelTxt := lbl
}

ReadHuntInstPos(inst) {
    global OFFSETS
    cls := ReadClassName(inst)
    if (InStr(cls, "Part") || cls = "MeshPart" || cls = "UnionOperation") {
        prim := ReadPointer(inst + (OFFSETS["PartPrimitive"] + 0))
        if (prim)
            return ReadFloats(prim + (OFFSETS["PrimitivePosition"] + 0), 3)
    }
    for ch in ReadChildren(inst) {
        c2 := ReadClassName(ch)
        if (InStr(c2, "Part") || c2 = "MeshPart") {
            prim := ReadPointer(ch + (OFFSETS["PartPrimitive"] + 0))
            if (prim)
                return ReadFloats(prim + (OFFSETS["PrimitivePosition"] + 0), 3)
        }
    }
    return ""
}

FindActiveHuntTarget() {
    static ZONE_KW := "i)(the depths - serpent|megalodon|orca|whale shark|whale migration|kraken|leviathan|scylla|bloop|isob|shark hunt|nuke|phantom|lovestorm|colossal|mosslurker|narwhal|hunt|event)"
    static SKIP := Map("whales pool", 1, "the depths", 1, "sharksanctuary", 1, "scylladoorarena", 1)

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

    for ch in ReadChildren(ws) {
        nm := ReadInstanceName(ch)
        if (RegExMatch(nm, "i)(DepthsEvent|MegalodonEvent|KrakenEvent|WhaleEvent|OrcaEvent|ScyllaEvent|HuntEvent)$"))
            consider(ch, nm)
    }
    return best
}

HuntDirectionArrow(dx, dy) {
    ang := DllCall("msvcrt\atan2", "Double", dy, "Double", dx, "Double") * 57.295779513
    if (ang >= -22.5 && ang < 22.5)
        return ">>"
    if (ang >= 22.5 && ang < 67.5)
        return "v>"
    if (ang >= 67.5 && ang < 112.5)
        return "v"
    if (ang >= 112.5 && ang < 157.5)
        return "<v"
    if (ang >= -67.5 && ang < -22.5)
        return "^>"
    if (ang >= -112.5 && ang < -67.5)
        return "^"
    if (ang >= -157.5 && ang < -112.5)
        return "<^"
    return "<<"
}

UpdateHuntOverlay() {
    global g_HuntTracker, ROBLOX_INSTANCE, HUNT_SCAN_INTERVAL_MS, HUNT_EDGE_MARGIN

    if (!g_HuntTracker.enabled || !IsMemoryReady() || !WinActive("ahk_exe " ROBLOX_INSTANCE)) {
        if (IsObject(g_HuntTracker.gui))
            try g_HuntTracker.gui.Hide()
        return
    }

    try {
        now := A_TickCount
        if ((now - g_HuntTracker.lastScanAt) >= HUNT_SCAN_INTERVAL_MS || !IsObject(g_HuntTracker.target)) {
            g_HuntTracker.lastScanAt := now
            g_HuntTracker.target := FindActiveHuntTarget()
        }

        tgt := g_HuntTracker.target
        if (!IsObject(tgt)) {
            g_HuntTracker.gui.Hide()
            return
        }

        pos := ReadHuntInstPos(tgt.addr)
        if (!IsObject(pos)) {
            g_HuntTracker.target := 0
            g_HuntTracker.gui.Hide()
            return
        }
        tgt.pos := pos

        ppos := GetCharacterRootPosition()
        distStr := ""
        if (IsObject(ppos)) {
            dx3 := pos[1] - ppos[1], dy3 := pos[2] - ppos[2], dz3 := pos[3] - ppos[3]
            distStr := " (" Round(Sqrt(dx3*dx3 + dy3*dy3 + dz3*dz3)) "m)"
        }

        view := ReadViewMatrix()
        viewport := ReadViewportSize()
        if (!IsObject(view) || !IsObject(viewport) || viewport[1] <= 0 || viewport[2] <= 0) {
            g_HuntTracker.gui.Hide()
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
        ovW := 240, ovH := 48
        marginX := Max(HUNT_EDGE_MARGIN, ovW // 2 + 8)
        marginY := HUNT_EDGE_MARGIN
        halfW := Max(1.0, ww / 2.0 - marginX)
        halfH := Max(1.0, wh / 2.0 - marginY)

        if (depth >= 0.1) {
            sx := (clipX / depth + 1.0) * ww / 2.0
            sy := (1.0 - clipY / depth) * wh / 2.0
            onScreen := (sx >= marginX && sx <= ww - marginX && sy >= marginY && sy <= wh - marginY)
            dx := sx - cx
            dy := sy - cy
        } else {
            onScreen := false
            dx := clipX
            ; Behind camera: always anchor arrow to bottom half (turn left/around/right).
            dy := Max(Abs(clipY), 0.35 * Abs(clipX) + 0.05)
        }

        if (onScreen) {
            px := wx + sx - ovW / 2
            py := wy + sy - ovH
            arrow := "v"
        } else {
            scaleX := (Abs(dx) > 0.001) ? (halfW / Abs(dx)) : 99999.0
            scaleY := (Abs(dy) > 0.001) ? (halfH / Abs(dy)) : 99999.0
            s := Min(scaleX, scaleY)
            px := wx + cx + dx * s - ovW / 2
            py := wy + cy + dy * s - ovH / 2
            arrow := HuntDirectionArrow(dx, dy)
        }

        text := tgt.name distStr
        if (g_HuntTracker.lastText != arrow "|" text) {
            g_HuntTracker.lastText := arrow "|" text
            g_HuntTracker.arrowTxt.Value := arrow
            g_HuntTracker.labelTxt.Value := text
        }
        g_HuntTracker.gui.Show("NoActivate x" Round(px) " y" Round(py) " w" ovW " h" ovH)
    } catch {
        try g_HuntTracker.gui.Hide()
    }
}
