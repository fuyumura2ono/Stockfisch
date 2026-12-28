; ============================================================================
;  StockFisch — No-Memory Pixel Vision Mode
;  SPDX-License-Identifier: AGPL-3.0-only
;
;  Zero OpenProcess / zero ReadProcessMemory screen-only fishing engine.
;  Reel bar geometry, color heuristics, and cast/progress bar detection adapted
;  from Benz-Fisch-Macro (https://github.com/benza505/Benz-Fisch-Macro),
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
    stripSeen: false,
    detectStreak: 0,
    castMeterX: -1,
    castMeterFound: false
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
        ; Immediately drop any open Roblox process handle so zero handle stays open.
        try ResetRobloxAttachmentState()
        PixelVisionResetCalibration()
    }
    try UpdateRobloxUiState()
}

PixelVisionResetCatch() {
    global g_PixelVision
    g_PixelVision.cyOffset := 0.0
    g_PixelVision.barWidthPx := 0.0
    g_PixelVision.lastLeftPx := -1.0
    g_PixelVision.lastFishPx := -1.0
    g_PixelVision.stripSeen := false
    g_PixelVision.detectStreak := 0
}

PixelVisionResetCalibration() {
    global g_PixelVision
    PixelVisionResetCatch()
    g_PixelVision.lastW := 0
    g_PixelVision.lastH := 0
    g_PixelVision.cy := 0.0
    g_PixelVision.castMeterX := -1
    g_PixelVision.castMeterFound := false
}

