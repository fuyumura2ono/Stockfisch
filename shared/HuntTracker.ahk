#Requires AutoHotkey v2.0

global g_HuntTracker := {
    enabled: false,
    gui: 0,
    accent: 0x6cd494,
    target: 0,
    pinnedName: "",
    listGui: 0,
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
    g_HuntTracker.lastText := ""
    g_HuntTracker.lastAngle := -999
    EnsureBeaconOverlay(g_HuntTracker)
    SetTimer(UpdateHuntOverlay, HUNT_OVERLAY_TICK_MS)
}

StopHuntTracker() {
    global g_HuntTracker
    g_HuntTracker.enabled := false
    g_HuntTracker.target := 0
    SetTimer(UpdateHuntOverlay, 0)
    HideArrowOverlay(g_HuntTracker)
}

EnsureBeaconOverlay(state) {
    if (IsObject(state.gui))
        return
    ov := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 +E0x80000 -DPIScale")
    ov.Show("NoActivate x-9999 y-9999 w260 h72")
    ov.Hide()
    ApplyStreamproofToHwnd(ov.Hwnd)
    state.gui := ov
}

AddRoundedRectPath(path, x, y, w, h, r) {
    d := r * 2
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x, "Float", y, "Float", d, "Float", d, "Float", 180.0, "Float", 90.0)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x + w - d, "Float", y, "Float", d, "Float", d, "Float", 270.0, "Float", 90.0)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x + w - d, "Float", y + h - d, "Float", d, "Float", d, "Float", 0.0, "Float", 90.0)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x, "Float", y + h - d, "Float", d, "Float", d, "Float", 90.0, "Float", 90.0)
    DllCall("gdiplus\GdipClosePathFigure", "Ptr", path)
}

