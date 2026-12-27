#Requires AutoHotkey v2.0

global g_Waypoints := {
    path: APPDATA_DIR "\waypoints.json",
    items: [],
    activeIdx: 0,
    enabled: false,
    gui: 0,
    accent: 0xffd166,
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
    EnsureBeaconOverlay(g_Waypoints)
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

global g_TreasureMap := {
    target: 0,
    enabled: false,
    gui: 0,
    accent: 0x52e5ff,
    lastText: "",
    lastAngle: -999
}

PollTreasureMapWaypoint() {
    global g_TreasureMap, ROBLOX_INSTANCE
    if (!IsMemoryReady() || !WinActive("ahk_exe " ROBLOX_INSTANCE)) {
        StopTreasureMapWaypoint()
        return
    }
    toolName := StrLower(Trim(GetEquippedToolName()))
    if (!InStr(toolName, "treasure map")) {
        StopTreasureMapWaypoint()
        return
    }
    coords := ReadTreasureMapCoords()
    if (!IsObject(coords))
        return
    g_TreasureMap.target := coords
    if (!g_TreasureMap.enabled) {
        g_TreasureMap.enabled := true
        g_TreasureMap.lastAngle := -999
        g_TreasureMap.lastText := ""
        EnsureBeaconOverlay(g_TreasureMap)
        SetTimer(UpdateTreasureMapOverlay, 33)
    }
}

StopTreasureMapWaypoint() {
    global g_TreasureMap
    if (!g_TreasureMap.enabled)
        return
    g_TreasureMap.enabled := false
    g_TreasureMap.target := 0
    SetTimer(UpdateTreasureMapOverlay, 0)
    HideArrowOverlay(g_TreasureMap)
}

UpdateTreasureMapOverlay() {
    global g_TreasureMap, ROBLOX_INSTANCE
    if (!g_TreasureMap.enabled || !IsObject(g_TreasureMap.target)
        || !IsMemoryReady() || !WinActive("ahk_exe " ROBLOX_INSTANCE)) {
        HideArrowOverlay(g_TreasureMap)
        return
    }
    try {
        t := g_TreasureMap.target
        RenderArrowOverlay(g_TreasureMap, t, "Map " Round(t[1]) "," Round(t[2]) "," Round(t[3]))
    } catch
        HideArrowOverlay(g_TreasureMap)
}

ReadTreasureMapCoords() {
    candidates := []
    try {
        pg := FindPlayerGui()
        if (!pg)
            return 0
        for root in ReadChildren(pg) {
            try {
                nm := StrLower(ReadInstanceName(root))
                if (InStr(nm, "hud") || InStr(nm, "gps") || InStr(nm, "compass")
                    || InStr(nm, "quest") || InStr(nm, "handwrittennote")
                    || nm = "chat" || nm = "leaderboard" || nm = "backpack" || nm = "playerlist")
                    continue
                isMapRoot := (InStr(nm, "treasure") || InStr(nm, "map")) ? true : false
                CollectTreasureCandidates(root, 0, 8, nm, isMapRoot, candidates)
            }
        }
    }

    static dumpedOnce := false
    if (!dumpedOnce) {
        dumpedOnce := true
        try {
            out := "=== FULL TREASURE MAP SCAN " FormatTime(, "yyyy-MM-dd HH:mm:ss") " ===`r`n"
            pg := FindPlayerGui()
            if (pg) {
                for root in ReadChildren(pg) {
                    try {
                        rname := ReadInstanceName(root)
                        rcls := ReadClassName(root)
                        out .= "ROOT: " rname " [" rcls "]`r`n"
                        rl := StrLower(rname)
                        if (rl = "chat" || rl = "backpack" || rl = "leaderboard" || rl = "playerlist")
                            continue
                        DumpTreasureMapTexts(root, 0, 8, rname, &out)
                    }
                }
            }
            FileAppend(out, APPDATA_DIR "\treasure_map_debug.log", "UTF-8")
        }
    }

    if (!candidates.Length)
        return 0

    best := 0
    bestScore := -1
    for c in candidates {
        if (!c.onScreen && !c.isMapRoot)
            continue
        score := (c.isMapRoot ? 10 : 0) + (c.onScreen ? 5 : 0) + (c.explicitXYZ ? 3 : 0)
        if (score >= bestScore) {
            bestScore := score
            best := c
        }
    }
    return IsObject(best) ? best.coords : 0
}

DumpTreasureMapTexts(node, depth, maxDepth, path, &out) {
    if (depth > maxDepth)
        return
    cls := ReadClassName(node)
    if (cls = "TextLabel" || cls = "TextButton" || cls = "TextBox") {
        txt := Trim(RegExReplace(ReadGuiText(node), "<[^>]+>"))
        if (txt != "" && (RegExMatch(txt, "i)jack|forsaken|roslit|coord|treasure|\bX\b|\bY\b|\bZ\b|-?\d{3,4}")))
            out .= "  [" cls "] " path " -> '" txt "'`r`n"
        return
    }
    if (cls != "ScreenGui" && cls != "Frame" && cls != "CanvasGroup" && cls != "ScrollingFrame" && cls != "Folder" && cls != "ImageLabel" && cls != "ImageButton")
        return
    for ch in ReadChildren(node)
        DumpTreasureMapTexts(ch, depth + 1, maxDepth, path "/" ReadInstanceName(ch), &out)
}

CollectTreasureCandidates(node, depth, maxDepth, path, isMapRoot, out) {
    global OFFSETS
    if (depth > maxDepth)
        return
    if (depth > 0 && OFFSETS.Has("FrameVisible") && !ReadByte(node + OFFSETS["FrameVisible"]))
        return
    cls := ReadClassName(node)
    if (cls = "TextLabel") {
        txt := Trim(RegExReplace(ReadGuiText(node), "<[^>]+>"))
        if (txt != "") {
            coords := 0
            explicitXYZ := false
            if (RegExMatch(txt, "i)X\s*[:=]?\s*(-?\d+(?:\.\d+)?)\D+Y\s*[:=]?\s*(-?\d+(?:\.\d+)?)\D+Z\s*[:=]?\s*(-?\d+(?:\.\d+)?)", &m)) {
                coords := [m[1] + 0.0, m[2] + 0.0, m[3] + 0.0]
                explicitXYZ := true
            } else if (RegExMatch(txt, "^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$", &m)) {
                x := m[1] + 0.0, y := m[2] + 0.0, z := m[3] + 0.0
                if (Abs(x) <= 50000 && Abs(y) <= 50000 && Abs(z) <= 50000 && (x != 0 || y != 0 || z != 0))
                    coords := [x, y, z]
            }
            if (IsObject(coords)) {
                b := ReadGuiBounds(node)
                onScreen := (b && b.w > 1 && b.h > 1) ? true : false
                out.Push({coords: coords, txt: txt, path: path, isMapRoot: isMapRoot, onScreen: onScreen, explicitXYZ: explicitXYZ})
            }
        }
        return
    }
    if (cls != "ScreenGui" && cls != "Frame" && cls != "CanvasGroup" && cls != "ScrollingFrame" && cls != "Folder")
        return
    for ch in ReadChildren(node) {
        cn := ReadInstanceName(ch)
        CollectTreasureCandidates(ch, depth + 1, maxDepth, path "/" cn, isMapRoot || InStr(StrLower(cn), "treasure") || InStr(StrLower(cn), "map"), out)
    }
}
