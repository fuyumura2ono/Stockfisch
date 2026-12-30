; ============================================================================
;  StockFisch — No-Memory Pixel Vision Mode
;  SPDX-License-Identifier: AGPL-3.0-only
;
;  Zero OpenProcess / zero ReadProcessMemory screen-only fishing engine.
;  Reel bar geometry, color heuristics, cast/progress/shake detection, scan
;  overlay, speed-mode pause learning, random cast power, and special rod pixel
;  modes adapted from Benz-Fisch-Macro (https://github.com/benza505/Benz-Fisch-Macro),
;  licensed under GNU GPL-3.0.
; ============================================================================
#Requires AutoHotkey v2.0

global g_PixelVision := {
    hdcMem: 0,
    hBmp: 0,
    hOldBmp: 0,
    pBits: 0,
    capW: 0,
    capH: 0,
    lastW: 0,
    lastH: 0,
    scale: 0.75,
    cy: 0.0,
    cyOffset: 0.0,
    barWidthPx: 0.0,
    lastLeftPx: -1.0,
    lastFishPx: -1.0,
    benzCtrl: 0,
    stripSeen: false,
    detectStreak: 0,
    castMeterX: -1,
    castMeterFound: false,
    ; Session runtime (Benz macro.py loop state)
    needRod: false,
    proven: false,
    failedCasts: 0,
    restCount: 0,
    restUntil: 0,
    nextCastAt: 0,
    castHoldStartedAt: 0,
    castPeakPct: 0.0,
    speedPauseMs: 600,
    speedPauseMinMs: 180,
    speedEarlyStreak: 0,
    fastCast: false,
    castTargetPct: 95.0,
    blackViews: 0,
    totalViews: 0,
    ; Pixel Shake click state
    shakePrevX: -1,
    shakePrevY: -1,
    shakePrevAt: 0,
    shakeHitAt: 0,
    shakeSameHits: 0,
    ; Special rod pixel trackers
    bfLastSlashAt: 0,
    bfPrevSlashX: -1.0,
    bfPrevSlashT: 0.0,
    fallTracks: [],
    fallGoalX: -1.0,
    fallGoalUntil: 0,
    ; Scan View overlay state (Benz scan.py)
    scanGui: 0,
    scanLastDraw: 0,
    scanRect: 0,
    scanReelBox: 0,
    scanReel: 0,
    scanReelAt: 0,
    scanHeld: false,
    scanCastBox: 0,
    scanCastPct: "",
    scanCastAt: 0,
    scanShakeX: -1,
    scanShakeY: -1,
    scanShakeAt: 0
}

global NoMemSettingsGui := 0

ShowMemoryRequiredPopup(featureName := "This feature") {
    label := (featureName != "") ? featureName : "This feature"
    MsgBox(label " is a memory-reading feature.`n`nTurn off No-Mem (Home -> Quick Hotkeys) to use it.", "Memory Feature Disabled", "Iconi 0x40000")
}

GetNoMemPref(key, defVal) {
    global USERPREFS
    return USERPREFS.Has(key) ? USERPREFS[key] : defVal
}

SetNoMemPref(key, val, save := true) {
    global USERPREFS, SETTINGS
    USERPREFS[key] := val
    SETTINGS["user"][key] := val
    if (save)
        SaveSettingsFile()
}

IsNoMemoryModeEnabled() {
    global USERPREFS
    return USERPREFS.Has("no_memory_mode") && USERPREFS["no_memory_mode"] ? true : false
}

SetNoMemoryModeEnabled(val) {
    global USERPREFS, SETTINGS, Macro
    v := val ? 1 : 0
    USERPREFS["no_memory_mode"] := v
    SETTINGS["user"]["no_memory_mode"] := v
    SaveSettingsFile()

    if (IsSet(Macro) && Macro && Macro.phase != "OFF")
        try StopActiveMacroCycle()

    if (v) {
        ; Immediately close any Roblox process handle and stop memory-only watchers.
        try ResetRobloxAttachmentState()
        try StopHuntTracker()
        try SetWaypointTracking(0)
        try StopTreasureMapWaypoint()
        try StopBlackFairyMacro()
        try StopHarpoonSpearWatcher()
        try StopCrabCages("No-Memory Mode enabled")
        try StopAutoEgg("No-Memory Mode enabled")
        try SetViGEmModeEnabled(false)
        PixelVisionResetCalibration()
    } else {
        HidePixelScanOverlay()
    }
    try SyncMemOnlyControlsUi()
    try UpdateRobloxUiState()
}

PixelVisionResetCatch() {
    global g_PixelVision
    g_PixelVision.cyOffset := 0.0
    g_PixelVision.barWidthPx := 0.0
    g_PixelVision.lastLeftPx := -1.0
    g_PixelVision.lastFishPx := -1.0
    if (IsObject(g_PixelVision.benzCtrl))
        g_PixelVision.benzCtrl.Reset()
    g_PixelVision.stripSeen := false
    g_PixelVision.detectStreak := 0
    g_PixelVision.bfPrevSlashX := -1.0
    g_PixelVision.bfPrevSlashT := 0.0
    g_PixelVision.fallTracks := []
    g_PixelVision.fallGoalX := -1.0
    g_PixelVision.fallGoalUntil := 0
    g_PixelVision.castHoldStartedAt := 0
    g_PixelVision.castPeakPct := 0.0
}

PixelVisionResetSession() {
    global g_PixelVision
    PixelVisionResetCatch()
    g_PixelVision.needRod := false
    g_PixelVision.proven := false
    g_PixelVision.failedCasts := 0
    g_PixelVision.restCount := 0
    g_PixelVision.restUntil := 0
    g_PixelVision.nextCastAt := 0
    g_PixelVision.speedPauseMs := 600
    g_PixelVision.speedPauseMinMs := 180
    g_PixelVision.speedEarlyStreak := 0
    g_PixelVision.fastCast := false
    g_PixelVision.blackViews := 0
    g_PixelVision.totalViews := 0
    g_PixelVision.shakePrevX := -1
    g_PixelVision.shakePrevY := -1
    g_PixelVision.shakeSameHits := 0
}

PixelVisionResetCalibration() {
    global g_PixelVision
    PixelVisionResetSession()
    g_PixelVision.lastW := 0
    g_PixelVision.lastH := 0
    g_PixelVision.cy := 0.0
    g_PixelVision.castMeterX := -1
    g_PixelVision.castMeterFound := false
}

CleanupPixelVisionGdi() {
    global g_PixelVision
    HidePixelScanOverlay(true)
    if (g_PixelVision.hdcMem) {
        if (g_PixelVision.hOldBmp)
            try DllCall("gdi32\SelectObject", "Ptr", g_PixelVision.hdcMem, "Ptr", g_PixelVision.hOldBmp)
        if (g_PixelVision.hBmp)
            try DllCall("gdi32\DeleteObject", "Ptr", g_PixelVision.hBmp)
        try DllCall("gdi32\DeleteDC", "Ptr", g_PixelVision.hdcMem)
    }
    g_PixelVision.hdcMem := 0
    g_PixelVision.hBmp := 0
    g_PixelVision.hOldBmp := 0
    g_PixelVision.pBits := 0
    g_PixelVision.capW := 0
    g_PixelVision.capH := 0
}

GetNoMemRobloxHwnd() {
    global ROBLOX_INSTANCE
    hwnd := WinActive("ahk_exe " ROBLOX_INSTANCE)
    if (hwnd)
        return hwnd
    return WinExist("ahk_exe " ROBLOX_INSTANCE)
}

GetNoMemRobloxClientRect(hwnd := 0) {
    if (!hwnd)
        hwnd := GetNoMemRobloxHwnd()
    if (!hwnd || !DllCall("user32\IsWindowVisible", "Ptr", hwnd))
        return 0
    rc := Buffer(16, 0)
    if !DllCall("user32\GetClientRect", "Ptr", hwnd, "Ptr", rc.Ptr)
        return 0
    cw := NumGet(rc, 8, "Int")
    ch := NumGet(rc, 12, "Int")
    if (cw < 640 || ch < 360)
        return 0
    pt := Buffer(8, 0)
    if !DllCall("user32\ClientToScreen", "Ptr", hwnd, "Ptr", pt.Ptr)
        return 0
    return { hwnd: hwnd, x: NumGet(pt, 0, "Int"), y: NumGet(pt, 4, "Int"), w: cw, h: ch }
}

; Captures screen rect (sx, sy, w, h) into reusable top-down 32-bit BGRA DIB.
PixelCaptureBox(sx, sy, w, h) {
    global g_PixelVision
    if (w <= 0 || h <= 0)
        return 0

    if (!g_PixelVision.hdcMem || g_PixelVision.capW != w || g_PixelVision.capH != h) {
        if (g_PixelVision.hdcMem) {
            if (g_PixelVision.hOldBmp)
                try DllCall("gdi32\SelectObject", "Ptr", g_PixelVision.hdcMem, "Ptr", g_PixelVision.hOldBmp)
            if (g_PixelVision.hBmp)
                try DllCall("gdi32\DeleteObject", "Ptr", g_PixelVision.hBmp)
            try DllCall("gdi32\DeleteDC", "Ptr", g_PixelVision.hdcMem)
        }
        g_PixelVision.hdcMem := 0
        g_PixelVision.hBmp := 0
        g_PixelVision.hOldBmp := 0
        g_PixelVision.pBits := 0
        g_PixelVision.capW := 0
        g_PixelVision.capH := 0

        hdcScreen := DllCall("user32\GetDC", "Ptr", 0, "Ptr")
        if (!hdcScreen)
            return 0
        hdcMem := DllCall("gdi32\CreateCompatibleDC", "Ptr", hdcScreen, "Ptr")
        bmi := Buffer(40, 0)
        NumPut("UInt", 40, bmi, 0)
        NumPut("Int", w, bmi, 4)
        NumPut("Int", -h, bmi, 8)     ; negative = top-down DIB
        NumPut("UShort", 1, bmi, 12)
        NumPut("UShort", 32, bmi, 14)
        pBits := 0
        hBmp := DllCall("gdi32\CreateDIBSection", "Ptr", hdcScreen, "Ptr", bmi.Ptr, "UInt", 0, "Ptr*", &pBits, "Ptr", 0, "UInt", 0, "Ptr")
        DllCall("user32\ReleaseDC", "Ptr", 0, "Ptr", hdcScreen)
        if (!hdcMem || !hBmp || !pBits) {
            if (hBmp)
                DllCall("gdi32\DeleteObject", "Ptr", hBmp)
            if (hdcMem)
                DllCall("gdi32\DeleteDC", "Ptr", hdcMem)
            return 0
        }
        hOld := DllCall("gdi32\SelectObject", "Ptr", hdcMem, "Ptr", hBmp, "Ptr")
        g_PixelVision.hdcMem := hdcMem
        g_PixelVision.hBmp := hBmp
        g_PixelVision.hOldBmp := hOld
        g_PixelVision.pBits := pBits
        g_PixelVision.capW := w
        g_PixelVision.capH := h
    }

    hdcSrc := DllCall("user32\GetDC", "Ptr", 0, "Ptr")
    if (!hdcSrc)
        return 0
    ok := false
    try {
        ok := DllCall("gdi32\BitBlt", "Ptr", g_PixelVision.hdcMem, "Int", 0, "Int", 0, "Int", w, "Int", h,
            "Ptr", hdcSrc, "Int", sx, "Int", sy, "UInt", 0x00CC0020)
    } finally {
        DllCall("user32\ReleaseDC", "Ptr", 0, "Ptr", hdcSrc)
    }
    return ok ? g_PixelVision.pBits : 0
}

PixelEnsureReelGeometry(cw, ch) {
    global g_PixelVision
    static REF_W := 2560.0
    static REF_H := 1377.0

    if (g_PixelVision.lastW = cw && g_PixelVision.lastH = ch && g_PixelVision.cy > 0)
        return

    g_PixelVision.lastW := cw
    g_PixelVision.lastH := ch
    g_PixelVision.cyOffset := 0.0
    g_PixelVision.castMeterX := -1
    g_PixelVision.castMeterFound := false

    ; Fisch's reel bar scales horizontally with viewport width (including 21:9 ultrawide),
    ; while its vertical anchor stays at ~85.65% of viewport height.
    g_PixelVision.scale := Max(0.35, cw / REF_W)
    if (cw = 2560 && ch = 1377)
        g_PixelVision.cy := 1181.0
    else if (cw = 1920 && ch = 1080)
        g_PixelVision.cy := 924.5
    else if (cw = 1920 && ch = 1017)
        g_PixelVision.cy := 869.0
    else
        g_PixelVision.cy := 0.8565 * ch
}

; Reads the Fisch reel bar directly from screen pixels.
PixelReadReel(hwnd := 0) {
    global g_PixelVision
    static TRACK_W := 1036.0
    static STRIP_H := 200.0

    rect := GetNoMemRobloxClientRect(hwnd)
    if (!rect)
        return 0

    PixelEnsureReelGeometry(rect.w, rect.h)
    s := g_PixelVision.scale
    cy := g_PixelVision.cy + g_PixelVision.cyOffset

    bw := Max(120, Round(TRACK_W * s))
    bh := Max(48, Round(STRIP_H * s))
    bx := Max(0, Round(rect.w / 2.0 - bw / 2.0))
    by := Max(0, Round(cy - bh / 2.0))
    if (bx + bw > rect.w)
        bw := rect.w - bx
    if (by + bh > rect.h)
        bh := rect.h - by
    if (bw < 100 || bh < 40)
        return 0

    g_PixelVision.scanRect := rect
    g_PixelVision.scanReelBox := { x: bx, y: by, w: bw, h: bh, cy: cy }

    pBits := PixelCaptureBox(rect.x + bx, rect.y + by, bw, bh)
    if (!pBits)
        return 0

    ; Track black-screen frames for failed-cast diagnosis.
    g_PixelVision.totalViews += 1
    midAddr := pBits + (bh // 2) * bw * 4 + (bw // 2) * 4
    if (Max(NumGet(midAddr, 0, "UChar"), NumGet(midAddr, 1, "UChar"), NumGet(midAddr, 2, "UChar")) < 10)
        g_PixelVision.blackViews += 1

    yMid := Round(cy - by)
    if (yMid < 10 || yMid >= bh - 10)
        yMid := bh // 2

    stripRes := PixelCheckReelStripEdges(pBits, bw, bh, yMid, s, g_PixelVision.stripSeen)
    stripOk := IsObject(stripRes)
    if (stripOk) {
        g_PixelVision.stripSeen := true
        if (Abs(stripRes.dy) > 1) {
            yMid := stripRes.yMid
            g_PixelVision.cyOffset := Max(-42.0 * s, Min(42.0 * s, g_PixelVision.cyOffset + stripRes.dy * 0.45))
        }
    }

    stepX := Max(1, Round(2.0 * s))
    fishPx := PixelFindFishMarker(pBits, bw, bh, yMid, s, stepX, stripOk)
    if (fishPx < 0)
        return 0

    barRes := PixelFindWhiteBar(pBits, bw, bh, yMid, s, stepX, fishPx)
    isWhite := IsObject(barRes)
    isRed := false
    if (!isWhite) {
        barRes := PixelFindRedBar(pBits, bw, bh, yMid, s, stepX, fishPx)
        isRed := IsObject(barRes)
    }
    if (!IsObject(barRes) && stripOk)
        barRes := PixelFindLipBar(pBits, bw, bh, yMid, s, stepX, fishPx)

    if (!IsObject(barRes)) {
        if (!stripOk && !g_PixelVision.stripSeen)
            return 0
        g_PixelVision.lastFishPx := fishPx
        prog := PixelReadProgressBar(pBits, bw, bh, yMid, s)
        out := {
            fishPos: Max(0.0, Min(1.0, fishPx / bw)),
            hasBar: false,
            barPos: 0.5,
            barLeft: 0.0,
            barRight: 0.0,
            barWidth: (g_PixelVision.barWidthPx > 0) ? Max(0.04, Min(0.88, g_PixelVision.barWidthPx / bw)) : 0.25,
            progress: prog,
            sure: false,
            stripOk: stripOk
        }
        g_PixelVision.scanReel := out
        g_PixelVision.scanReelAt := A_TickCount
        return out
    }

    if (!stripOk && !isWhite && !g_PixelVision.stripSeen)
        return 0

    barLeft := barRes.left
    barRight := barRes.right
    barW := barRight - barLeft
    if (barW < 0.015 * bw || barW > 0.90 * bw)
        return 0

    g_PixelVision.lastFishPx := fishPx
    g_PixelVision.lastLeftPx := barLeft
    ; Allow Krampus Kraken chain shrink or rod growth to adapt smoothly from verified bar reads.
    if ((isWhite || isRed) && barLeft > 4 && barRight < bw - 4)
        g_PixelVision.barWidthPx := (g_PixelVision.barWidthPx > 0) ? (g_PixelVision.barWidthPx * 0.70 + barW * 0.30) : barW
    else if (g_PixelVision.barWidthPx <= 0 && (isWhite || isRed))
        g_PixelVision.barWidthPx := barW

    if (isWhite && barRes.HasOwnProp("cyShift") && Abs(barRes.cyShift) <= 18.0 * s)
        g_PixelVision.cyOffset := Max(-42.0 * s, Min(42.0 * s, g_PixelVision.cyOffset + barRes.cyShift * 0.35))

    prog := PixelReadProgressBar(pBits, bw, bh, yMid, s)
    sure := isWhite && (fishPx > barLeft && fishPx < barRight) && (stripOk || g_PixelVision.stripSeen)

    out := {
        fishPos: Max(0.0, Min(1.0, fishPx / bw)),
        hasBar: true,
        barPos: Max(0.0, Min(1.0, (barLeft + barRight) / (2.0 * bw))),
        barLeft: Max(0.0, Min(1.0, barLeft / bw)),
        barRight: Max(0.0, Min(1.0, barRight / bw)),
        barWidth: Max(0.04, Min(0.88, barW / bw)),
        progress: prog,
        sure: sure,
        stripOk: stripOk
    }
    g_PixelVision.scanReel := out
    g_PixelVision.scanReelAt := A_TickCount
    return out
}

; Top and bottom edges of the dark reel track span almost the whole width (Benz _strip).
; Scans a wide vertical offset range so ultrawide/windowed screens auto-lock onto true yMid.
PixelCheckReelStripEdges(pBits, bw, bh, yMid, s, alreadySeen) {
    stride := bw * 4
    colStep := Max(2, bw // 96)
    thresh := alreadySeen ? 0.48 : 0.56
    offsets := alreadySeen ? [0, -2, 2, -4, 4, -8, 8] : [0, -3, 3, -6, 6, -10, 10, -14, 14, -18, 18, -24, 24, -30, 30]

    for _, d in offsets {
        dy := Round(d * s)
        yInTop  := yMid + dy - Round(19 * s)
        yOutTop := yMid + dy - Round(30 * s)
        yInBot  := yMid + dy + Round(19 * s)
        yOutBot := yMid + dy + Round(30 * s)
        if (yOutTop < 0 || yOutBot >= bh || yInTop < 0 || yInBot >= bh)
            continue

        oInTop  := yInTop * stride
        oOutTop := yOutTop * stride
        oInBot  := yInBot * stride
        oOutBot := yOutBot * stride

        hits := 0
        total := 0
        x := 0
        while (x < bw) {
            xo := x * 4
            p1 := pBits + oInTop + xo,  q1 := pBits + oOutTop + xo
            dTop := Max(Abs(NumGet(p1, 0, "UChar") - NumGet(q1, 0, "UChar"))
                      , Abs(NumGet(p1, 1, "UChar") - NumGet(q1, 1, "UChar"))
                      , Abs(NumGet(p1, 2, "UChar") - NumGet(q1, 2, "UChar")))
            if (dTop > 8) {
                p2 := pBits + oInBot + xo, q2 := pBits + oOutBot + xo
                dBot := Max(Abs(NumGet(p2, 0, "UChar") - NumGet(q2, 0, "UChar"))
                          , Abs(NumGet(p2, 1, "UChar") - NumGet(q2, 1, "UChar"))
                          , Abs(NumGet(p2, 2, "UChar") - NumGet(q2, 2, "UChar")))
                if (dBot > 8)
                    hits += 1
            }
            total += 1
            x += colStep
        }
        if (total > 0 && (hits / total) >= thresh)
            return { yMid: yMid + dy, dy: dy }
    }
    return 0
}

; Finds the vertical slate-grey Fisch fish marker (BGR 91,74,66).
; Checks the protruding top/bottom caps (+-28..33*s) so track borders (+-21*s) and
; player bar edges (+-26*s) never false-trigger, even when a rod slash crosses center.
PixelFindFishMarker(pBits, bw, bh, yMid, s, stepX, stripOk) {
    global g_PixelVision
    stride := bw * 4

    ; Indices 1-2 = top protruding cap, 3-9 = inner body, 10-11 = bottom protruding cap.
    rowOffsets := []
    rowKinds := []
    for _, r in [-33, -28, -21, -14, -7, 0, 7, 14, 21, 28, 33] {
        yy := yMid + Round(r * s)
        if (yy >= 0 && yy < bh) {
            rowOffsets.Push(yy * stride)
            rowKinds.Push(r <= -28 ? -1 : (r >= 28 ? 1 : 0))
        }
    }
    nRows := rowOffsets.Length
    if (nRows < 7)
        return -1.0

    minRun := Max(4.0, 5.0 * s)
    maxRun := Max(12.0, 26.0 * s)
    strictHit := []
    looseHit := []
    xs := []

    x := 0
    while (x < bw) {
        xo := x * 4
        cnt := 0
        capTop := 0
        capBot := 0
        idx := 1
        while (idx <= nRows) {
            addr := pBits + rowOffsets[idx] + xo
            b := NumGet(addr, 0, "UChar")
            g := NumGet(addr, 1, "UChar")
            r := NumGet(addr, 2, "UChar")
            if (Abs(b - 91) < 28 && Abs(g - 74) < 28 && Abs(r - 66) < 28) {
                cnt += 1
                k := rowKinds[idx]
                if (k < 0)
                    capTop += 1
                else if (k > 0)
                    capBot += 1
            }
            idx += 1
        }
        xs.Push(x)
        hasCaps := (capTop >= 1 && capBot >= 1)
        strictHit.Push(hasCaps && cnt >= 6)
        ; Loose tier survives bright rod slashes crossing the center while both caps remain visible.
        looseHit.Push(hasCaps && cnt >= 3)
        x += stepX
    }

    bestCenter := -1.0
    for _, hitArr in [strictHit, looseHit] {
        bestW := -1.0
        bestDist := 1e9
        inRun := false
        rStart := 0
        i := 1
        len := xs.Length
        while (i <= len + 1) {
            on := (i <= len) && hitArr[i]
            if (on && !inRun) {
                inRun := true
                rStart := xs[i]
            } else if (!on && inRun) {
                inRun := false
                rEnd := xs[i - 1] + stepX
                rw := rEnd - rStart
                if (rw >= minRun && rw <= maxRun) {
                    cx := (rStart + rEnd - 1) / 2.0
                    dist := (g_PixelVision.lastFishPx >= 0) ? Abs(cx - g_PixelVision.lastFishPx) : 0.0
                    if (g_PixelVision.lastFishPx >= 0) {
                        if (dist < bestDist) {
                            bestDist := dist
                            bestW := rw
                            bestCenter := cx
                        }
                    } else if (rw > bestW) {
                        bestW := rw
                        bestCenter := cx
                    }
                }
            }
            i += 1
        }
        if (bestCenter >= 0)
            break
    }

    if (bestCenter >= 0)
        return bestCenter

    if (!stripOk)
        return -1.0

    ; Custom-colored fish marker fallback: the marker protrudes above & below the reel track.
    ; Guard against teleporting across the bar during a 1-frame slash blip.
    yTop := yMid - Round(33 * s)
    yBot := yMid + Round(33 * s)
    if (yTop < 0 || yBot >= bh)
        return -1.0
    dOff := Max(4, Round(12 * s))
    edgePad := Max(dOff + 4, Round(0.035 * bw))
    maxJump := 0.18 * bw
    oTop := yTop * stride
    oBot := yBot * stride
    bestScore := 28.0
    bestX := -1.0
    x := edgePad
    while (x < bw - edgePad) {
        if (g_PixelVision.lastFishPx >= 0 && Abs(x - g_PixelVision.lastFishPx) > maxJump) {
            x += stepX
            continue
        }
        pt := pBits + oTop + x * 4
        pb := pBits + oBot + x * 4
        tb := NumGet(pt, 0, "UChar"), tg := NumGet(pt, 1, "UChar"), tr := NumGet(pt, 2, "UChar")
        bb := NumGet(pb, 0, "UChar"), bg := NumGet(pb, 1, "UChar"), br := NumGet(pb, 2, "UChar")
        tbDiff := Max(Abs(tb - bb), Abs(tg - bg), Abs(tr - br))
        if (tbDiff < 24) {
            ptL := pBits + oTop + (x - dOff) * 4, ptR := pBits + oTop + (x + dOff) * 4
            pbL := pBits + oBot + (x - dOff) * 4, pbR := pBits + oBot + (x + dOff) * 4
            sT := Min(Max(Abs(tb - NumGet(ptL, 0, "UChar")), Abs(tg - NumGet(ptL, 1, "UChar")), Abs(tr - NumGet(ptL, 2, "UChar")))
                    , Max(Abs(tb - NumGet(ptR, 0, "UChar")), Abs(tg - NumGet(ptR, 1, "UChar")), Abs(tr - NumGet(ptR, 2, "UChar"))))
            sB := Min(Max(Abs(bb - NumGet(pbL, 0, "UChar")), Abs(bg - NumGet(pbL, 1, "UChar")), Abs(br - NumGet(pbL, 2, "UChar")))
                    , Max(Abs(bb - NumGet(pbR, 0, "UChar")), Abs(bg - NumGet(pbR, 1, "UChar")), Abs(br - NumGet(pbR, 2, "UChar"))))
            sc := Min(sT, sB) - 0.6 * tbDiff
            if (g_PixelVision.lastFishPx >= 0)
                sc -= 50.0 * Min(Abs(x - g_PixelVision.lastFishPx) / bw, 0.3)
            if (sc > bestScore) {
                bestScore := sc
                bestX := x + 0.0
            }
        }
        x += stepX
    }
    return bestX
}

PixelFishStandsOut(pBits, bw, bh, yMid, s, cx) {
    d := Max(4, Round(11 * s))
    yRow := yMid - Round(19 * s)
    if (yRow < 0 || yRow >= bh)
        return true
    base := pBits + yRow * bw * 4
    pc := base + cx * 4
    cb := NumGet(pc, 0, "UChar"), cg := NumGet(pc, 1, "UChar"), cr := NumGet(pc, 2, "UChar")
    for _, sx in [cx - d, cx + d] {
        if (sx < 0 || sx >= bw)
            continue
        ps := base + sx * 4
        diff := Max(Abs(cb - NumGet(ps, 0, "UChar")), Abs(cg - NumGet(ps, 1, "UChar")), Abs(cr - NumGet(ps, 2, "UChar")))
        if (diff <= 12)
            return false
    }
    return true
}

; Tier 1: White player bar.
PixelFindWhiteBar(pBits, bw, bh, yMid, s, stepX, fishPx) {
    global g_PixelVision
    stride := bw * 4
    rows := []
    for _, r in [-19, -17, 17, 19] {
        yy := yMid + Round(r * s)
        if (yy >= 0 && yy < bh)
            rows.Push(yy * stride)
    }
    nRows := rows.Length
    if (nRows < 2)
        return 0

    flags := []
    xs := []
    x := 0
    while (x < bw) {
        xo := x * 4
        wCnt := 0
        for _, ro in rows {
            addr := pBits + ro + xo
            b := NumGet(addr, 0, "UChar"), g := NumGet(addr, 1, "UChar"), r := NumGet(addr, 2, "UChar")
            mn := Min(b, g, r)
            if (mn > 192 && (Max(b, g, r) - mn) < 32)
                wCnt += 1
        }
        xs.Push(x)
        flags.Push((wCnt / nRows) >= 0.6)
        x += stepX
    }

    n := xs.Length
    gapCols := Max(1, Round(10 * s / stepX))
    fishIdx := Round(fishPx / stepX) + 1
    if (fishIdx > gapCols + 1 && fishIdx <= n - gapCols) {
        if (flags[fishIdx - gapCols - 1] && flags[fishIdx + gapCols + 1]) {
            j := fishIdx - gapCols
            while (j <= fishIdx + gapCols) {
                flags[j] := true
                j += 1
            }
        }
    }

    best := PixelFindLongestMergedRun(xs, flags, stepX, Round(36 * s), Max(8, Round(0.015 * bw)))
    if (!IsObject(best))
        return 0

    cx := Round((best.left + best.right) / 2.0)
    if (Abs(cx - fishPx) < 12 * s)
        cx := (best.right - fishPx > fishPx - best.left) ? Round(best.right - 6 * s) : Round(best.left + 6 * s)
    cx := Max(0, Min(bw - 1, cx))
    ; Walk vertically outward from yMid (capped to +-42*s) so the white progress bar below
    ; (+73*s) or white HUD text/avatar above never inflates hSpan and rejects a real white bar.
    yMin := Max(0, yMid - Round(42 * s))
    yMax := Min(bh - 1, yMid + Round(42 * s))
    maxGap := Max(4, Round(6 * s))
    firstY := -1, lastY := -1, wRows := 0
    gap := 0
    y := yMid
    while (y >= yMin) {
        addr := pBits + y * stride + cx * 4
        b := NumGet(addr, 0, "UChar"), g := NumGet(addr, 1, "UChar"), r := NumGet(addr, 2, "UChar")
        mn := Min(b, g, r)
        if (mn > 192 && (Max(b, g, r) - mn) < 32) {
            firstY := y
            if (lastY < 0)
                lastY := y
            wRows += 1
            gap := 0
        } else {
            gap += 1
            if (firstY >= 0 && gap > maxGap)
                break
        }
        y -= 1
    }
    gap := 0
    y := yMid + 1
    while (y <= yMax) {
        addr := pBits + y * stride + cx * 4
        b := NumGet(addr, 0, "UChar"), g := NumGet(addr, 1, "UChar"), r := NumGet(addr, 2, "UChar")
        mn := Min(b, g, r)
        if (mn > 192 && (Max(b, g, r) - mn) < 32) {
            if (firstY < 0)
                firstY := y
            lastY := y
            wRows += 1
            gap := 0
        } else {
            gap += 1
            if (lastY >= 0 && gap > maxGap)
                break
        }
        y += 1
    }
    hSpan := (firstY >= 0) ? (lastY - firstY + 1) : 0
    if (hSpan < 24 * s || hSpan > 78 * s || wRows < 18 * s)
        return 0

    w := best.right - best.left
    if (g_PixelVision.barWidthPx > 0 && w < g_PixelVision.barWidthPx * 0.85) {
        if (Abs(fishPx - best.right) < 22 * s)
            best.right := Min(bw, best.left + g_PixelVision.barWidthPx)
        else if (Abs(fishPx - best.left) < 22 * s)
            best.left := Max(0, best.right - g_PixelVision.barWidthPx)
    }
    best.cyShift := ((firstY + lastY) / 2.0) - yMid
    return best
}

; Tier 2: Red/brown tinted bar when fish is outside the bar (Benz RedReader).
PixelFindRedBar(pBits, bw, bh, yMid, s, stepX, fishPx) {
    global g_PixelVision
    stride := bw * 4
    rows := []
    for _, r in [-23, -10, 0, 10, 22] {
        yy := yMid + Round(r * s)
        if (yy >= 0 && yy < bh)
            rows.Push(yy * stride)
    }
    nRows := rows.Length
    if (nRows < 3)
        return 0

    flags := []
    xs := []
    x := 0
    while (x < bw) {
        xo := x * 4
        rCnt := 0
        for _, ro in rows {
            addr := pBits + ro + xo
            b := NumGet(addr, 0, "UChar"), g := NumGet(addr, 1, "UChar"), r := NumGet(addr, 2, "UChar")
            if (r > 55 && r < 210 && (r - Max(b, g)) >= 8 && (r - Min(b, g)) >= 14)
                rCnt += 1
        }
        xs.Push(x)
        flags.Push((rCnt / nRows) >= 0.55)
        x += stepX
    }

    best := PixelFindLongestMergedRun(xs, flags, stepX, Round(44 * s), Max(12, Round(0.025 * bw)))
    if (!IsObject(best))
        return 0
    w := best.right - best.left
    if (w > 0.85 * bw)
        return 0
    if (g_PixelVision.barWidthPx > 0 && Abs(w - g_PixelVision.barWidthPx) > 0.22 * bw)
        return 0
    return best
}

; Tier 3: Universal lip-contrast bar for colorful/gradient/glowing rods (Benz AnyReader._lip_bar).
PixelFindLipBar(pBits, bw, bh, yMid, s, stepX, fishPx) {
    global g_PixelVision
    stride := bw * 4
    yLipT := yMid - Round(24 * s), yOutT := yMid - Round(31 * s)
    yLipB := yMid + Round(24 * s), yOutB := yMid + Round(31 * s)
    if (yOutT < 0 || yOutB >= bh)
        return 0

    oLT := yLipT * stride, oOT := yOutT * stride
    oLB := yLipB * stride, oOB := yOutB * stride
    scores := []
    xs := []
    minS := 999.0, maxS := 0.0
    x := 0
    while (x < bw) {
        xo := x * 4
        p1 := pBits + oLT + xo, q1 := pBits + oOT + xo
        p2 := pBits + oLB + xo, q2 := pBits + oOB + xo
        dT := Min(60, Max(Abs(NumGet(p1, 0, "UChar") - NumGet(q1, 0, "UChar"))
                        , Abs(NumGet(p1, 1, "UChar") - NumGet(q1, 1, "UChar"))
                        , Abs(NumGet(p1, 2, "UChar") - NumGet(q1, 2, "UChar"))))
        dB := Min(60, Max(Abs(NumGet(p2, 0, "UChar") - NumGet(q2, 0, "UChar"))
                        , Abs(NumGet(p2, 1, "UChar") - NumGet(q2, 1, "UChar"))
                        , Abs(NumGet(p2, 2, "UChar") - NumGet(q2, 2, "UChar"))))
        sc := (dT + dB) * 0.5 + Min(dT, dB) * 0.5
        if (Abs(x - fishPx) <= 11 * s)
            sc := (scores.Length > 0) ? scores[scores.Length] : 0.0
        scores.Push(sc)
        xs.Push(x)
        if (sc < minS)
            minS := sc
        if (sc > maxS)
            maxS := sc
        x += stepX
    }

    if ((maxS - minS) < 9.0)
        return 0

    thresh := minS + 0.42 * (maxS - minS)
    bestSum := 0.0, curSum := 0.0
    bestL := 1, bestR := 1, curL := 1
    for i, sc in scores {
        v := sc - thresh
        if (curSum + v > 0) {
            curSum += v
            if (curSum > bestSum) {
                bestSum := curSum
                bestL := curL
                bestR := i
            }
        } else {
            curSum := 0.0
            curL := i + 1
        }
    }
    if (bestSum <= 0)
        return 0

    leftPx := xs[bestL]
    rightPx := xs[bestR] + stepX
    w := rightPx - leftPx
    if (w < 0.05 * bw || w > 0.88 * bw)
        return 0
    if (g_PixelVision.barWidthPx > 0 && Abs(w - g_PixelVision.barWidthPx) > 0.22 * bw)
        return 0
    ; Reject empty dark track false-positives (dark neutral interior at yMid).
    oMid := yMid * stride
    darkCnt := 0, chkCnt := 0
    sx := leftPx + Max(2, Round(w * 0.15))
    sxEnd := rightPx - Max(2, Round(w * 0.15))
    sStep := Max(2, Round((sxEnd - sx) / 8.0))
    while (sx <= sxEnd) {
        if (Abs(sx - fishPx) > 10 * s) {
            pm := pBits + oMid + sx * 4
            mb := NumGet(pm, 0, "UChar"), mg := NumGet(pm, 1, "UChar"), mr := NumGet(pm, 2, "UChar")
            if (Max(mb, mg, mr) < 58 && (Max(mb, mg, mr) - Min(mb, mg, mr)) < 16)
                darkCnt += 1
            chkCnt += 1
        }
        sx += sStep
    }
    if (chkCnt >= 3 && (darkCnt / chkCnt) >= 0.70)
        return 0
    return { left: leftPx, right: rightPx }
}

PixelFindLongestMergedRun(xs, flags, stepX, maxGapPx, minWidthPx) {
    runs := []
    inRun := false
    rStart := 0
    n := xs.Length
    i := 1
    while (i <= n + 1) {
        on := (i <= n) && flags[i]
        if (on && !inRun) {
            inRun := true
            rStart := xs[i]
        } else if (!on && inRun) {
            inRun := false
            rEnd := xs[i - 1] + stepX
            if (runs.Length > 0 && (rStart - runs[runs.Length].right) <= maxGapPx)
                runs[runs.Length].right := rEnd
            else
                runs.Push({ left: rStart, right: rEnd })
        }
        i += 1
    }

    best := 0
    bestW := minWidthPx
    for _, r in runs {
        w := r.right - r.left
        if (w > bestW) {
            bestW := w
            best := r
        }
    }
    return best
}

; Reads the white progress bar directly below the reel bar (0..100 or "").
PixelReadProgressBar(pBits, bw, bh, yMid, s) {
    yRow := yMid + Round(73 * s)
    if (yRow < 0 || yRow >= bh)
        return ""
    x0 := Max(0, Round(bw * 0.232))
    x1 := Min(bw - 1, Round(bw * 0.768))
    span := x1 - x0 + 1
    if (span < 40)
        return ""

    base := pBits + yRow * bw * 4
    step := Max(1, span // 120)
    isWh := []
    bright := []
    x := x0
    while (x <= x1) {
        p := base + x * 4
        b := NumGet(p, 0, "UChar"), g := NumGet(p, 1, "UChar"), r := NumGet(p, 2, "UChar")
        mn := Min(b, g, r)
        isWh.Push((mn > 195 && (Max(b, g, r) - mn) < 35) ? 1 : 0)
        bright.Push((b + g + r) / 3.0)
        x += step
    }

    n := isWh.Length
    if (n < 10)
        return ""

    bestEdge := 0
    bestVal := 0
    cur := 0
    for i, wv in isWh {
        cur += (wv ? 1 : -1)
        if (cur > bestVal) {
            bestVal := cur
            bestEdge := i
        }
    }

    whLeft := 0
    i := 1
    while (i <= bestEdge) {
        whLeft += isWh[i]
        i += 1
    }
    whRight := 0
    darkRightSum := 0.0
    i := bestEdge + 1
    while (i <= n) {
        whRight += isWh[i]
        darkRightSum += bright[i]
        i += 1
    }
    rCnt := n - bestEdge
    if (bestEdge > 0 && (whLeft / bestEdge) < 0.85)
        return ""
    if (rCnt > 0 && ((whRight / rCnt) > 0.15 || (darkRightSum / rCnt) > 115.0))
        return ""

    return Round((bestEdge / n) * 100.0, 1)
}

; Reads the vertical cast power meter (green top cap + dark side frame + white fill).
PixelReadCastPower(hwnd := 0) {
    global g_PixelVision
    rect := GetNoMemRobloxClientRect(hwnd)
    if (!rect)
        return ""

    g_PixelVision.scanRect := rect
    f := rect.h / 1377.0
    boxX := Max(0, Round(rect.w / 2.0 - 220 * f))
    boxY := Max(0, Round(rect.h * 0.22))
    boxW := Min(rect.w - boxX, Round(620 * f))
    boxH := Min(rect.h - boxY, Round(rect.h * 0.56))
    if (boxW < 60 || boxH < 80)
        return ""

    if (g_PixelVision.castMeterX >= 0) {
        pad := Max(28, Round(48 * f))
        nx0 := Max(0, g_PixelVision.castMeterX - pad)
        nx1 := Min(boxW, g_PixelVision.castMeterX + pad)
        if ((nx1 - nx0) >= 24) {
            pBits := PixelCaptureBox(rect.x + boxX + nx0, rect.y + boxY, nx1 - nx0, boxH)
            if (pBits) {
                res := PixelScanCastMeterInBuffer(pBits, nx1 - nx0, boxH, f)
                if (IsObject(res)) {
                    g_PixelVision.castMeterX := nx0 + res.cx
                    g_PixelVision.castMeterFound := true
                    g_PixelVision.scanCastBox := { x: boxX + nx0 + res.cx - Round(16 * f), y: boxY + res.capY, w: Round(32 * f), h: Round(295 * f) }
                    g_PixelVision.scanCastPct := res.pct
                    g_PixelVision.scanCastAt := A_TickCount
                    return res.pct
                }
            }
        }
    }

    pBits := PixelCaptureBox(rect.x + boxX, rect.y + boxY, boxW, boxH)
    if (!pBits)
        return ""
    res := PixelScanCastMeterInBuffer(pBits, boxW, boxH, f)
    if (IsObject(res)) {
        g_PixelVision.castMeterX := res.cx
        g_PixelVision.castMeterFound := true
        g_PixelVision.scanCastBox := { x: boxX + res.cx - Round(16 * f), y: boxY + res.capY, w: Round(32 * f), h: Round(295 * f) }
        g_PixelVision.scanCastPct := res.pct
        g_PixelVision.scanCastAt := A_TickCount
        return res.pct
    }
    return ""
}

PixelScanCastMeterInBuffer(pBits, w, h, f) {
    stride := w * 4
    colStep := Max(2, Round(3 * f))
    rowStep := Max(2, Round(3 * f))
    fullH := Max(60, Round(295 * f))

    bestScore := 0
    bestCapX := -1
    bestCapY := -1

    y := 4
    while (y < h - Round(60 * f)) {
        ro := y * stride
        x := 4
        while (x < w - 4) {
            p := pBits + ro + x * 4
            b := NumGet(p, 0, "UChar"), g := NumGet(p, 1, "UChar"), r := NumGet(p, 2, "UChar")
            if (g > 95 && (g - Max(r, b)) > 22) {
                gW := 0
                xx := x
                while (xx < Min(w - 2, x + Round(28 * f))) {
                    pp := pBits + ro + xx * 4
                    pb := NumGet(pp, 0, "UChar"), pg := NumGet(pp, 1, "UChar"), pr := NumGet(pp, 2, "UChar")
                    if (pg > 90 && (pg - Max(pr, pb)) > 18)
                        gW += 1
                    else
                        break
                    xx += 1
                }
                if (gW >= Max(4, Round(5 * f)) && gW <= Round(26 * f)) {
                    cx := x + gW // 2
                    xl := Max(0, x - 2), xr := Min(w - 1, x + gW + 1)
                    darkHits := 0
                    chk := 0
                    yy := y + Round(18 * f)
                    yEnd := Min(h - 2, y + fullH)
                    while (yy < yEnd) {
                        pl := pBits + yy * stride + xl * 4
                        pr2 := pBits + yy * stride + xr * 4
                        if (Max(NumGet(pl, 0, "UChar"), NumGet(pl, 1, "UChar"), NumGet(pl, 2, "UChar")) < 65
                         && Max(NumGet(pr2, 0, "UChar"), NumGet(pr2, 1, "UChar"), NumGet(pr2, 2, "UChar")) < 65)
                            darkHits += 1
                        chk += 1
                        yy += Round(16 * f)
                    }
                    if (chk >= 4 && (darkHits / chk) >= 0.55) {
                        sc := darkHits * 10 + gW
                        if (sc > bestScore) {
                            bestScore := sc
                            bestCapX := cx
                            bestCapY := y
                        }
                    }
                    x := xx
                }
            }
            x += colStep
        }
        y += rowStep
    }

    if (bestCapX < 0)
        return 0

    yTop := bestCapY + Max(2, Round(6 * f))
    yBot := Min(h - 1, bestCapY + fullH)
    span := yBot - yTop
    if (span < 30)
        return 0

    whiteRows := 0
    totalRows := 0
    yy := yBot
    while (yy >= yTop) {
        p := pBits + yy * stride + bestCapX * 4
        b := NumGet(p, 0, "UChar"), g := NumGet(p, 1, "UChar"), r := NumGet(p, 2, "UChar")
        mn := Min(b, g, r)
        if (mn > 175 && (Max(b, g, r) - mn) < 48)
            whiteRows += 1
        totalRows += 1
        yy -= 2
    }
    if (totalRows <= 0)
        return 0
    pct := Max(0.0, Min(100.0, (whiteRows / totalRows) * 100.0))
    return { cx: bestCapX, capY: bestCapY, pct: pct }
}

; Scans Roblox client for the blue Shake UI-Nav ring or bright white Shake button (Benz ShakeFinder).
PixelFindShakeButton(hwnd := 0) {
    global g_PixelVision
    rect := GetNoMemRobloxClientRect(hwnd)
    if (!rect)
        return 0

    g_PixelVision.scanRect := rect
    x0 := Round(rect.w * 0.10)
    y0 := Round(rect.h * 0.08)
    bw := Round(rect.w * 0.80)
    bh := Round(rect.h * 0.72)
    pBits := PixelCaptureBox(rect.x + x0, rect.y + y0, bw, bh)
    if (!pBits)
        return 0

    stride := bw * 4
    step := Max(4, Round(6 * (rect.h / 1080.0)))
    ; Search for compact clusters of Roblox's signature UI-nav blue ring (B>115, B-R>55, G>75)
    ; with bright white SHAKE text pixels right inside the center.
    cell := Max(24, Round(48 * (rect.h / 1080.0)))
    cols := bw // cell
    rows := bh // cell
    if (cols < 2 || rows < 2)
        return 0

    bestScore := 0
    bestX := -1
    bestY := -1
    ry := 0
    while (ry < rows) {
        rx := 0
        while (rx < cols) {
            cx0 := rx * cell
            cy0 := ry * cell
            blueCnt := 0
            whiteCnt := 0
            sumX := 0
            sumY := 0
            yy := cy0
            while (yy < cy0 + cell && yy < bh) {
                ro := yy * stride
                xx := cx0
                while (xx < cx0 + cell && xx < bw) {
                    p := pBits + ro + xx * 4
                    b := NumGet(p, 0, "UChar"), g := NumGet(p, 1, "UChar"), r := NumGet(p, 2, "UChar")
                    if (b > 115 && (b - r) > 55 && g > 75 && g > r) {
                        blueCnt += 1
                        sumX += xx
                        sumY += yy
                    } else if (Min(b, g, r) > 225 && (Max(b, g, r) - Min(b, g, r)) < 22) {
                        whiteCnt += 1
                    }
                    xx += step
                }
                yy += step
            }
            if (blueCnt >= 6 && whiteCnt >= 3) {
                sc := blueCnt * 2 + Min(whiteCnt, 30)
                if (sc > bestScore) {
                    bestScore := sc
                    bestX := x0 + Round(sumX / blueCnt)
                    bestY := y0 + Round(sumY / blueCnt)
                }
            }
            rx += 1
        }
        ry += 1
    }

    if (bestX < 0)
        return 0
    g_PixelVision.scanShakeX := bestX
    g_PixelVision.scanShakeY := bestY
    g_PixelVision.scanShakeAt := A_TickCount
    return { x: bestX, y: bestY, sx: rect.x + bestX, sy: rect.y + bestY }
}

; ============================================================================
;  Special Rod Pixel Modes (Black Fairy soul bar & Falling Targets)
; ============================================================================
PixelPollBlackFairy(rect) {
    global g_PixelVision
    now := A_TickCount
    if ((now - g_PixelVision.bfLastSlashAt) < 280)
        return

    s := g_PixelVision.scale
    cy := g_PixelVision.cy + g_PixelVision.cyOffset
    bw := Max(100, Round(420 * s))
    bh := Max(24, Round(64 * s))
    bx := Max(0, Round(rect.w / 2.0 - bw / 2.0))
    by := Max(0, Round(cy - 145 * s))
    if (bx + bw > rect.w || by + bh > rect.h)
        return

    pBits := PixelCaptureBox(rect.x + bx, rect.y + by, bw, bh)
    if (!pBits)
        return

    stride := bw * 4
    yMid := bh // 2
    stepX := Max(1, Round(2 * s))
    bestX := -1
    bestRun := 0
    curStart := -1
    x := 0
    while (x < bw) {
        wCnt := 0
        for _, dy in [-6, 0, 6] {
            yy := Max(0, Min(bh - 1, yMid + Round(dy * s)))
            p := pBits + yy * stride + x * 4
            b := NumGet(p, 0, "UChar"), g := NumGet(p, 1, "UChar"), r := NumGet(p, 2, "UChar")
            if (Min(b, g, r) > 225 && (Max(b, g, r) - Min(b, g, r)) < 25)
                wCnt += 1
        }
        if (wCnt >= 2) {
            if (curStart < 0)
                curStart := x
        } else if (curStart >= 0) {
            rw := x - curStart
            if (rw >= Max(2, Round(2 * s)) && rw <= Round(18 * s) && rw > bestRun) {
                bestRun := rw
                bestX := (curStart + x) / 2.0
            }
            curStart := -1
        }
        x += stepX
    }

    if (bestX < 0)
        return

    midX := bw / 2.0
    t := now / 1000.0
    if (g_PixelVision.bfPrevSlashX >= 0 && (t - g_PixelVision.bfPrevSlashT) > 0.01 && (t - g_PixelVision.bfPrevSlashT) < 0.25) {
        vx := (bestX - g_PixelVision.bfPrevSlashX) / (t - g_PixelVision.bfPrevSlashT)
        if (Abs(vx) > 60 * s && Abs(vx) < 900 * s) {
            distToMid := midX - bestX
            if ((distToMid * vx) > 0) {
                timeToMid := distToMid / vx
                if (timeToMid <= 0.070) {
                    SendInput("{Space}")
                    g_PixelVision.bfLastSlashAt := now
                    g_PixelVision.bfPrevSlashX := -1.0
                    return
                }
            }
        }
    }
    g_PixelVision.bfPrevSlashX := bestX
    g_PixelVision.bfPrevSlashT := t
}

; Scans above the reel bar for descending bright notes/gifts/arrows and returns target X (0..1) or "".
PixelPollFallingTarget(rect, fishPos) {
    global g_PixelVision
    now := A_TickCount
    if (g_PixelVision.fallGoalX >= 0 && now < g_PixelVision.fallGoalUntil)
        return g_PixelVision.fallGoalX

    s := g_PixelVision.scale
    cy := g_PixelVision.cy + g_PixelVision.cyOffset
    bw := Max(120, Round(1036.0 * s))
    bh := Max(80, Round(360.0 * s))
    bx := Max(0, Round(rect.w / 2.0 - bw / 2.0))
    by := Max(0, Round(cy - 410.0 * s))
    if (bx + bw > rect.w)
        bw := rect.w - bx
    if (by + bh > rect.h)
        bh := rect.h - by
    if (bw < 100 || bh < 60)
        return ""

    pBits := PixelCaptureBox(rect.x + bx, rect.y + by, bw, bh)
    if (!pBits)
        return ""

    ; Find bright high-saturation/white falling sprites in lower landing band (approaching bar).
    stride := bw * 4
    stepX := Max(4, Round(8 * s))
    stepY := Max(4, Round(8 * s))
    spots := []
    y := Round(bh * 0.45)
    while (y < bh - Round(10 * s)) {
        ro := y * stride
        x := Round(12 * s)
        while (x < bw - Round(12 * s)) {
            p := pBits + ro + x * 4
            b := NumGet(p, 0, "UChar"), g := NumGet(p, 1, "UChar"), r := NumGet(p, 2, "UChar")
            mx := Max(b, g, r)
            mn := Min(b, g, r)
            if (mx > 215 && ((mx - mn) > 75 || mn > 225)) {
                ; Check local contrast vs 14px left/right so clouds/snow don't match.
                pL := pBits + ro + Max(0, x - Round(14 * s)) * 4
                pR := pBits + ro + Min(bw - 1, x + Round(14 * s)) * 4
                dL := Max(Abs(b - NumGet(pL, 0, "UChar")), Abs(g - NumGet(pL, 1, "UChar")), Abs(r - NumGet(pL, 2, "UChar")))
                dR := Max(Abs(b - NumGet(pR, 0, "UChar")), Abs(g - NumGet(pR, 1, "UChar")), Abs(r - NumGet(pR, 2, "UChar")))
                if (dL > 45 && dR > 45)
                    spots.Push({ x: x, y: y })
            }
            x += stepX
        }
        y += stepY
    }

    ; Track downward motion across consecutive ticks.
    nextTracks := []
    bestGoal := ""
    bestY := -1
    for _, sp in spots {
        matched := 0
        for _, tr in g_PixelVision.fallTracks {
            if ((now - tr.t) < 220 && Abs(sp.x - tr.x) <= 14 * s && sp.y > tr.y + 2 && (sp.y - tr.y) < 90 * s) {
                matched := tr
                break
            }
        }
        if (IsObject(matched)) {
            hits := matched.hits + 1
            nextTracks.Push({ x: sp.x, y: sp.y, t: now, hits: hits })
            if (hits >= 2 && sp.y > bestY) {
                bestY := sp.y
                bestGoal := Max(0.05, Min(0.95, sp.x / bw))
            }
        } else if (nextTracks.Length < 40) {
            nextTracks.Push({ x: sp.x, y: sp.y, t: now, hits: 1 })
        }
    }
    g_PixelVision.fallTracks := nextTracks

    if (bestGoal != "") {
        g_PixelVision.fallGoalX := bestGoal
        g_PixelVision.fallGoalUntil := now + 260
        return bestGoal
    }
    return ""
}

; ============================================================================
;  Benz Scan View Overlay (transparent, click-through, streamproof WDA 0x11)
; ============================================================================
EnsurePixelScanOverlay() {
    global g_PixelVision
    if (IsObject(g_PixelVision.scanGui))
        return g_PixelVision.scanGui
    ov := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 +E0x80000 -DPIScale")
    ov.Show("NoActivate x-9999 y-9999 w64 h64")
    ; Must stay excluded from capture (0x11) so our own BitBlt never reads its own boxes.
    try DllCall("user32\SetWindowDisplayAffinity", "Ptr", ov.Hwnd, "UInt", 0x11)
    ov.Hide()
    g_PixelVision.scanGui := ov
    return ov
}

HidePixelScanOverlay(destroy := false) {
    global g_PixelVision
    if (!IsObject(g_PixelVision.scanGui))
        return
    try g_PixelVision.scanGui.Hide()
    if (destroy) {
        try g_PixelVision.scanGui.Destroy()
        g_PixelVision.scanGui := 0
    }
}

UpdatePixelScanOverlay() {
    global g_PixelVision, Macro
    if (!IsNoMemoryModeEnabled() || !GetNoMemPref("nomem_scan_overlay", 0) || Macro.phase = "OFF") {
        HidePixelScanOverlay()
        return
    }
    now := A_TickCount
    if ((now - g_PixelVision.scanLastDraw) < 55)
        return
    g_PixelVision.scanLastDraw := now

    rect := g_PixelVision.scanRect
    if (!IsObject(rect))
        return

    ov := EnsurePixelScanOverlay()
    w := rect.w, h := rect.h
    if (w < 100 || h < 100)
        return

    EnsureGdipToken()
    hdcScreen := DllCall("user32\GetDC", "Ptr", 0, "Ptr")
    hdcMem := DllCall("gdi32\CreateCompatibleDC", "Ptr", hdcScreen, "Ptr")
    bmi := Buffer(40, 0)
    NumPut("UInt", 40, bmi, 0)
    NumPut("Int", w, bmi, 4)
    NumPut("Int", -h, bmi, 8)
    NumPut("UShort", 1, bmi, 12)
    NumPut("UShort", 32, bmi, 14)
    hBmp := DllCall("gdi32\CreateDIBSection", "Ptr", hdcScreen, "Ptr", bmi.Ptr, "UInt", 0, "Ptr*", &pBits := 0, "Ptr", 0, "UInt", 0, "Ptr")
    hOld := DllCall("gdi32\SelectObject", "Ptr", hdcMem, "Ptr", hBmp, "Ptr")

    DllCall("gdiplus\GdipCreateFromHDC", "Ptr", hdcMem, "Ptr*", &gfx := 0)
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", gfx, "Int", 4)
    DllCall("gdiplus\GdipGraphicsClear", "Ptr", gfx, "UInt", 0x00000000)

    hasAnything := false

    ; 1. Reel bar scan box (slate) + fish line (yellow) + bar box (green/orange)
    if (IsObject(g_PixelVision.scanReelBox)) {
        rb := g_PixelVision.scanReelBox
        hasAnything := true
        PixelScanDrawRect(gfx, rb.x, rb.y, rb.w, rb.h, 0xAA8FA3BF, 1.5)
        if (IsObject(g_PixelVision.scanReel) && (now - g_PixelVision.scanReelAt) < 400) {
            r := g_PixelVision.scanReel
            s := g_PixelVision.scale
            d := Round(26 * s)
            fx := rb.x + r.fishPos * rb.w
            PixelScanDrawLine(gfx, fx, rb.cy - d * 2, fx, rb.cy + d * 2, 0xFFFFE94A, 2.5)
            bx0 := rb.x + r.barLeft * rb.w
            bx1 := rb.x + r.barRight * rb.w
            inside := (r.fishPos >= r.barLeft && r.fishPos <= r.barRight)
            barCol := inside ? 0xFF34D399 : 0xFFFF9F1C
            PixelScanDrawRect(gfx, bx0, rb.cy - d, Max(4, bx1 - bx0), d * 2, barCol, 2.5)
            PixelScanDrawText(gfx, bx0, rb.cy + d + 4, g_PixelVision.scanHeld ? "Bar · Holding" : "Bar · Releasing", barCol)
        }
    }

    ; 2. Cast power meter box (blue)
    if (IsObject(g_PixelVision.scanCastBox) && (now - g_PixelVision.scanCastAt) < 500) {
        cb := g_PixelVision.scanCastBox
        hasAnything := true
        PixelScanDrawRect(gfx, cb.x, cb.y, cb.w, cb.h, 0xFF38BDF8, 2.0)
        PixelScanDrawText(gfx, cb.x + cb.w + 6, cb.y + cb.h // 2, "Power " Round(g_PixelVision.scanCastPct) "%", 0xFF38BDF8)
    }

    ; 3. Shake button ring (red)
    if (g_PixelVision.scanShakeX >= 0 && (now - g_PixelVision.scanShakeAt) < 500) {
        hasAnything := true
        PixelScanDrawEllipse(gfx, g_PixelVision.scanShakeX - 36, g_PixelVision.scanShakeY - 36, 72, 72, 0xFFFF3B3B, 2.5)
        PixelScanDrawText(gfx, g_PixelVision.scanShakeX + 42, g_PixelVision.scanShakeY - 8, "SHAKE", 0xFFFF3B3B)
    }

    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gfx)

    if (hasAnything) {
        ov.Show("NoActivate")
        ptDst := Buffer(8, 0), NumPut("Int", rect.x, ptDst, 0), NumPut("Int", rect.y, ptDst, 4)
        sz := Buffer(8, 0), NumPut("Int", w, sz, 0), NumPut("Int", h, sz, 4)
        ptSrc := Buffer(8, 0)
        blend := (255 << 16) | (1 << 24)
        DllCall("user32\UpdateLayeredWindow", "Ptr", ov.Hwnd, "Ptr", hdcScreen, "Ptr", ptDst.Ptr, "Ptr", sz.Ptr,
            "Ptr", hdcMem, "Ptr", ptSrc.Ptr, "UInt", 0, "UInt*", blend, "UInt", 2)
    } else {
        ov.Hide()
    }

    DllCall("gdi32\SelectObject", "Ptr", hdcMem, "Ptr", hOld)
    DllCall("gdi32\DeleteObject", "Ptr", hBmp)
    DllCall("gdi32\DeleteDC", "Ptr", hdcMem)
    DllCall("user32\ReleaseDC", "Ptr", 0, "Ptr", hdcScreen)
}

PixelScanDrawRect(gfx, x, y, w, h, argb, width := 2.0) {
    DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", width, "Int", 2, "Ptr*", &pen := 0)
    DllCall("gdiplus\GdipDrawRectangle", "Ptr", gfx, "Ptr", pen, "Float", x, "Float", y, "Float", w, "Float", h)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
}

PixelScanDrawLine(gfx, x1, y1, x2, y2, argb, width := 2.0) {
    DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", width, "Int", 2, "Ptr*", &pen := 0)
    DllCall("gdiplus\GdipDrawLine", "Ptr", gfx, "Ptr", pen, "Float", x1, "Float", y1, "Float", x2, "Float", y2)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
}

PixelScanDrawEllipse(gfx, x, y, w, h, argb, width := 2.0) {
    DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", width, "Int", 2, "Ptr*", &pen := 0)
    DllCall("gdiplus\GdipDrawEllipse", "Ptr", gfx, "Ptr", pen, "Float", x, "Float", y, "Float", w, "Float", h)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
}

PixelScanDrawText(gfx, x, y, txt, argb) {
    DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", "Segoe UI", "Ptr", 0, "Ptr*", &fam := 0)
    DllCall("gdiplus\GdipCreateFont", "Ptr", fam, "Float", 12.0, "Int", 1, "Int", 2, "Ptr*", &fnt := 0)
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", argb, "Ptr*", &br := 0)
    rc := Buffer(16, 0)
    NumPut("Float", x, rc, 0), NumPut("Float", y, rc, 4), NumPut("Float", 220.0, rc, 8), NumPut("Float", 24.0, rc, 12)
    DllCall("gdiplus\GdipDrawString", "Ptr", gfx, "WStr", txt, "Int", -1, "Ptr", fnt, "Ptr", rc.Ptr, "Ptr", 0, "Ptr", br)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", br)
    DllCall("gdiplus\GdipDeleteFont", "Ptr", fnt)
    DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", fam)
}

; ============================================================================
;  No-Memory Fishing Loop (full Benz cast / speed / shake / recovery flow)
; ============================================================================
PickNoMemCastTarget() {
    global Macro
    if (!GetNoMemPref("nomem_cast_random", 0))
        return Macro.castThreshold + 0.0
    perfChance := Max(0, Min(100, GetNoMemPref("nomem_cast_perfect", 40) + 0))
    if (Random(1, 100) <= perfChance)
        return Max(94.0, Macro.castThreshold + 0.0)
    lo := Max(20, Min(95, GetNoMemPref("nomem_cast_min", 45) + 0))
    hi := Max(lo, Min(98, GetNoMemPref("nomem_cast_max", 88) + 0))
    return Random(lo, hi) + 0.0
}

NoMemEquipRodKey() {
    global g_PixelVision
    rodKey := Trim(GetNoMemPref("nomem_rod_key", ""))
    g_PixelVision.needRod := false
    if (rodKey = "")
        return
    SendInput("{" rodKey "}")
    Sleep(180)
}

NoMemRestMouse(rect) {
    if (!IsObject(rect))
        return
    prevMode := A_CoordModeMouse
    CoordMode("Mouse", "Screen")
    try MouseMove(rect.x + Round(rect.w * 0.57), rect.y + Round(rect.h * 0.28), 0)
    finally CoordMode("Mouse", prevMode)
}

UpdateNoMemTick() {
    global Macro, g_PixelVision

    if (Macro.phase = "OFF" || Macro.phase = "CAGES") {
        HidePixelScanOverlay()
        return
    }

    hwnd := GetNoMemRobloxHwnd()
    if (!hwnd) {
        ReleaseAllFishingMouse(true)
        HidePixelScanOverlay()
        UpdateMacroStatus("NO-MEM: WAITING FOR ROBLOX", "---", "---")
        return
    }

    ; Exponential anti-AFK backoff rest if repeated casts got no bite after proven fishing.
    if (g_PixelVision.restUntil > A_TickCount) {
        rem := Ceil((g_PixelVision.restUntil - A_TickCount) / 1000.0)
        UpdateMacroStatus("NO-MEM: NO BITE (WAIT " rem "s)", "---", "---")
        UpdatePixelScanOverlay()
        return
    }

    switch Macro.phase {
        case "CASTING":
            UpdateNoMemCastingPhase(hwnd)
        case "CASTED":
            UpdateCastedPhase()
        case "SHAKE":
            UpdateNoMemShakePhase(hwnd)
        case "FISHING":
            UpdateNoMemFishingPhase(hwnd)
        case "DONE":
            if (HasPendingDiscordRemoteAction()) {
                RunPendingDiscordRemoteAction()
                return
            }
            if (Macro.cycleEnabled)
                StartMacroCycle()
            else
                StopMacroCycle("OFF")
    }

    UpdatePixelScanOverlay()
    UpdateMacroStatus(
        GetMacroDisplayStatus(),
        (Macro.powerPercent = "" ? "---" : Macro.powerPercent "%"),
        (Macro.progressPercent = "" ? "---" : Macro.progressPercent "%")
    )

    if (Macro.phase != "OFF") {
        SendSummaryWebhook()
        CheckNoCatchAlert()
    }
}

UpdateNoMemCastingPhase(hwnd) {
    global Macro, MAIN, g_PixelVision
    static FALLBACK_FULL_HOLD_MS := 700
    static MAX_CAST_HOLD_MS := 1350

    Macro.progressPercent := ""

    ; Always check if a reel bar already started (e.g. passive mode or instant bite).
    if (DetectNoMemReelStart(hwnd)) {
        EnterNoMemFishingPhase(hwnd)
        return
    }

    if (IsPassiveModeEnabled() || !GetNoMemPref("nomem_auto_cast", 1)) {
        Macro.powerPercent := ""
        return
    }

    if (g_PixelVision.nextCastAt > A_TickCount)
        return

    if (!g_PixelVision.castHoldStartedAt) {
        maxFailed := Max(1, GetNoMemPref("nomem_max_failed_casts", 8) + 0)
        if (g_PixelVision.failedCasts >= maxFailed) {
            if (g_PixelVision.proven) {
                pauseSec := Min(120, 30 * (2 ** Min(2, g_PixelVision.restCount)))
                g_PixelVision.restCount += 1
                g_PixelVision.failedCasts := 0
                g_PixelVision.restUntil := A_TickCount + pauseSec * 1000
                return
            }
            diag := (g_PixelVision.totalViews >= 10 && g_PixelVision.blackViews > g_PixelVision.totalViews * 0.5)
                ? "Screen looks black (switch Roblox to Windowed/Borderless)."
                : "No bites after " maxFailed " casts (equip your rod and check Rod Key)."
            StopMacroWithReason(diag)
            return
        }

        if (g_PixelVision.needRod)
            NoMemEquipRodKey()

        g_PixelVision.castTargetPct := PickNoMemCastTarget()
        g_PixelVision.failedCasts += 1
        g_PixelVision.castHoldStartedAt := A_TickCount
        g_PixelVision.castPeakPct := 0.0
        Macro.castStartedAt := g_PixelVision.castHoldStartedAt
        Macro.castBarSeen := false
    }

    HoldMouse()
    elapsed := A_TickCount - g_PixelVision.castHoldStartedAt
    pct := PixelReadCastPower(hwnd)
    if (pct != "") {
        Macro.castBarSeen := true
        Macro.powerPercent := Format("{:.1f}", pct)
        if (pct > g_PixelVision.castPeakPct)
            g_PixelVision.castPeakPct := pct
        hitTarget := (pct >= g_PixelVision.castTargetPct)
        bouncedAtPeak := (g_PixelVision.castPeakPct >= 65.0 && pct <= (g_PixelVision.castPeakPct - 8.0))
        if (hitTarget || bouncedAtPeak) {
            ReleaseMouse(true)
            g_PixelVision.castHoldStartedAt := 0
            if (g_PixelVision.fastCast) {
                g_PixelVision.speedEarlyStreak := 0
                g_PixelVision.speedPauseMs := Max(g_PixelVision.speedPauseMinMs, g_PixelVision.speedPauseMs - 100)
            }
            Macro.castReleasedAt := A_TickCount
            Macro.phase := "CASTED"
            return
        }
    } else {
        Macro.powerPercent := ""
    }

    fallbackMs := Max(260, Round(FALLBACK_FULL_HOLD_MS * (g_PixelVision.castTargetPct / 100.0)))
    if ((!Macro.castBarSeen && elapsed >= fallbackMs) || elapsed >= MAX_CAST_HOLD_MS) {
        ReleaseMouse(true)
        g_PixelVision.castHoldStartedAt := 0
        if (!Macro.castBarSeen && g_PixelVision.fastCast) {
            g_PixelVision.speedEarlyStreak += 1
            g_PixelVision.speedPauseMs := Min(2400, g_PixelVision.speedPauseMs + 150 * g_PixelVision.speedEarlyStreak)
            g_PixelVision.speedPauseMinMs := g_PixelVision.speedPauseMs
        }
        Macro.castReleasedAt := A_TickCount
        Macro.phase := "CASTED"
        return
    }
}

DetectNoMemReelStart(hwnd := 0) {
    global g_PixelVision
    r := PixelReadReel(hwnd)
    if (IsObject(r) && r.hasBar && (r.sure || r.stripOk)) {
        g_PixelVision.detectStreak += 1
        if (g_PixelVision.detectStreak >= 2)
            return true
    } else {
        g_PixelVision.detectStreak := 0
    }
    return false
}

EnterNoMemFishingPhase(hwnd := 0) {
    global Macro, Controller, g_PixelVision
    Macro.lastShakedAt := 0
    Macro.fishingStartedAt := A_TickCount
    Macro.fishingLostAt := 0
    Macro.completionStreak := 0
    Macro.completionReached := false
    Macro.outcomeResolved := false
    g_PixelVision.failedCasts := 0
    g_PixelVision.restCount := 0
    g_PixelVision.needRod := false
    Controller.Reset()
    if (GetNoMemPref("nomem_shake_mode", "UI Nav (Enter)") = "Pixel Click (Blue Ring)")
        NoMemRestMouse(GetNoMemRobloxClientRect(hwnd))
    g_PixelVision.scanHeld := false
    Macro.phase := "FISHING"
    ; Run MacroLoop at 10ms while No-Mem reeling so Smith predictor gets ~80+ Hz samples.
    SetTimer(MacroLoop, 10)
}

UpdateNoMemShakePhase(hwnd) {
    global Macro, g_PixelVision

    Macro.powerPercent := ""
    Macro.progressPercent := ""
    ReleaseMouse(true)

    if (DetectNoMemReelStart(hwnd)) {
        EnterNoMemFishingPhase(hwnd)
        return
    }

    now := A_TickCount
    if (GetNoMemPref("nomem_auto_shake", 1)) {
        shakeMode := GetNoMemPref("nomem_shake_mode", "UI Nav (Enter)")
        if (shakeMode = "Pixel Click (Blue Ring)") {
            if ((now - g_PixelVision.shakeHitAt) >= 160) {
                btn := PixelFindShakeButton(hwnd)
                if (IsObject(btn)) {
                    sameSpot := (g_PixelVision.shakePrevX >= 0
                        && Abs(btn.x - g_PixelVision.shakePrevX) < 18
                        && Abs(btn.y - g_PixelVision.shakePrevY) < 18
                        && (now - g_PixelVision.shakePrevAt) < 800)
                    if (sameSpot) {
                        prevMode := A_CoordModeMouse
                        CoordMode("Mouse", "Screen")
                        try {
                            MouseMove(btn.sx, btn.sy + 18, 0)
                            Sleep(18)
                            Click("Down")
                            Sleep(25)
                            Click("Up")
                        } finally {
                            CoordMode("Mouse", prevMode)
                        }
                        g_PixelVision.shakeHitAt := A_TickCount
                        g_PixelVision.shakeSameHits += 1
                    }
                    g_PixelVision.shakePrevX := btn.x
                    g_PixelVision.shakePrevY := btn.y
                    g_PixelVision.shakePrevAt := now
                } else {
                    g_PixelVision.shakeSameHits := 0
                }
            }
        } else {
            if (!Macro.lastShakedAt || (now - Macro.lastShakedAt) >= Macro.shakingIntervalMs) {
                SendInput("{Enter}")
                Macro.lastShakedAt := now
            }
        }
    }

    biteTimeoutMs := Max(5000, (GetNoMemPref("nomem_bite_timeout_sec", 30) + 0) * 1000)
    if (Macro.castReleasedAt && (now - Macro.castReleasedAt) >= biteTimeoutMs) {
        if (g_PixelVision.failedCasts >= 3)
            g_PixelVision.needRod := true
        StartMacroCycle()
    }
}

UpdateNoMemFishingPhase(hwnd) {
    global Macro, Controller, MAIN, g_PixelVision
    static COMPLETION_SETTLE_MS := 250
    static COMPLETION_CONFIRM_TICKS := 3

    Macro.powerPercent := ""
    if (!Macro.fishingStartedAt)
        Macro.fishingStartedAt := A_TickCount

    r := PixelReadReel(hwnd)
    if (IsObject(r)) {
        Macro.fishingLostAt := 0
        if (r.progress != "") {
            Macro.progressPercent := Round(r.progress)
            if ((A_TickCount - Macro.fishingStartedAt) >= COMPLETION_SETTLE_MS && r.progress >= (MAIN["completion_threshold"] + 0.0)) {
                Macro.completionStreak += 1
                if (Macro.completionStreak >= COMPLETION_CONFIRM_TICKS)
                    Macro.completionReached := true
            } else {
                Macro.completionStreak := 0
            }
        }

        targetPos := r.fishPos
        rodMode := GetNoMemPref("nomem_rod_mode", "Auto")
        if (rodMode = "Black Fairy" && IsObject(g_PixelVision.scanRect)) {
            PixelPollBlackFairy(g_PixelVision.scanRect)
        } else if (rodMode = "Falling Targets" && IsObject(g_PixelVision.scanRect)) {
            fallX := PixelPollFallingTarget(g_PixelVision.scanRect, targetPos)
            if (fallX != "")
                targetPos := fallX
        }

        if (!IsObject(g_PixelVision.benzCtrl)) {
            latSec := Max(0.015, Min(0.090, (GetNoMemPref("nomem_latency_ms", 30) + 0) / 1000.0))
            g_PixelVision.benzCtrl := BenzNoMemController(latSec, 2.2)
        }
        tSec := A_TickCount / 1000.0
        wantHold := r.hasBar
            ? g_PixelVision.benzCtrl.Update(tSec, targetPos, r.barLeft, r.barRight)
            : g_PixelVision.benzCtrl.Update(tSec, targetPos, "", "")
        if (wantHold)
            Controller.Hold()
        else
            Controller.Release()
        g_PixelVision.scanHeld := Macro.isHolding
        return
    }

    if (!Macro.fishingLostAt)
        Macro.fishingLostAt := A_TickCount

    lostMs := A_TickCount - Macro.fishingLostAt
    ; Ignore 1-2 tick pixel blips (water splash/glow) without dropping LButton or wiping controller velocity.
    if (lostMs < 75)
        return

    ReleaseMouse(true)
    Controller.Reset()
    g_PixelVision.scanHeld := false

    if (lostMs >= 180) {
        if (!Macro.completionReached && Macro.progressPercent != "" && (Macro.progressPercent + 0.0) >= 85.0)
            Macro.completionReached := true
        ResolveFishingOutcome()
        g_PixelVision.proven := true
        g_PixelVision.failedCasts := 0
        g_PixelVision.restCount := 0
        speedOn := GetNoMemPref("nomem_speed_mode", 0) ? true : false
        delayMs := speedOn ? g_PixelVision.speedPauseMs : Max(0, GetNoMemPref("nomem_cast_delay_ms", 1200) + 0)
        g_PixelVision.fastCast := speedOn && Macro.completionReached
        g_PixelVision.nextCastAt := A_TickCount + delayMs
        PixelVisionResetCatch()
        StopMacroCycle("DONE")
    }
}

; ============================================================================
;  Benz-Fisch-Macro Predictive Smith-Predictor Controller (GPL-3.0)
;  Direct AHK v2 port of control.py from benza505/Benz-Fisch-Macro:
;  - Linear-regression velocity (slope) over rolling window
;  - Duplicate-frame filter for low-FPS games
;  - Forward integration of in-flight inputs during capture latency
;  - Online rod acceleration learning (_Learn)
;  - Optimal kinematic braking curve: v = min(sqrt(2 * BRAKE * a * |e|), 9 * |e|)
; ============================================================================
BenzSlope(samples) {
    n := samples.Length
    if (n < 2)
        return 0.0
    st := 0.0, sx := 0.0
    for p in samples {
        st += p.t
        sx += p.x
    }
    mt := st / n
    mx := sx / n
    d := 0.0, num := 0.0
    for p in samples {
        dt := p.t - mt
        d += dt * dt
        num += dt * (p.x - mx)
    }
    return (d > 1e-9) ? (num / d) : 0.0
}

class BenzNoMemController {
    BRAKE  := 0.78
    HEDGE  := 0.18
    WIN    := 1.5
    LAG    := 0.5
    FOLLOW := 0.70

    __New(latency := 0.030, accel := 2.2) {
        this.latency := latency
        this.accel := accel
        this.Reset()
    }

    Reset() {
        this.bar := []
        this.line := []
        this.cmd := []
        this.hold := false
        this.lastLearn := 0.0
        this.seen := 0
        this.seenT := 0.0
        this.frame := 1.0 / 60.0
        this.half := 0.12
    }

    Update(t, line, left, right) {
        hasBar := (left != "" && right != "")
        same := false
        if (IsObject(this.seen) && hasBar && this.seen.hasBar) {
            if (Max(Abs(line - this.seen.line), Abs(left - this.seen.left), Abs(right - this.seen.right)) < 0.0004)
                same := true
        }
        if (same && (t - this.seenT) < 0.09)
            return this._Decide(t, line)

        if (IsObject(this.seen) && !same && (t - this.seenT) < 0.12)
            this.frame += 0.15 * ((t - this.seenT) - this.frame)
        this.seen := { line: line, left: left, right: right, hasBar: hasBar }
        this.seenT := t

        if (this.line.Length > 0 && Abs(line - this.line[this.line.Length].x) > 0.12)
            this.line := []
        this.line.Push({ t: t, x: line })
        if (this.line.Length > 12)
            this.line.RemoveAt(1)

        if (!hasBar) {
            if (this.bar.Length = 0 || (t - this.bar[this.bar.Length].t) > 0.25)
                return this._Set(t, line > 0.5)
        } else {
            this.half := (right - left) / 2.0
            this.bar.Push({ t: t, x: (left + right) / 2.0 })
            if (this.bar.Length > 12)
                this.bar.RemoveAt(1)
            this._Learn(t, this.half)
        }
        return this._Decide(t, line)
    }

    _Decide(t, line) {
        if (this.bar.Length = 0)
            return this._Set(t, line > 0.5)

        half := this.half
        ref := this.seenT
        wide := this.WIN * this.frame

        barWin := []
        barCut := Max(0.055, wide)
        for p in this.bar {
            if ((ref - p.t) < barCut)
                barWin.Push(p)
        }
        lineWin := []
        lineCut := Max(0.075, wide)
        for p in this.line {
            if ((ref - p.t) < lineCut)
                lineWin.Push(p)
        }

        vb := BenzSlope(barWin)
        vl := Max(-2.5, Min(2.5, BenzSlope(lineWin)))
        line += vl * (t - ref)

        latency := this.latency + this.LAG * Max(0.0, this.frame - (1.0 / 60.0))

        ; Forward-integrate in-flight inputs already sent during latency.
        lastB := this.bar[this.bar.Length]
        now := lastB.t
        x := lastB.x
        endT := t + latency
        while (now < endT) {
            dt := Min(0.005, endT - now)
            vIn := this._CmdAt(now - latency)
            x += vb * dt
            vb += (vIn ? this.accel : -this.accel) * dt
            now += dt
        }

        target := line + vl * (latency + 0.03)
        off := this.HEDGE * half
        target += Max(-off, Min(off, 0.5 - target))

        lo := half + 0.004
        hi := 1.0 - half - 0.004
        if (lo < hi) {
            if (target < lo || target > hi)
                vl := 0.0
            target := Max(lo, Min(hi, target))
        } else {
            target := 0.5
            vl := 0.0
        }

        e := target - x
        v := Min(Sqrt(2.0 * this.BRAKE * this.accel * Abs(e)), 9.0 * Abs(e))
        want := this.FOLLOW * vl + (e > 0 ? v : -v)
        return this._Set(t, vb < want)
    }

    _Set(t, hold) {
        this.hold := hold ? true : false
        this.cmd.Push({ t: t, h: this.hold })
        if (this.cmd.Length > 40)
            this.cmd.RemoveAt(1)
        return this.hold
    }

    _CmdAt(t) {
        i := this.cmd.Length
        while (i >= 1) {
            if (this.cmd[i].t <= t)
                return this.cmd[i].h
            i -= 1
        }
        return false
    }

    _Learn(t, half) {
        w := []
        for p in this.bar {
            if ((t - p.t) < 0.15)
                w.Push(p)
        }
        if (w.Length < 5 || (t - this.lastLearn) < 0.05 || (w[w.Length].t - w[1].t) < 0.07)
            return
        for p in w {
            if ((p.x - half) < 0.02 || (p.x + half) > 0.98)
                return
        }
        a := w[1].t - this.latency - 0.02
        b := t - this.latency + 0.01
        usedCount := 0
        firstH := ""
        for c in this.cmd {
            if (c.t >= a && c.t <= b) {
                usedCount += 1
                if (firstH = "")
                    firstH := c.h
                else if (c.h != firstH)
                    return
            }
        }
        if (usedCount < 4)
            return

        m := w.Length // 2
        w1 := [], w2 := []
        for i, p in w {
            if (i <= m)
                w1.Push(p)
            else
                w2.Push(p)
        }
        dt := (w[w.Length].t + w[m + 1].t - w[m].t - w[1].t) / 2.0
        if (Abs(dt) < 1e-6)
            return
        acc := (BenzSlope(w2) - BenzSlope(w1)) / dt
        acc := firstH ? acc : -acc
        if (acc > 0.25 && acc < 8.0) {
            this.accel += 0.2 * (acc - this.accel)
            this.lastLearn := t
        }
    }
}

; ============================================================================
;  No-Memory Mode Settings Dialog (all Benz No-Mem options)
; ============================================================================
OpenNoMemSettingsDialog(*) {
    global NoMemSettingsGui, APPEARANCE

    if (IsObject(NoMemSettingsGui)) {
        try {
            NoMemSettingsGui.Show()
            return
        } catch {
            NoMemSettingsGui := 0
        }
    }

    pal := GetMaterialPalette(APPEARANCE)
    g := Gui("+AlwaysOnTop", "StockFisch | No-Memory Mode Settings")
    g.BackColor := "0x" pal.bg
    g.SetFont("s9", "Segoe UI")
    ApplyMaterialWindowChrome(g, pal)
    noMemFocusSink := InstallSafeFocusGuard(g)

    ; Card 1: Casting & Speed
    MaterialCard(g, 12, 10, 416, 152, "Casting & Speed", pal)
    autoCastSw := MaterialSwitch(g, 26, 36, GetNoMemPref("nomem_auto_cast", 1), pal.surface, pal)
    g.AddText("x68 y37 w110 h18 c" pal.text " +Background" pal.surface, "Auto Cast").SetFont("s9")

    speedSw := MaterialSwitch(g, 206, 36, GetNoMemPref("nomem_speed_mode", 0), pal.surface, pal)
    g.AddText("x248 y37 w160 h18 c" pal.text " +Background" pal.surface, "Speed Mode (Learn)").SetFont("s9")

    g.AddText("x26 y66 w92 h18 c" pal.subText " +Background" pal.surface, "Rod Hotbar Key").SetFont("s9")
    rodKeyEdit := AddMaterialEdit(g, 122, 63, 52, 21, GetNoMemPref("nomem_rod_key", ""), "", pal, pal.surface)
    g.AddText("x196 y66 w110 h18 c" pal.subText " +Background" pal.surface, "Cast Delay (ms)").SetFont("s9")
    castDelayEdit := AddMaterialEdit(g, 310, 63, 102, 21, GetNoMemPref("nomem_cast_delay_ms", 1200), "", pal, pal.surface)

    randCastSw := MaterialSwitch(g, 26, 94, GetNoMemPref("nomem_cast_random", 0), pal.surface, pal)
    g.AddText("x68 y95 w140 h18 c" pal.text " +Background" pal.surface, "Random Cast Power").SetFont("s9")
    g.AddText("x216 y95 w84 h18 c" pal.subText " +Background" pal.surface, "Perfect %").SetFont("s9")
    perfPctEdit := AddMaterialEdit(g, 310, 92, 102, 21, GetNoMemPref("nomem_cast_perfect", 40), "", pal, pal.surface)

    g.AddText("x26 y124 w118 h18 c" pal.subText " +Background" pal.surface, "Random Range (%)").SetFont("s9")
    minPctEdit := AddMaterialEdit(g, 152, 121, 70, 21, GetNoMemPref("nomem_cast_min", 45), "", pal, pal.surface)
    g.AddText("x228 y124 w22 h18 Center c" pal.subText " +Background" pal.surface, "to").SetFont("s9")
    maxPctEdit := AddMaterialEdit(g, 256, 121, 70, 21, GetNoMemPref("nomem_cast_max", 88), "", pal, pal.surface)

    ; Card 2: Shaking & Recovery
    MaterialCard(g, 12, 170, 416, 114, "Shaking & Recovery", pal)
    autoShakeSw := MaterialSwitch(g, 26, 196, GetNoMemPref("nomem_auto_shake", 1), pal.surface, pal)
    g.AddText("x68 y197 w100 h18 c" pal.text " +Background" pal.surface, "Auto Shake").SetFont("s9")

    shakeDdl := g.AddDDL("x176 y194 w236 h100", ["UI Nav (Enter)", "Pixel Click (Blue Ring)"])
    try ControlChooseString(GetNoMemPref("nomem_shake_mode", "UI Nav (Enter)"), shakeDdl)
    catch
        shakeDdl.Choose(1)

    g.AddText("x26 y228 w108 h18 c" pal.subText " +Background" pal.surface, "Bite Timeout (s)").SetFont("s9")
    biteEdit := AddMaterialEdit(g, 138, 225, 68, 21, GetNoMemPref("nomem_bite_timeout_sec", 30), "", pal, pal.surface)
    g.AddText("x222 y228 w110 h18 c" pal.subText " +Background" pal.surface, "Max Failed Casts").SetFont("s9")
    maxFailEdit := AddMaterialEdit(g, 336, 225, 76, 21, GetNoMemPref("nomem_max_failed_casts", 8), "", pal, pal.surface)
    g.AddText("x26 y254 w388 h24 c" pal.subText " +Background" pal.surface, "After catching once, hits anti-AFK backoff (30s/60s/120s) instead of stopping.").SetFont("s8")

    ; Card 3: Vision & Rods
    MaterialCard(g, 12, 292, 416, 126, "Pixel Vision & Rods", pal)
    scanSw := MaterialSwitch(g, 26, 317, GetNoMemPref("nomem_scan_overlay", 0), pal.surface, pal)
    g.AddText("x68 y318 w260 h18 c" pal.text " +Background" pal.surface, "Scan View Overlay (Live Debug Boxes)").SetFont("s9")

    g.AddText("x26 y350 w84 h18 c" pal.subText " +Background" pal.surface, "Rod Mode").SetFont("s9")
    rodModeDdl := g.AddDDL("x114 y347 w298 h120", ["Auto", "Black Fairy", "Falling Targets"])
    try ControlChooseString(GetNoMemPref("nomem_rod_mode", "Auto"), rodModeDdl)
    catch
        rodModeDdl.Choose(1)

    g.AddText("x26 y378 w388 h32 c" pal.subText " +Background" pal.surface, "Auto reads white, red, and colorful bars. Falling Targets tracks Pinion/Halibut/Santa drops. Leave Rod Hotbar Key blank to keep current rod.").SetFont("s8")

    saveBtn := button(g, "Save", 232, 428, {w: 92, h: 28, bg: pal.accent, textColor: pal.accentText, parentBg: pal.bg, fontSize: 9})
    resetBtn := button(g, "Reset Cal", 12, 428, {w: 100, h: 28, variant: "tonal", textColor: pal.text, parentBg: pal.bg, fontSize: 9})
    closeBtn := button(g, "Close", 332, 428, {w: 96, h: 28, variant: "tonal", textColor: pal.text, parentBg: pal.bg, fontSize: 9})

    SaveAll(*) {
        SetNoMemPref("nomem_auto_cast", autoCastSw.Value, false)
        SetNoMemPref("nomem_speed_mode", speedSw.Value, false)
        SetNoMemPref("nomem_rod_key", SubStr(Trim(rodKeyEdit.Value), 1, 1), false)
        SetNoMemPref("nomem_cast_delay_ms", Max(0, Min(10000, Integer(IsNumber(Trim(castDelayEdit.Value)) ? Trim(castDelayEdit.Value) : 1200))), false)
        SetNoMemPref("nomem_cast_random", randCastSw.Value, false)
        SetNoMemPref("nomem_cast_perfect", Max(0, Min(100, Integer(IsNumber(Trim(perfPctEdit.Value)) ? Trim(perfPctEdit.Value) : 40))), false)
        lo := Max(20, Min(95, Integer(IsNumber(Trim(minPctEdit.Value)) ? Trim(minPctEdit.Value) : 45)))
        hi := Max(lo, Min(98, Integer(IsNumber(Trim(maxPctEdit.Value)) ? Trim(maxPctEdit.Value) : 88)))
        SetNoMemPref("nomem_cast_min", lo, false)
        SetNoMemPref("nomem_cast_max", hi, false)
        SetNoMemPref("nomem_auto_shake", autoShakeSw.Value, false)
        SetNoMemPref("nomem_shake_mode", shakeDdl.Text, false)
        SetNoMemPref("nomem_bite_timeout_sec", Max(5, Min(120, Integer(IsNumber(Trim(biteEdit.Value)) ? Trim(biteEdit.Value) : 30))), false)
        SetNoMemPref("nomem_max_failed_casts", Max(1, Min(50, Integer(IsNumber(Trim(maxFailEdit.Value)) ? Trim(maxFailEdit.Value) : 8))), false)
        SetNoMemPref("nomem_scan_overlay", scanSw.Value, false)
        SetNoMemPref("nomem_rod_mode", rodModeDdl.Text, false)
        SaveSettingsFile()
        if (!scanSw.Value)
            HidePixelScanOverlay()
        saveBtn.ctrl.Value := "Saved!"
        SetTimer((*) => (IsObject(NoMemSettingsGui) ? (saveBtn.ctrl.Value := "Save") : 0), -1200)
    }

    saveBtn.OnEvent("Click", SaveAll)
    resetBtn.OnEvent("Click", (*) => (PixelVisionResetCalibration(), MsgBox("Pixel vision calibration reset.", "No-Memory Mode", "Iconi 0x40000")))
    closeBtn.OnEvent("Click", (*) => (g.Destroy(), NoMemSettingsGui := 0))
    g.OnEvent("Close", (*) => (g.Destroy(), NoMemSettingsGui := 0))

    ApplyMaterialControlThemes(g, pal)
    g.Show("w440 h468")
    ClearGuiInputFocus(g, noMemFocusSink, true)
    ApplyStreamproofToHwnd(g.Hwnd)
    NoMemSettingsGui := g
}