DrawBeaconOverlay(hwnd, w, h, posX, posY, angleDeg, title, distText, accentRgb) {
    EnsureGdipToken()

    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", w, "Int", h, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &pBmp := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pBmp, "Ptr*", &g := 0)
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", g, "Int", 4)
    DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", g, "Int", 5)
    DllCall("gdiplus\GdipGraphicsClear", "Ptr", g, "UInt", 0x00000000)

    ; When pointing straight down on-screen (90 deg), place the pill above the arrow so the tip hovers right over the target.
    isOverhead := (angleDeg = 90)
    acx := w / 2.0, acy := isOverhead ? 50.0 : 18.0
    rad := angleDeg * 0.017453292519943295
    ca := Cos(rad), sa := Sin(rad)
    pts := [[12.0, 0.0], [-8.0, -9.5], [-3.5, 0.0], [-8.0, 9.5]]
    ptBuf := Buffer(32, 0)
    for i, pt in pts {
        NumPut("Float", acx + pt[1] * ca - pt[2] * sa, "Float", acy + pt[1] * sa + pt[2] * ca, ptBuf, (i - 1) * 8)
    }
    DllCall("gdiplus\GdipCreatePen1", "UInt", 0x55000000, "Float", 5.0, "Int", 2, "Ptr*", &glowDark := 0)
    DllCall("gdiplus\GdipDrawPolygon", "Ptr", g, "Ptr", glowDark, "Ptr", ptBuf.Ptr, "Int", 4)
    DllCall("gdiplus\GdipDeletePen", "Ptr", glowDark)

    DllCall("gdiplus\GdipCreatePen1", "UInt", 0x44000000 | accentRgb, "Float", 3.5, "Int", 2, "Ptr*", &glowAcc := 0)
    DllCall("gdiplus\GdipDrawPolygon", "Ptr", g, "Ptr", glowAcc, "Ptr", ptBuf.Ptr, "Int", 4)
    DllCall("gdiplus\GdipDeletePen", "Ptr", glowAcc)

    DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xFF000000 | accentRgb, "Ptr*", &arrowBrush := 0)
    DllCall("gdiplus\GdipFillPolygon", "Ptr", g, "Ptr", arrowBrush, "Ptr", ptBuf.Ptr, "Int", 4, "Int", 0)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", arrowBrush)

    ; 2) Measure label text to size the pill snugly.
    full := distText != "" ? (title "  " distText) : title
    DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", "Segoe UI", "Ptr", 0, "Ptr*", &fam := 0)
    DllCall("gdiplus\GdipCreateFont", "Ptr", fam, "Float", 12.0, "Int", 1, "Int", 2, "Ptr*", &font := 0)
    DllCall("gdiplus\GdipCreateStringFormat", "Int", 0, "UShort", 0, "Ptr*", &fmt := 0)
    DllCall("gdiplus\GdipSetStringFormatAlign", "Ptr", fmt, "Int", 1)
    DllCall("gdiplus\GdipSetStringFormatLineAlign", "Ptr", fmt, "Int", 1)

    layout := Buffer(16, 0)
    NumPut("Float", 0.0, "Float", 0.0, "Float", w - 16.0, "Float", 26.0, layout)
    bbox := Buffer(16, 0)
    DllCall("gdiplus\GdipMeasureString", "Ptr", g, "WStr", full, "Int", -1, "Ptr", font, "Ptr", layout.Ptr, "Ptr", fmt, "Ptr", bbox.Ptr, "Int*", 0, "Int*", 0)
    textW := NumGet(bbox, 8, "Float")

    pillW := Max(68.0, Min(w - 8.0, textW + 24.0))
    pillH := 24.0
    pillX := (w - pillW) / 2.0
    pillY := isOverhead ? 8.0 : 38.0

    ; Soft pill shadow.
    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &shPath := 0)
    AddRoundedRectPath(shPath, pillX, pillY + 2.0, pillW, pillH, 12.0)
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0x66000000, "Ptr*", &shBrush := 0)
    DllCall("gdiplus\GdipFillPath", "Ptr", g, "Ptr", shBrush, "Ptr", shPath)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", shBrush)
    DllCall("gdiplus\GdipDeletePath", "Ptr", shPath)

    ; Frosted dark pill + subtle accent border.
    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &pPath := 0)
    AddRoundedRectPath(pPath, pillX, pillY, pillW, pillH, 12.0)
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xDC0C1511, "Ptr*", &pillBrush := 0)
    DllCall("gdiplus\GdipFillPath", "Ptr", g, "Ptr", pillBrush, "Ptr", pPath)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", pillBrush)

    DllCall("gdiplus\GdipCreatePen1", "UInt", 0x99000000 | accentRgb, "Float", 1.2, "Int", 2, "Ptr*", &pillPen := 0)
    DllCall("gdiplus\GdipDrawPath", "Ptr", g, "Ptr", pillPen, "Ptr", pPath)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pillPen)
    DllCall("gdiplus\GdipDeletePath", "Ptr", pPath)

    ; Crisp text inside pill.
    tRect := Buffer(16, 0)
    NumPut("Float", pillX + 6.0, "Float", pillY, "Float", pillW - 12.0, "Float", pillH, tRect)
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xFFEEF6F1, "Ptr*", &txtBrush := 0)
    DllCall("gdiplus\GdipDrawString", "Ptr", g, "WStr", full, "Int", -1, "Ptr", font, "Ptr", tRect.Ptr, "Ptr", fmt, "Ptr", txtBrush)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", txtBrush)

    DllCall("gdiplus\GdipDeleteStringFormat", "Ptr", fmt)
    DllCall("gdiplus\GdipDeleteFont", "Ptr", font)
    DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", fam)

    ; Push ARGB bitmap to layered window.
    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", pBmp, "Ptr*", &hbm := 0, "UInt", 0)
    hdcScr := DllCall("user32\GetDC", "Ptr", 0, "Ptr")
    hdcMem := DllCall("gdi32\CreateCompatibleDC", "Ptr", hdcScr, "Ptr")
    oldBm := DllCall("gdi32\SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")

    ptDst := Buffer(8, 0), NumPut("Int", Round(posX), "Int", Round(posY), ptDst)
    szWnd := Buffer(8, 0), NumPut("Int", w, "Int", h, szWnd)
    ptSrc := Buffer(8, 0)
    blend := Buffer(4, 0), NumPut("UChar", 0, "UChar", 0, "UChar", 255, "UChar", 1, blend)

    DllCall("user32\UpdateLayeredWindow", "Ptr", hwnd, "Ptr", hdcScr, "Ptr", ptDst.Ptr, "Ptr", szWnd.Ptr, "Ptr", hdcMem, "Ptr", ptSrc.Ptr, "UInt", 0, "Ptr", blend.Ptr, "UInt", 2)

    DllCall("gdi32\SelectObject", "Ptr", hdcMem, "Ptr", oldBm)
    DllCall("gdi32\DeleteObject", "Ptr", hbm)
    DllCall("gdi32\DeleteDC", "Ptr", hdcMem)
    DllCall("user32\ReleaseDC", "Ptr", 0, "Ptr", hdcScr)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", pBmp)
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

