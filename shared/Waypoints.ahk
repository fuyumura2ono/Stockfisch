#Requires AutoHotkey v2.0

global g_Waypoints := {
    path: APPDATA_DIR "\waypoints.json",
    items: [],
    activeIdx: 0,
    enabled: false,
    gui: 0,
    arrowGui: 0,
    labelTxt: 0,
    lastText: "",
    lastAngle: -999
}

LoadWaypoints() {
    global g_Waypoints
    g_Waypoints.items := []
    if (!FileExist(g_Waypoints.path))
        return
    try {
        raw := FileRead(g_Waypoints.path, "UTF-8")
        data := JSON.parse(raw)
        if (IsObject(data) && data.Has("items")) {
            for item in data["items"] {
                if (item.Has("name") && item.Has("x") && item.Has("y") && item.Has("z"))
                    g_Waypoints.items.Push({ name: item["name"], x: item["x"] + 0.0, y: item["y"] + 0.0, z: item["z"] + 0.0 })
            }
        }
    } catch {
    }
}

SaveWaypoints() {
    global g_Waypoints
    arr := []
    for it in g_Waypoints.items
        arr.Push(Map("name", it.name, "x", Round(it.x, 1), "y", Round(it.y, 1), "z", Round(it.z, 1)))
    try {
        EnsureAppDataDirs()
        f := FileOpen(g_Waypoints.path, "w", "UTF-8-RAW")
        f.Write(JSON.stringify(Map("items", arr)))
        f.Close()
    }
}

EnsureWaypointOverlay() {
    global g_Waypoints
    if (IsObject(g_Waypoints.gui))
        return
    ov := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 +E0x80000 -DPIScale")
    ov.BackColor := "0x010101"
    ov.MarginX := 0
    ov.MarginY := 0
    lbl := ov.AddText("x0 y0 w240 h20 Center cffd166 +BackgroundTrans", "")
    lbl.SetFont("s9 bold", "Segoe UI")
    WinSetTransColor("0x010101", ov.Hwnd)

    av := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 +E0x80000 -DPIScale")
    av.BackColor := "0xffd166"
    av.MarginX := 0
    av.MarginY := 0
    WinSetTransparent(255, av.Hwnd)

    g_Waypoints.gui := ov
    g_Waypoints.arrowGui := av
    g_Waypoints.labelTxt := lbl
}

HideWaypointOverlay() {
    global g_Waypoints
    if (IsObject(g_Waypoints.gui))
        try g_Waypoints.gui.Hide()
    if (IsObject(g_Waypoints.arrowGui))
        try g_Waypoints.arrowGui.Hide()
}

SetWaypointTracking(idx) {
    global g_Waypoints
    if (idx < 1 || idx > g_Waypoints.items.Length) {
        g_Waypoints.activeIdx := 0
        g_Waypoints.enabled := false
        SetTimer(UpdateWaypointOverlay, 0)
        HideWaypointOverlay()
        return
    }
    g_Waypoints.activeIdx := idx
    g_Waypoints.enabled := true
    g_Waypoints.lastAngle := -999
    g_Waypoints.lastText := ""
    EnsureWaypointOverlay()
    SetTimer(UpdateWaypointOverlay, 33)
}

UpdateWaypointOverlay() {
    global g_Waypoints, ROBLOX_INSTANCE, HUNT_EDGE_MARGIN

    if (!g_Waypoints.enabled || g_Waypoints.activeIdx < 1 || g_Waypoints.activeIdx > g_Waypoints.items.Length
        || !IsMemoryReady() || !WinActive("ahk_exe " ROBLOX_INSTANCE)) {
        HideWaypointOverlay()
        return
    }

    try {
        wp := g_Waypoints.items[g_Waypoints.activeIdx]
        pos := [wp.x, wp.y, wp.z]

        ppos := GetCharacterRootPosition()
        distStr := ""
        if (IsObject(ppos)) {
            dx3 := pos[1] - ppos[1], dy3 := pos[2] - ppos[2], dz3 := pos[3] - ppos[3]
            distStr := " (" Round(Sqrt(dx3*dx3 + dy3*dy3 + dz3*dz3)) "m)"
        }

        view := ReadViewMatrix()
        viewport := ReadViewportSize()
        if (!IsObject(view) || !IsObject(viewport) || viewport[1] <= 0 || viewport[2] <= 0) {
            HideWaypointOverlay()
            return
        }

        depth := view[13] * pos[1] + view[14] * pos[2] + view[15] * pos[3] + view[16]
        clipX := view[1] * pos[1] + view[2] * pos[2] + view[3] * pos[3] + view[4]
        clipY := view[5] * pos[1] + view[6] * pos[2] + view[7] * pos[3] + view[8]

        wx := 0, wy := 0, ww := 0, wh := 0
        WinGetClientPos(&wx, &wy, &ww, &wh, "ahk_exe " ROBLOX_INSTANCE)
        if (ww <= 0 || wh <= 0)
            return

        cx := ww / 2.0, cy := wh / 2.0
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
            sx := cx, sy := cy
        }

        if (onScreen) {
            ax := wx + sx - avS / 2
            ay := wy + sy - avS
            px := wx + sx - ovW / 2
            py := ay + avS + 2
            angle := 90
        } else {
            dx := clipX, dy := -clipY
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

        if (Abs(angle - g_Waypoints.lastAngle) >= 2) {
            g_Waypoints.lastAngle := angle
            SetHuntArrowAngle(g_Waypoints.arrowGui.Hwnd, angle)
        }
        text := wp.name distStr
        if (g_Waypoints.lastText != text) {
            g_Waypoints.lastText := text
            g_Waypoints.labelTxt.Value := text
        }
        g_Waypoints.arrowGui.Show("NoActivate x" Round(ax) " y" Round(ay) " w" avS " h" avS)
        g_Waypoints.gui.Show("NoActivate x" Round(px) " y" Round(py) " w" ovW " h" ovH)
    } catch {
        HideWaypointOverlay()
    }
}

