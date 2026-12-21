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
        data := JSON.parse(FileRead(g_Waypoints.path, "UTF-8"))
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

SetWaypointTracking(idx) {
    global g_Waypoints
    if (idx < 1 || idx > g_Waypoints.items.Length) {
        g_Waypoints.activeIdx := 0
        g_Waypoints.enabled := false
        SetTimer(UpdateWaypointOverlay, 0)
        HideArrowOverlay(g_Waypoints)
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
    global g_Waypoints, ROBLOX_INSTANCE
    if (!g_Waypoints.enabled || g_Waypoints.activeIdx < 1 || g_Waypoints.activeIdx > g_Waypoints.items.Length
        || !IsMemoryReady() || !WinActive("ahk_exe " ROBLOX_INSTANCE)) {
        HideArrowOverlay(g_Waypoints)
        return
    }
    try {
        wp := g_Waypoints.items[g_Waypoints.activeIdx]
        RenderArrowOverlay(g_Waypoints, [wp.x, wp.y, wp.z], wp.name)
    } catch {
        HideArrowOverlay(g_Waypoints)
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
    ApplyMaterialWindowChrome(panel, pal)
    panel.SetFont("s9 c" pal.text, "Segoe UI")

    MaterialCard(panel, 12, 10, 406, 264, "Waypoints", pal)
    panel.AddText("x26 y42 w50 h18 c" pal.subText " +Background" pal.surface, "Name").SetFont("s9")
    nameEdit := AddMaterialEdit(panel, 80, 38, 220, 24, "", "", pal, pal.surface)
    addBtn := button(panel, "Save Here", 308, 37, {w: 96, h: 26, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})

    panel.AddText("x26 y74 w50 h18 c" pal.subText " +Background" pal.surface, "Coords").SetFont("s9")
    coordsEdit := AddMaterialEdit(panel, 80, 70, 220, 24, "", "", pal, pal.surface)
    addCoordsBtn := button(panel, "Add Coords", 308, 69, {w: 96, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})

    lb := panel.AddListBox("x26 y104 w378 h106 -E0x200 +Background" pal.inputBg " c" pal.text)
    statusTxt := panel.AddText("x26 y216 w378 h16 c" pal.accent " +Background" pal.surface, "")
    statusTxt.SetFont("s8 bold")

    trackBtn := button(panel, "Track", 26, 238, {w: 118, h: 26, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    stopBtn := button(panel, "Stop", 156, 238, {w: 118, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    delBtn := button(panel, "Delete", 286, 238, {w: 118, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})

    updateStatus() {
        if (g_Waypoints.activeIdx >= 1 && g_Waypoints.activeIdx <= g_Waypoints.items.Length)
            statusTxt.Value := "Tracking: " g_Waypoints.items[g_Waypoints.activeIdx].name
        else
            statusTxt.Value := g_Waypoints.items.Length ? "Double-click a waypoint or press Track." : "No waypoints saved yet."
    }

    refreshList() {
        lb.Delete()
        for it in g_Waypoints.items
            lb.Add([it.name "  (" Round(it.x) ", " Round(it.y) ", " Round(it.z) ")"])
        if (g_Waypoints.activeIdx >= 1 && g_Waypoints.activeIdx <= g_Waypoints.items.Length)
            lb.Choose(g_Waypoints.activeIdx)
        updateStatus()
    }
    refreshList()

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
    onAddCoords(*) {
        raw := Trim(coordsEdit.Value)
        if !RegExMatch(raw, "(-?\d+(?:\.\d+)?)\s*[,\s]\s*(-?\d+(?:\.\d+)?)\s*[,\s]\s*(-?\d+(?:\.\d+)?)", &m) {
            MsgBox("Enter coordinates as: x, y, z`nExample: 1414, -750, 1252", "Waypoints")
            return
        }
        nm := Trim(nameEdit.Value)
        if (nm = "")
            nm := "Waypoint " (g_Waypoints.items.Length + 1)
        g_Waypoints.items.Push({ name: nm, x: m[1] + 0.0, y: m[2] + 0.0, z: m[3] + 0.0 })
        SaveWaypoints()
        nameEdit.Value := ""
        coordsEdit.Value := ""
        refreshList()
    }
    onTrack(*) {
        if (!lb.Value)
            return
        SetWaypointTracking(lb.Value)
        updateStatus()
    }
    onStop(*) {
        SetWaypointTracking(0)
        updateStatus()
    }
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
    onClose(*) {
        hwnd := 0
        panel.Destroy()
    }

    addBtn.OnEvent("Click", onAdd)
    addCoordsBtn.OnEvent("Click", onAddCoords)
    lb.OnEvent("DoubleClick", onTrack)
    trackBtn.OnEvent("Click", onTrack)
    stopBtn.OnEvent("Click", onStop)
    delBtn.OnEvent("Click", onDelete)
    panel.OnEvent("Escape", onClose)
    panel.OnEvent("Close", onClose)

    ApplyMaterialControlThemes(panel, pal)
    hwnd := panel.Hwnd
    panel.Show("w430 h286")
}