FindAllActiveHunts() {
    static ZONE_KW := "i)(the depths - serpent|abaia|beluga|bloop|colossal|dreadfin|flower guardian|frostwyrm|goldwraith|siphonophore|helios|kerauno|kraken|lamprey|leviathan|livyatan|megalodon|megamouth|monstrous cusk|mossjaw|mosslurker|narwhal|octophant|olympian|omnithal|orca|plesiosaur|pliosaur|reef titan|rotbloom|scylla|shark hunt|whale shark|whale migration|skolopendra|styx|terrosunder|tidecrasher|wyvern|nuke|hunt|event)"
    static TOP_KW := "i)(depthsevent|megalodon|kraken|scylla|leviathan|bloop|orca|whale|colossal|wyvern|abaia|goldwraith|mossjaw|mosslurker|omnithal|plesiosaur|pliosaur|huntevent)"
    static SKIP := Map("whales pool", 1, "the depths", 1, "sharksanctuary", 1, "scylladoorarena", 1, "ancientisle", 1)

    dm := GetDataModel()
    ws := dm ? FindChildByName(dm, "Workspace") : 0
    if (!ws)
        return []

    ppos := GetCharacterRootPosition()
    byName := Map()
    consider(ch, nm) {
        low := StrLower(nm)
        if (SKIP.Has(low))
            return
        pos := ReadHuntInstPos(ch)
        if (!IsObject(pos))
            return
        dist := 0.0
        if (IsObject(ppos)) {
            dx := pos[1] - ppos[1], dy := pos[2] - ppos[2], dz := pos[3] - ppos[3]
            dist := Sqrt(dx*dx + dy*dy + dz*dz)
        }
        if (!byName.Has(low) || dist < byName[low].dist)
            byName[low] := { addr: ch, name: nm, pos: pos, dist: dist }
    }

    zones := FindChildPath(ws, ["zones", "fishing"])
    if (zones) {
        for ch in ReadChildren(zones) {
            nm := ReadInstanceName(ch)
            if (RegExMatch(nm, ZONE_KW))
                consider(ch, nm)
        }
    }
    for ch in ReadChildren(ws) {
        nm := ReadInstanceName(ch)
        if (RegExMatch(nm, TOP_KW))
            consider(ch, nm)
    }
    rsi := FindChildByName(ws, "RemoteStreamedInstances")
    if (rsi) {
        for ch in ReadChildren(rsi) {
            nm := ReadInstanceName(ch)
            if (RegExMatch(nm, ZONE_KW) || RegExMatch(nm, TOP_KW))
                consider(ch, nm)
        }
    }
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

    list := []
    for _, item in byName
        list.Push(item)
    ; Insertion sort nearest-first (list is tiny).
    i := 2
    while (i <= list.Length) {
        cur := list[i], j := i - 1
        while (j >= 1 && list[j].dist > cur.dist) {
            list[j + 1] := list[j]
            j -= 1
        }
        list[j + 1] := cur
        i += 1
    }
    return list
}

FindActiveHuntTarget() {
    global g_HuntTracker

    hunts := FindAllActiveHunts()
    if (!hunts.Length)
        return 0
    if (g_HuntTracker.pinnedName != "") {
        want := StrLower(g_HuntTracker.pinnedName)
        for h in hunts {
            if (StrLower(h.name) = want)
                return h
        }
    }
    return hunts[1]
}