OpenWaypointsDialog(*) {
    global g_Waypoints, APPEARANCE
    static hwnd := 0

    if (hwnd && WinExist("ahk_id " hwnd)) {
        WinActivate("ahk_id " hwnd)
        return
    }
    LoadWaypoints()
    pal := GetMaterialPalette(APPEARANCE)
    panel := Gui("+AlwaysOnTop", "StockFisch | Waypoints")
    panel.BackColor := "0x" pal.bg
    panel.SetFont("s9", "Segoe UI")
    ApplyMaterialWindowChrome(panel, pal)

    MaterialCard(panel, 12, 10, 396, 206, "Waypoints", pal)
    panel.AddText("x26 y39 w60 h18 c" pal.subText " +Background" pal.surface, "Name").SetFont("s9")
    nameEdit := AddMaterialEdit(panel, 86, 36, 206, 22, "", "", pal, pal.surface)
    addBtn := button(panel, "Save Here", 300, 35, {w: 94, h: 24, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})

    lb := panel.AddListBox("x26 y68 w368 h102 +Background" pal.surface " c" pal.text)
    refreshList() {
        lb.Delete()
        for it in g_Waypoints.items
            lb.Add([it.name "  (" Round(it.x) ", " Round(it.y) ", " Round(it.z) ")"])
        if (g_Waypoints.activeIdx >= 1 && g_Waypoints.activeIdx <= g_Waypoints.items.Length)
            lb.Choose(g_Waypoints.activeIdx)
    }
    refreshList()

    trackBtn := button(panel, "Track", 26, 178, {w: 112, h: 26, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    clearBtn := button(panel, "Stop", 150, 178, {w: 112, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    delBtn := button(panel, "Delete", 274, 178, {w: 120, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})

    onAdd(*) {
        if (!IsMemoryReady() || !IsInFischGame()) {
            MsgBox("Attach to Fisch first.", "Waypoints")
            return
        }
        p := GetCharacterRootPosition()
        if (!IsObject(p)) {
            MsgBox("Could not read your position.", "Waypoints")
            return
        }
        nm := Trim(nameEdit.Value)
        if (nm = "")
            nm := "Waypoint " (g_Waypoints.items.Length + 1)
        g_Waypoints.items.Push({ name: nm, x: p[1], y: p[2], z: p[3] })
        SaveWaypoints()
        nameEdit.Value := ""
        refreshList()
    }
    onTrack(*) {
        if (lb.Value)
            SetWaypointTracking(lb.Value)
        else
            MsgBox("Select a waypoint first.", "Waypoints")
    }
    onStop(*) => SetWaypointTracking(0)
    onDelete(*) {
        if (!lb.Value)
            return
        idx := lb.Value
        g_Waypoints.items.RemoveAt(idx)
        if (g_Waypoints.activeIdx = idx)
            SetWaypointTracking(0)
        else if (g_Waypoints.activeIdx > idx)
            g_Waypoints.activeIdx -= 1
        SaveWaypoints()
        refreshList()
    }

    addBtn.OnEvent("Click", onAdd)
    trackBtn.OnEvent("Click", onTrack)
    clearBtn.OnEvent("Click", onStop)
    delBtn.OnEvent("Click", onDelete)

    panel.OnEvent("Close", (*) => (hwnd := 0, panel.Destroy()))
    hwnd := panel.Hwnd
    panel.Show("w420 h228")
}