CleanupPixelVisionGdi() {
    global g_PixelVision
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
; Returns pointer to raw BGRA pixels (stride = w * 4) or 0 on failure.
PixelCaptureBox(sx, sy, w, h) {
    global g_PixelVision
    if (w <= 0 || h <= 0)
        return 0

    if (!g_PixelVision.hdcMem || g_PixelVision.capW != w || g_PixelVision.capH != h) {
        CleanupPixelVisionGdi()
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

    if (cw = 2560 && ch = 1377) {
        g_PixelVision.scale := 1.0
        g_PixelVision.cy := 1181.0
    } else if (cw = 1920 && ch = 1080) {
        g_PixelVision.scale := 0.75
        g_PixelVision.cy := 924.5
    } else if (cw = 1920 && ch = 1017) {
        g_PixelVision.scale := 0.75
        g_PixelVision.cy := 869.0
    } else {
        g_PixelVision.scale := Min(cw / REF_W, ch / REF_H)
        g_PixelVision.cy := 0.8565 * ch
    }
}

; Reads the Fisch reel bar directly from screen pixels.
; Returns { fishPos, barPos, barWidth, progress, sure, stripOk } or 0 when absent.
PixelReadReel(hwnd := 0) {
    global g_PixelVision
    static TRACK_W := 1036.0
    static STRIP_H := 150.0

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

    pBits := PixelCaptureBox(rect.x + bx, rect.y + by, bw, bh)
    if (!pBits)
        return 0

    yMid := Round(cy - by)
    if (yMid < 10 || yMid >= bh - 10)
        yMid := bh // 2

    stripOk := PixelCheckReelStripEdges(pBits, bw, bh, yMid, s, g_PixelVision.stripSeen)
    if (stripOk)
        g_PixelVision.stripSeen := true

    stepX := Max(1, Round(2.0 * s))
    fishPx := PixelFindFishMarker(pBits, bw, bh, yMid, s, stepX, stripOk)
    if (fishPx < 0)
        return 0

    barRes := PixelFindWhiteBar(pBits, bw, bh, yMid, s, stepX, fishPx)
    isWhite := IsObject(barRes)
    if (!isWhite)
        barRes := PixelFindRedBar(pBits, bw, bh, yMid, s, stepX, fishPx)
    if (!IsObject(barRes) && stripOk)
        barRes := PixelFindLipBar(pBits, bw, bh, yMid, s, stepX, fishPx)

    if (!IsObject(barRes))
        return 0

    if (!stripOk && !isWhite && !g_PixelVision.stripSeen)
        return 0

    barLeft := barRes.left
    barRight := barRes.right
    barW := barRight - barLeft
    if (barW < 0.03 * bw || barW > 0.90 * bw)
        return 0

    g_PixelVision.lastFishPx := fishPx
    g_PixelVision.lastLeftPx := barLeft
    if (isWhite && barLeft > 4 && barRight < bw - 4)
        g_PixelVision.barWidthPx := (g_PixelVision.barWidthPx > 0) ? (g_PixelVision.barWidthPx * 0.75 + barW * 0.25) : barW
    else if (g_PixelVision.barWidthPx <= 0)
        g_PixelVision.barWidthPx := barW

    if (isWhite && barRes.HasOwnProp("cyShift") && Abs(barRes.cyShift) <= 14.0 * s)
        g_PixelVision.cyOffset := Max(-18.0 * s, Min(18.0 * s, g_PixelVision.cyOffset + barRes.cyShift * 0.35))

    prog := PixelReadProgressBar(pBits, bw, bh, s)
    sure := isWhite && (fishPx > barLeft && fishPx < barRight) && (stripOk || g_PixelVision.stripSeen)

    return {
        fishPos: Max(0.0, Min(1.0, fishPx / bw)),
        barPos: Max(0.0, Min(1.0, (barLeft + barRight) / (2.0 * bw))),
        barWidth: Max(0.04, Min(0.88, barW / bw)),
        progress: prog,
        sure: sure,
        stripOk: stripOk
    }
}

; Top and bottom edges of the dark reel track span almost the whole width (Benz _strip).
PixelCheckReelStripEdges(pBits, bw, bh, yMid, s, alreadySeen) {
    stride := bw * 4
    colStep := Max(2, bw // 96)
    thresh := alreadySeen ? 0.70 : 0.80

    for _, d in [0, -2, 2, -4, 4] {
        yInTop  := yMid + Round((d - 19) * s)
        yOutTop := yMid + Round((d - 30) * s)
        yInBot  := yMid + Round((d + 19) * s)
        yOutBot := yMid + Round((d + 30) * s)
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
            return true
    }
    return false
}

; Finds the vertical fish marker (standard BGR 91,74,66 or protruding contrast fallback).
PixelFindFishMarker(pBits, bw, bh, yMid, s, stepX, stripOk) {
    global g_PixelVision
    stride := bw * 4

    ; 11 sample rows spanning [-32s .. +32s] (tall vertical marker, resists slashes).
    rowOffsets := []
    for _, r in [-32, -26, -20, -14, -7, 0, 7, 14, 20, 26, 32] {
        yy := yMid + Round(r * s)
        if (yy >= 0 && yy < bh)
            rowOffsets.Push(yy * stride)
    }
    nRows := rowOffsets.Length
    if (nRows < 7)
        return -1.0

    minRun := Max(2.0, 3.0 * s)
    maxRun := Max(8.0, 22.0 * s)
    strictHit := []
    looseHit := []
    xs := []

    x := 0
    while (x < bw) {
        xo := x * 4
        cnt := 0
        topCnt := 0
        botCnt := 0
        idx := 1
        while (idx <= nRows) {
            addr := pBits + rowOffsets[idx] + xo
            b := NumGet(addr, 0, "UChar")
            g := NumGet(addr, 1, "UChar")
            r := NumGet(addr, 2, "UChar")
            if (Abs(b - 91) < 26 && Abs(g - 74) < 26 && Abs(r - 66) < 26) {
                cnt += 1
                if (idx <= 3)
                    topCnt += 1
                else if (idx > nRows - 3)
                    botCnt += 1
            }
            idx += 1
        }
        xs.Push(x)
        strictHit.Push((cnt / nRows) >= 0.78)
        looseHit.Push((topCnt >= 2 && botCnt >= 2 && (cnt / nRows) >= 0.45))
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

    if (bestCenter >= 0) {
        if (!PixelFishStandsOut(pBits, bw, bh, yMid, s, Round(bestCenter)))
            bestCenter := -1.0
    }
    if (bestCenter >= 0)
        return bestCenter

    ; Fallback for custom-colored fish markers when the dark reel track is confirmed.
    if (!stripOk)
        return -1.0

    yTop := yMid - Round(33 * s)
    yBot := yMid + Round(33 * s)
    if (yTop < 0 || yBot >= bh)
        return -1.0
    dOff := Max(4, Round(12 * s))
    oTop := yTop * stride
    oBot := yBot * stride
    bestScore := 18.0
    bestX := -1.0
    x := dOff
    while (x < bw - dOff) {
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

; Tier 1: White player bar (standard + most rods when fish is inside bar).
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
            if (mn > 206 && (Max(b, g, r) - mn) < 26)
                wCnt += 1
        }
        xs.Push(x)
        flags.Push((wCnt / nRows) >= 0.6)
        x += stepX
    }

    ; Bridge over the fish marker gap if white exists on both sides.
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

    best := PixelFindLongestMergedRun(xs, flags, stepX, Round(20 * s), Round(0.03 * bw))
    if (!IsObject(best))
        return 0

    ; Verify bar height (rejects snow or thin HUD lines).
    cx := Round((best.left + best.right) / 2.0)
    if (Abs(cx - fishPx) < 12 * s)
        cx := (best.right - fishPx > fishPx - best.left) ? Round(best.right - 6 * s) : Round(best.left + 6 * s)
    cx := Max(0, Min(bw - 1, cx))
    firstY := -1, lastY := -1, wRows := 0
    y := 0
    while (y < bh) {
        addr := pBits + y * stride + cx * 4
        b := NumGet(addr, 0, "UChar"), g := NumGet(addr, 1, "UChar"), r := NumGet(addr, 2, "UChar")
        mn := Min(b, g, r)
        if (mn > 206 && (Max(b, g, r) - mn) < 26) {
            if (firstY < 0)
                firstY := y
            lastY := y
            wRows += 1
        }
        y += 1
    }
    hSpan := (firstY >= 0) ? (lastY - firstY + 1) : 0
    if (hSpan < 34 * s || hSpan > 70 * s || wRows < 28 * s)
        return 0

    ; Restore remembered width if the fish marker covers an edge of the bar.
    w := best.right - best.left
    if (g_PixelVision.barWidthPx > 0 && Abs(w - g_PixelVision.barWidthPx) < 16 * s) {
        if (Abs(fishPx - best.right) < 16 * s)
            best.right := Min(bw, best.left + g_PixelVision.barWidthPx)
        else if (Abs(fishPx - best.left) < 16 * s)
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
            if (r > 45 && r < 160 && (r - Max(b, g)) > 11)
                rCnt += 1
        }
        xs.Push(x)
        flags.Push((rCnt / nRows) >= 0.55)
        x += stepX
    }

    best := PixelFindLongestMergedRun(xs, flags, stepX, Round(36 * s), Round(0.06 * bw))
    if (!IsObject(best))
        return 0
    w := best.right - best.left
    if (w > 0.85 * bw)
        return 0
    if (g_PixelVision.barWidthPx > 0 && Abs(w - g_PixelVision.barWidthPx) > 0.12 * bw)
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
    ; Kadane max-sum subarray on (score - thresh)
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
PixelReadProgressBar(pBits, bw, bh, s) {
    if (bh < Round(140 * s))
        return ""
    yRow := bh - Max(1, Round(1.5 * s))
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

    ; Find split edge maximizing white on left and non-white on right.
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
; Returns 0..100 or "" if not visible yet.
PixelReadCastPower(hwnd := 0) {
    global g_PixelVision
    rect := GetNoMemRobloxClientRect(hwnd)
    if (!rect)
        return ""

    f := rect.h / 1377.0
    boxX := Max(0, Round(rect.w / 2.0 - 220 * f))
    boxY := Max(0, Round(rect.h * 0.22))
    boxW := Min(rect.w - boxX, Round(620 * f))
    boxH := Min(rect.h - boxY, Round(rect.h * 0.56))
    if (boxW < 60 || boxH < 80)
        return ""

    ; Narrow horizontal strip once we know where the cast meter lives.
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
        return res.pct
    }
    return ""
}

; Finds green top cap of the cast bar and measures upward white fill height inside its dark borders.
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
                ; Confirm horizontal green cap width ~5..26 px and dark frame edges below.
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
                    ; Check dark vertical frame border just left & right below the cap.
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

    ; Measure white fill inside the column from bottom of meter up to cap.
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
    return { cx: bestCapX, pct: pct }
}

; ============================================================================
;  No-Memory Fishing Loop (replaces memory phases when No-Mem toggle is ON)
; ============================================================================
UpdateNoMemTick() {
    global Macro

    if (Macro.phase = "OFF" || Macro.phase = "CAGES")
        return

    if (!GetNoMemRobloxHwnd()) {
        ReleaseAllFishingMouse(true)
        UpdateMacroStatus("NO-MEM: WAITING FOR ROBLOX", "---", "---")
        return
    }

    switch Macro.phase {
        case "CASTING":
            UpdateNoMemCastingPhase()
        case "CASTED":
            UpdateCastedPhase()
        case "SHAKE":
            UpdateNoMemShakePhase()
        case "FISHING":
            UpdateNoMemFishingPhase()
        case "DONE":
            if (Macro.cycleEnabled)
                StartMacroCycle()
            else
                StopMacroCycle("OFF")
    }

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

UpdateNoMemCastingPhase() {
    global Macro, MAIN, g_PixelVision
    static FALLBACK_CAST_HOLD_MS := 680

    Macro.progressPercent := ""

    if (IsPassiveModeEnabled()) {
        Macro.powerPercent := ""
        if (DetectNoMemReelStart())
            EnterNoMemFishingPhase()
        return
    }

    cycleStartDelayMs := GetCycleStartDelayMs()
    if (cycleStartDelayMs > 0 && (A_TickCount - Macro.castStartedAt) < cycleStartDelayMs)
        return

    HoldMouse()
    if (!Macro.castStartedAt) {
        Macro.castStartedAt := A_TickCount
        Macro.castBarSeen := false
    }

    elapsed := A_TickCount - Macro.castStartedAt
    pct := PixelReadCastPower()
    if (pct != "") {
        Macro.castBarSeen := true
        Macro.powerPercent := Format("{:.1f}", pct)
        if (pct >= Macro.castThreshold) {
            ReleaseMouse(true)
            Macro.castReleasedAt := A_TickCount
            Macro.phase := "CASTED"
            return
        }
    } else {
        Macro.powerPercent := "---"
    }

    ; Safe timed release if cast meter is occluded by snow/effects or camera angle.
    if (!Macro.castBarSeen && elapsed >= FALLBACK_CAST_HOLD_MS) {
        ReleaseMouse(true)
        Macro.castReleasedAt := A_TickCount
        Macro.phase := "CASTED"
        return
    }

    if (elapsed >= Macro.castWaitTimeoutMs) {
        Macro.castTimeoutCount += 1
        ReleaseMouse(true)
        MAIN["cast_on_timeout"] ? StartMacroCycle() : StopMacroCycle("OFF")
    }
}

DetectNoMemReelStart() {
    global g_PixelVision
    r := PixelReadReel()
    if (IsObject(r) && (r.sure || r.stripOk)) {
        g_PixelVision.detectStreak += 1
        if (g_PixelVision.detectStreak >= 2)
            return true
    } else {
        g_PixelVision.detectStreak := 0
    }
    return false
}

EnterNoMemFishingPhase() {
    global Macro, Controller
    Macro.lastShakedAt := 0
    Macro.fishingStartedAt := A_TickCount
    Macro.fishingLostAt := 0
    Macro.completionStreak := 0
    Macro.completionReached := false
    Macro.outcomeResolved := false
    Controller.Reset()
    Macro.phase := "FISHING"
}

UpdateNoMemShakePhase() {
    global Macro

    Macro.powerPercent := ""
    Macro.progressPercent := ""
    ReleaseMouse(true)

    if (DetectNoMemReelStart()) {
        EnterNoMemFishingPhase()
        return
    }

    if (!Macro.lastShakedAt || (A_TickCount - Macro.lastShakedAt) >= Macro.shakingIntervalMs) {
        SendInput("{Enter}")
        Macro.lastShakedAt := A_TickCount
    }

    if (Macro.castReleasedAt && (A_TickCount - Macro.castReleasedAt) >= Macro.castWaitTimeoutMs)
        StartMacroCycle()
}

UpdateNoMemFishingPhase() {
    global Macro, Controller, MAIN
    static COMPLETION_SETTLE_MS := 250
    static COMPLETION_CONFIRM_TICKS := 3

    Macro.powerPercent := ""
    if (!Macro.fishingStartedAt)
        Macro.fishingStartedAt := A_TickCount

    r := PixelReadReel()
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

        if (IsPhysicsControllerEnabled()) {
            ApplyPhysicsBrakingControl(Controller, r.fishPos, r.barPos, r.barWidth, false)
        } else {
            motion := ComputeScaledControllerMotion(Controller, r.barPos, r.fishPos, r.fishPos)
            ap := BuildManualControlParams()
            ap.barWidth := r.barWidth
            UpdateLiveBarAccel(Controller, r.barPos, motion.barAccel, motion.dtScale, r.barWidth)
            ApplyFishingPwmControl(Controller, r.fishPos - r.barPos, motion.fishVel, motion.barVel, r.barPos, ap, motion.brakeBarVel)
        }
        return
    }

    ReleaseMouse()
    Controller.Reset()

    if (!Macro.fishingLostAt)
        Macro.fishingLostAt := A_TickCount

    if ((A_TickCount - Macro.fishingLostAt) >= Macro.fishingEndGraceMs) {
        ; If progress wasn't readable on a styled bar, count long successful reels (>3s) as caught unless progress was low.
        if (!Macro.completionReached && Macro.progressPercent != "" && (Macro.progressPercent + 0.0) >= 85.0)
            Macro.completionReached := true
        ResolveFishingOutcome()
        PixelVisionResetCatch()
        StopMacroCycle("DONE")
    }
}