OpenHuntListDialog(*) {
    global g_HuntTracker, g_HuntListBox, g_HuntListItems, APPEARANCE

    if (IsObject(g_HuntTracker.listGui)) {
        try {
            RefreshHuntListDialog()
            g_HuntTracker.listGui.Show()
            return
        }
    }

    pal := GetMaterialPalette(APPEARANCE)
    dlg := Gui("+AlwaysOnTop -MaximizeBox -MinimizeBox +ToolWindow", "StockFisch | Active Hunts")
    dlg.BackColor := "0x" pal.bg
    ApplyMaterialWindowChrome(dlg, pal)
    dlg.SetFont("s9 c" pal.text, "Segoe UI")
    dlg.MarginX := 14, dlg.MarginY := 12

    g_HuntListBox := dlg.AddListBox("w300 r9 Background" pal.surface " c" pal.text, [])
    trackBtn := button(dlg, "Track", 14, 182, {w: 94, h: 28, bg: pal.accent, textColor: pal.accentText, parentBg: pal.bg, fontSize: 9})
    autoBtn  := button(dlg, "Auto",  117, 182, {w: 94, h: 28, variant: "tonal", textColor: pal.text, parentBg: pal.bg, fontSize: 9})
    refBtn   := button(dlg, "Refresh", 220, 182, {w: 94, h: 28, variant: "tonal", textColor: pal.text, parentBg: pal.bg, fontSize: 9})

    trackBtn.OnEvent("Click", (*) => PinSelectedHunt())
    autoBtn.OnEvent("Click", (*) => ClearPinnedHunt())
    refBtn.OnEvent("Click", (*) => RefreshHuntListDialog())
    dlg.OnEvent("Close", (*) => CloseHuntListDialog())

    g_HuntTracker.listGui := dlg
    g_HuntListItems := []
    RefreshHuntListDialog()
    ApplyMaterialControlThemes(dlg, pal)
    dlg.Show("w328 h224")
    SetTimer(RefreshHuntListDialog, 2000)
}

CloseHuntListDialog() {
    global g_HuntTracker
    SetTimer(RefreshHuntListDialog, 0)
    if (IsObject(g_HuntTracker.listGui)) {
        try g_HuntTracker.listGui.Destroy()
    }
    g_HuntTracker.listGui := 0
}

RefreshHuntListDialog() {
    global g_HuntTracker, g_HuntListBox, g_HuntListItems
    if (!IsObject(g_HuntTracker.listGui) || !IsSet(g_HuntListBox) || !g_HuntListBox)
        return
    hunts := IsMemoryReady() ? FindAllActiveHunts() : []
    g_HuntListItems := hunts
    labels := []
    for h in hunts {
        prefix := (g_HuntTracker.pinnedName != "" && StrLower(h.name) = StrLower(g_HuntTracker.pinnedName)) ? "* " : ""
        labels.Push(prefix h.name " (" Round(h.dist) "m)")
    }
    if (!labels.Length)
        labels.Push("(No active hunts found)")
    sel := g_HuntListBox.Value
    g_HuntListBox.Delete()
    g_HuntListBox.Add(labels)
    if (sel >= 1 && sel <= labels.Length)
        g_HuntListBox.Choose(sel)
}

PinSelectedHunt() {
    global g_HuntTracker, g_HuntListBox, g_HuntListItems
    idx := g_HuntListBox.Value
    if (idx < 1 || idx > g_HuntListItems.Length)
        return
    g_HuntTracker.pinnedName := g_HuntListItems[idx].name
    g_HuntTracker.lastScanAt := 0
    if (!IsHuntTrackerEnabled())
        SetHuntTrackerEnabled(true)
    RefreshHuntListDialog()
}

ClearPinnedHunt() {
    global g_HuntTracker
    g_HuntTracker.pinnedName := ""
    g_HuntTracker.lastScanAt := 0
    RefreshHuntListDialog()
}

HuntDirectionAngle(dx, dy) {
    return Round(DllCall("msvcrt\atan2", "Double", dy, "Double", dx, "Double") * 57.295779513)
}

RenderArrowOverlay(state, pos, text, distPrefix := "") {
    global ROBLOX_INSTANCE, HUNT_EDGE_MARGIN

    if (!IsObject(pos)) {
        HideArrowOverlay(state)
        return
    }

    ppos := GetCharacterRootPosition()
    distText := ""
    if (IsObject(ppos)) {
        dx3 := pos[1] - ppos[1], dy3 := pos[2] - ppos[2], dz3 := pos[3] - ppos[3]
        distText := distPrefix Round(Sqrt(dx3*dx3 + dy3*dy3 + dz3*dz3)) "m"
    }

    view := ReadViewMatrix()
    viewport := ReadViewportSize()
    if (!IsObject(view) || !IsObject(viewport) || viewport[1] <= 0 || viewport[2] <= 0) {
        HideArrowOverlay(state)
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
    ovW := 260, ovH := 72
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
        px := wx + sx - ovW / 2
        py := wy + sy - 68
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
        px := wx + cx + dx * s - ovW / 2
        py := wy + cy + dy * s - ovH / 2
        angle := HuntDirectionAngle(dx, dy)
    }

    EnsureBeaconOverlay(state)
    fullText := text "|" distText
    if (state.lastText != fullText || Abs(angle - state.lastAngle) >= 2) {
        state.lastText := fullText
        state.lastAngle := angle
        DrawBeaconOverlay(state.gui.Hwnd, ovW, ovH, px, py, angle, text, distText, state.accent)
    } else {
        DllCall("user32\SetWindowPos", "Ptr", state.gui.Hwnd, "Ptr", -1, "Int", Round(px), "Int", Round(py), "Int", 0, "Int", 0, "UInt", 0x0015)
    }
    state.gui.Show("NoActivate x" Round(px) " y" Round(py) " w" ovW " h" ovH)
}

HideArrowOverlay(state) {
    if (IsObject(state.gui))
        try state.gui.Hide()
}

HideHuntOverlays() {
    global g_HuntTracker
    HideArrowOverlay(g_HuntTracker)
}

UpdateHuntOverlay() {
    global g_HuntTracker, ROBLOX_INSTANCE, HUNT_SCAN_INTERVAL_MS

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
        RenderArrowOverlay(g_HuntTracker, pos, tgt.name, tgt.cached ? "~" : "")
    } catch {
        HideHuntOverlays()
    }
}

PollHuntAlert() {
    global WEBHOOK, Macro
    static lastHuntName := "", lastSeenAt := 0

    wantWebhook := WEBHOOK.Has("webhook_enabled") && WEBHOOK["webhook_enabled"] && WEBHOOK["webhook_url"] != ""
        && WEBHOOK.Has("webhook_alert_hunt") && WEBHOOK["webhook_alert_hunt"]
    wantStop := WEBHOOK.Has("hunt_alert_stop_fishing") && WEBHOOK["hunt_alert_stop_fishing"]

    if ((!wantWebhook && !wantStop) || !IsMemoryReady() || !IsInFischGame())
        return

    try {
        hunt := FindActiveHuntTarget()
        now := A_TickCount
        if (!IsObject(hunt)) {
            ; Re-arm once the hunt has been gone for 30 seconds.
            if (lastHuntName != "" && (now - lastSeenAt) >= 30000)
                lastHuntName := ""
            return
        }

        filter := WEBHOOK.Has("hunt_alert_filter") ? Trim(WEBHOOK["hunt_alert_filter"]) : "Any Hunt"
        if (filter != "" && filter != "Any Hunt" && !InStr(hunt.name, filter))
            return

        lastSeenAt := now
        if (hunt.name = lastHuntName)
            return
        lastHuntName := hunt.name

        distLine := ""
        ppos := GetCharacterRootPosition()
        if (IsObject(ppos) && IsObject(hunt.pos)) {
            dx := hunt.pos[1] - ppos[1], dy := hunt.pos[2] - ppos[2], dz := hunt.pos[3] - ppos[3]
            distLine := "`nDistance: " Round(Sqrt(dx * dx + dy * dy + dz * dz)) "m"
        }

        paused := false
        if (wantStop && Macro.cycleEnabled && Macro.phase != "OFF") {
            paused := true
            Macro.cycleEnabled := false
            StopMacroCycle("Paused: " hunt.name)
        }

        if (wantWebhook) {
            note := paused ? "`nFishing paused so you can swap rods." : ""
            SendInstantAlert("Hunt Detected!", "**" hunt.name "**" distLine note, 0x6CD494)
        }
    } catch {
    }
}
