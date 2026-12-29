; ============================================================================
;  OpenMacro XTernal
;  SPDX-License-Identifier: AGPL-3.0-only
;  SPDX-FileCopyrightText: (c) 2026 OpenMacro XTernal (@anorexc)
;
;  Copyright (c) 2026 (@anorexc).
;  Licensed under the GNU Affero General Public License, version 3.0 ONLY.
;  Full terms: see the LICENSE file in the project root, or
;  https://www.gnu.org/licenses/agpl-3.0.txt
;
;  IF NO LICENSE FILE ACCOMPANIES THIS SOURCE, IT WAS REMOVED IN VIOLATION OF
;  THE LICENSE. Its absence does NOT place this code in the public domain and
;  does NOT waive any rights. This file remains copyrighted and AGPL-licensed.
; ============================================================================
#Requires AutoHotkey v2.0

NormalizeHexColor(hex, fallback := "0F1115") {
    clean := StrUpper(RegExReplace(Trim(hex), "^(0x|#)", ""))
    return RegExMatch(clean, "^[0-9A-F]{6}$") ? clean : StrUpper(fallback)
}

HexToRgb(hex) {
    clean := NormalizeHexColor(hex)
    return {
        r: Integer("0x" SubStr(clean, 1, 2)),
        g: Integer("0x" SubStr(clean, 3, 2)),
        b: Integer("0x" SubStr(clean, 5, 2))
    }
}

RgbToHex(r, g, b) {
    cr := Max(0, Min(255, Round(r)))
    cg := Max(0, Min(255, Round(g)))
    cb := Max(0, Min(255, Round(b)))
    return Format("{:02X}{:02X}{:02X}", cr, cg, cb)
}

MixHex(hexA, hexB, weightB := 0.5) {
    t := Max(0.0, Min(1.0, weightB + 0.0))
    a := HexToRgb(hexA)
    b := HexToRgb(hexB)
    return RgbToHex(
        a.r + (b.r - a.r) * t,
        a.g + (b.g - a.g) * t,
        a.b + (b.b - a.b) * t
    )
}

HexLuminance(hex) {
    c := HexToRgb(hex)
    return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) / 255.0
}

GetContrastTextHex(bgHex) {
    static DARK_LUM_THRESHOLD := 0.57
    return (HexLuminance(bgHex) > DARK_LUM_THRESHOLD) ? "0F1115" : "FFFFFF"
}

HexToColorRef(hex) {
    c := HexToRgb(hex)
    return (c.b << 16) | (c.g << 8) | c.r
}

HexToArgb(hex, alpha := 255) {
    c := HexToRgb(hex)
    a := Max(0, Min(255, Round(alpha)))
    return (a << 24) | (c.r << 16) | (c.g << 8) | c.b
}

GetMaterialPalette(cfg := "") {
    global APPEARANCE
    static DEFAULT_RADIUS := 12
    static ELEVATED_DARK_TINT := 0.068
    static ELEVATED_LIGHT_TINT := 0.055
    static OUTLINED_TINT := 0.028
    static TONAL_WEIGHT := 0.24
    static NAV_WEIGHT := 0.085
    static SUBTEXT_DIM := 0.68

    src := IsObject(cfg) ? cfg : APPEARANCE
    bg := NormalizeHexColor(src.Has("bg_color") ? src["bg_color"] : "0F1115")
    accent := NormalizeHexColor(src.Has("accent_color") ? src["accent_color"] : "5AA9FF")
    text := NormalizeHexColor(src.Has("text_color") ? src["text_color"] : "F5F7FA")
    border := NormalizeHexColor(src.Has("border_color") ? src["border_color"] : "2A2F3A")
    radius := src.Has("ui_radius") ? Max(0, Min(16, src["ui_radius"] + 0)) : DEFAULT_RADIUS
    cardStyle := src.Has("card_style") ? Trim(src["card_style"]) : "Elevated"
    backdrop := src.Has("backdrop_style") ? Trim(src["backdrop_style"]) : "Accent Glow"
    isDark := (HexLuminance(bg) < 0.5)

    if (backdrop = "Accent Glow")
        bg := MixHex(bg, accent, isDark ? 0.035 : 0.025)

    if (cardStyle = "Flat") {
        surface := bg
        surfaceBot := bg
        outline := MixHex(bg, border, 0.45)
    } else if (cardStyle = "Outlined") {
        surface := MixHex(bg, text, OUTLINED_TINT)
        surfaceBot := surface
        outline := border
    } else {
        surface := MixHex(bg, text, isDark ? ELEVATED_DARK_TINT : ELEVATED_LIGHT_TINT)
        surfaceBot := MixHex(surface, bg, 0.22)
        outline := MixHex(bg, border, 0.55)
    }

    return {
        bg: bg,
        surface: surface,
        surfaceBot: surfaceBot,
        surfaceAlt: MixHex(bg, text, NAV_WEIGHT),
        inputBg: MixHex(surface, bg, isDark ? 0.45 : 0.20),
        tonal: MixHex(bg, accent, TONAL_WEIGHT),
        accent: accent,
        accentDark: MixHex(accent, "000000", 0.16),
        accentLight: MixHex(accent, "FFFFFF", 0.14),
        accentText: GetContrastTextHex(accent),
        text: text,
        subText: DimHex(text, SUBTEXT_DIM),
        border: border,
        outline: outline,
        radius: radius,
        cardStyle: cardStyle,
        backdrop: backdrop,
        isDark: isDark
    }
}

ApplyMaterialWindowChrome(guiObj, pal := "") {
    global APPEARANCE
    static DWMWA_USE_IMMERSIVE_DARK_MODE := 20
    static DWMWA_WINDOW_CORNER_PREFERENCE := 33
    static DWMWA_BORDER_COLOR := 34
    static DWMWA_CAPTION_COLOR := 35
    static DWMWA_TEXT_COLOR := 36
    static DWMWCP_ROUND := 2

    if (!IsObject(pal))
        pal := GetMaterialPalette(APPEARANCE)

    hwnd := guiObj.Hwnd
    isGlow := (pal.backdrop = "Accent Glow")
    capHex := isGlow ? MixHex(pal.bg, pal.accent, 0.08) : pal.bg
    borderHex := isGlow ? MixHex(pal.outline, pal.accent, 0.45) : pal.outline

    _SetDwmAttrInt(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE, pal.isDark ? 1 : 0)
    _SetDwmAttrInt(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE, DWMWCP_ROUND)
    _SetDwmAttrInt(hwnd, DWMWA_CAPTION_COLOR, HexToColorRef(capHex))
    _SetDwmAttrInt(hwnd, DWMWA_TEXT_COLOR, HexToColorRef(pal.text))
    _SetDwmAttrInt(hwnd, DWMWA_BORDER_COLOR, HexToColorRef(borderHex))
}

ApplyGuiOpacity(guiObj, opacityPct, pal := "") {
    static MIN_PCT := 70
    static MAX_PCT := 100
    static FROST_PCT := 94

    pct := Max(MIN_PCT, Min(MAX_PCT, Round(opacityPct + 0)))
    if (IsObject(pal) && pal.backdrop = "Soft Frosted (94%)" && pct = MAX_PCT)
        pct := FROST_PCT
    alpha := (pct >= MAX_PCT) ? "Off" : Round((pct / 100.0) * 255)
    try WinSetTransparent(alpha, "ahk_id " guiObj.Hwnd)
}

_SetDwmAttrInt(hwnd, attr, val) {
    buf := Buffer(4, 0)
    NumPut("Int", val, buf, 0)
    try DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "UInt", attr, "Ptr", buf.Ptr, "UInt", 4)
}

ApplyMaterialControlThemes(guiObj, pal := "") {
    static WM_CTLCOLOREDIT := 0x0133
    static WM_CTLCOLORSTATIC := 0x0138
    static styledEdits := Map()
    static brushes := Map()
    static hooked := false

    if (!IsObject(pal))
        pal := GetMaterialPalette()

    if (!brushes.Has(pal.inputBg))
        brushes[pal.inputBg] := DllCall("gdi32\CreateSolidBrush", "UInt", HexToColorRef(pal.inputBg), "Ptr")
    bgBrush := brushes[pal.inputBg]
    textRef := HexToColorRef(pal.text)
    bgRef := HexToColorRef(pal.inputBg)

    for ctrl in guiObj {
        if (ctrl is Gui.Edit) {
            ctrl.SetFont("c" pal.text)
            styledEdits[ctrl.Hwnd] := { brush: bgBrush, textRef: textRef, bgRef: bgRef }
            try DllCall("uxtheme\SetWindowTheme", "Ptr", ctrl.Hwnd, "WStr", pal.isDark ? "DarkMode_Explorer" : "Explorer", "Ptr", 0)
        } else if (ctrl is Gui.DDL) {
            try DllCall("uxtheme\SetWindowTheme", "Ptr", ctrl.Hwnd, "WStr", pal.isDark ? "DarkMode_CFD" : "Explorer", "Ptr", 0)
        }
    }

    if (!hooked) {
        hooked := true
        cb := (wParam, lParam, msg, *) => _HandleStyledEditColor(styledEdits, wParam, lParam)
        OnMessage(WM_CTLCOLOREDIT, cb)
        OnMessage(WM_CTLCOLORSTATIC, cb)
    }
}

_HandleStyledEditColor(styledEdits, hdc, hwndCtrl) {
    if (!styledEdits.Has(hwndCtrl))
        return
    entry := styledEdits[hwndCtrl]
    DllCall("gdi32\SetTextColor", "Ptr", hdc, "UInt", entry.textRef)
    DllCall("gdi32\SetBkColor", "Ptr", hdc, "UInt", entry.bgRef)
    return entry.brush
}

RegisterHoverTarget(hwnd, onEnter, onLeave) {
    static WM_MOUSEMOVE := 0x0200
    static WM_MOUSELEAVE := 0x02A3
    static targets := Map()
    static state := { activeHwnd: 0 }
    static hooked := false

    targets[hwnd] := { onEnter: onEnter, onLeave: onLeave }
    if (!hooked) {
        hooked := true
        OnMessage(WM_MOUSEMOVE, (wParam, lParam, msg, msgHwnd) => _OnHoverMouseMove(targets, state, msgHwnd))
        OnMessage(WM_MOUSELEAVE, (wParam, lParam, msg, msgHwnd) => _OnHoverMouseLeave(targets, state))
    }
}

_OnHoverMouseMove(targets, state, msgHwnd) {
    static TME_LEAVE := 0x00000002
    static TME_SIZE := (A_PtrSize = 8) ? 24 : 16

    if (state.activeHwnd = msgHwnd)
        return

    if (state.activeHwnd && targets.Has(state.activeHwnd)) {
        prevHwnd := state.activeHwnd
        state.activeHwnd := 0
        targets[prevHwnd].onLeave()
    }

    if (!targets.Has(msgHwnd))
        return

    state.activeHwnd := msgHwnd
    tme := Buffer(TME_SIZE, 0)
    NumPut("UInt", TME_SIZE, tme, 0)
    NumPut("UInt", TME_LEAVE, tme, 4)
    NumPut("Ptr", msgHwnd, tme, 8)
    DllCall("user32\TrackMouseEvent", "Ptr", tme.Ptr)
    targets[msgHwnd].onEnter()
}

_OnHoverMouseLeave(targets, state) {
    if (!state.activeHwnd)
        return
    prevHwnd := state.activeHwnd
    state.activeHwnd := 0
    if (targets.Has(prevHwnd))
        targets[prevHwnd].onLeave()
}

PickHexColorDialog(ownerHwnd, initialHex) {
    static CC_RGBINIT := 0x00000001
    static CC_FULLOPEN := 0x00000002
    static CC_ANYCOLOR := 0x00000100
    static CUSTOM_COLOR_BYTES := 64
    static STRUCT_SIZE := (A_PtrSize = 8) ? 72 : 36
    static custColors := Buffer(CUSTOM_COLOR_BYTES, 0)

    cc := Buffer(STRUCT_SIZE, 0)
    NumPut("UInt", STRUCT_SIZE, cc, 0)
    NumPut("Ptr", ownerHwnd, cc, A_PtrSize = 8 ? 8 : 4)
    NumPut("UInt", HexToColorRef(initialHex), cc, A_PtrSize = 8 ? 24 : 12)
    NumPut("Ptr", custColors.Ptr, cc, A_PtrSize = 8 ? 32 : 16)
    NumPut("UInt", CC_RGBINIT | CC_FULLOPEN | CC_ANYCOLOR, cc, A_PtrSize = 8 ? 40 : 20)

    if (!DllCall("comdlg32\ChooseColorW", "Ptr", cc.Ptr, "Int"))
        return ""

    chosen := NumGet(cc, A_PtrSize = 8 ? 24 : 12, "UInt")
    return RgbToHex(chosen & 0xFF, (chosen >> 8) & 0xFF, (chosen >> 16) & 0xFF)
}

EnsureGdipToken() {
    static tok := 0
    static exitHooked := false

    if (tok)
        return tok

    DllCall("LoadLibrary", "Str", "gdiplus", "Ptr")
    si := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
    NumPut("UInt", 1, si, 0)
    DllCall("gdiplus\GdiplusStartup", "Ptr*", &tok, "Ptr", si, "Ptr", 0)
    if (tok && !exitHooked) {
        exitHooked := true
        OnExit(_ShutdownGdipToken)
    }
    return tok
}

_ShutdownGdipToken(*) {
    tok := EnsureGdipToken()
    if (tok)
        DllCall("gdiplus\GdiplusShutdown", "Ptr", tok)
}

CreateRoundedRectHBitmap(w, h, radius, fillHex, strokeHex := "", strokePx := 1.0, parentBgHex := "") {
    return CreateGradientRectHBitmap(w, h, radius, fillHex, fillHex, strokeHex, strokePx, parentBgHex, 0, false)
}

CreateGradientRectHBitmap(w, h, radius, topHex, botHex, strokeHex := "", strokePx := 1.0, parentBgHex := "", shadowPx := 0, sheen := false, horizontal := false) {
    static GDIP_PIXELFORMAT_ARGB := 0x26200A
    static GDIP_SMOOTHING_AA := 4
    static GDIP_PIXELOFFSET_HQ := 2

    EnsureGdipToken()
    dpi := A_ScreenDPI / 96.0
    pw := Max(2, Round(w * dpi))
    ph := Max(2, Round(h * dpi))
    sh := Max(0.0, shadowPx * dpi)
    sp := (strokeHex != "") ? Max(1.0, strokePx * dpi) : 0.0

    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", pw, "Int", ph, "Int", 0, "Int", GDIP_PIXELFORMAT_ARGB, "Ptr", 0, "Ptr*", &bmp := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &gfx := 0)
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", gfx, "Int", GDIP_SMOOTHING_AA)
    DllCall("gdiplus\GdipSetPixelOffsetMode", "Ptr", gfx, "Int", GDIP_PIXELOFFSET_HQ)

    if (parentBgHex != "")
        DllCall("gdiplus\GdipGraphicsClear", "Ptr", gfx, "UInt", HexToArgb(parentBgHex, 255))

    ix := (sh > 0) ? (1.0 * dpi) : (sp > 0 ? sp / 2.0 : 0.5)
    iy := sp > 0 ? (sp / 2.0) : 0.5
    rw := pw - ix * 2 - 0.5
    rh := ph - iy - (sh > 0 ? sh : iy) - 0.5
    r := Max(0.0, Min(Min(rw, rh) / 2.0 - 0.5, radius * dpi))

    if (sh > 0) {
        _GdipFillRoundedArgb(gfx, ix + 0.5 * dpi, iy + sh, rw, rh, r, 0x36000000)
        _GdipFillRoundedArgb(gfx, ix + 0.3 * dpi, iy + sh * 0.5, rw, rh, r, 0x22000000)
    }

    _GdipFillGradStrokeRounded(gfx, ix, iy, rw, rh, r, topHex, botHex, strokeHex, sp, sheen, horizontal)
    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", bmp, "Ptr*", &hbm := 0, "UInt", 0)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gfx)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
    return hbm
}

_GdipBuildRoundedPath(x, y, w, h, r) {
    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &path := 0)
    if (r <= 0.5) {
        DllCall("gdiplus\GdipAddPathRectangle", "Ptr", path, "Float", x, "Float", y, "Float", w, "Float", h)
    } else {
        d := r * 2.0
        DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x, "Float", y, "Float", d, "Float", d, "Float", 180.0, "Float", 90.0)
        DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x + w - d, "Float", y, "Float", d, "Float", d, "Float", 270.0, "Float", 90.0)
        DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x + w - d, "Float", y + h - d, "Float", d, "Float", d, "Float", 0.0, "Float", 90.0)
        DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x, "Float", y + h - d, "Float", d, "Float", d, "Float", 90.0, "Float", 90.0)
        DllCall("gdiplus\GdipClosePathFigure", "Ptr", path)
    }
    return path
}

_GdipFillRoundedArgb(gfx, x, y, w, h, r, argb) {
    path := _GdipBuildRoundedPath(x, y, w, h, r)
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", argb, "Ptr*", &brush := 0)
    DllCall("gdiplus\GdipFillPath", "Ptr", gfx, "Ptr", brush, "Ptr", path)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)
    DllCall("gdiplus\GdipDeletePath", "Ptr", path)
}

_GdipFillGradStrokeRounded(gfx, x, y, w, h, r, topHex, botHex, strokeHex, strokePx, sheen := false, horizontal := false) {
    path := _GdipBuildRoundedPath(x, y, w, h, r)
    if (StrUpper(topHex) = StrUpper(botHex)) {
        DllCall("gdiplus\GdipCreateSolidFill", "UInt", HexToArgb(topHex, 255), "Ptr*", &brush := 0)
    } else {
        rect := Buffer(16, 0)
        NumPut("Float", x, rect, 0), NumPut("Float", y, rect, 4)
        NumPut("Float", Max(1.0, w), rect, 8), NumPut("Float", Max(1.0, h), rect, 12)
        DllCall("gdiplus\GdipCreateLineBrushFromRect", "Ptr", rect.Ptr, "UInt", HexToArgb(topHex, 255), "UInt", HexToArgb(botHex, 255), "Int", horizontal ? 0 : 1, "Int", 3, "Ptr*", &brush := 0)
    }
    DllCall("gdiplus\GdipFillPath", "Ptr", gfx, "Ptr", brush, "Ptr", path)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)

    if (sheen && w > 8 && h > 4) {
        DllCall("gdiplus\GdipCreatePen1", "UInt", 0x26FFFFFF, "Float", 1.0, "Int", 2, "Ptr*", &sPen := 0)
        DllCall("gdiplus\GdipDrawLine", "Ptr", gfx, "Ptr", sPen, "Float", x + r * 0.65, "Float", y + 1.0, "Float", x + w - r * 0.65, "Float", y + 1.0)
        DllCall("gdiplus\GdipDeletePen", "Ptr", sPen)
    }

    if (strokeHex != "" && strokePx > 0) {
        DllCall("gdiplus\GdipCreatePen1", "UInt", HexToArgb(strokeHex, 255), "Float", strokePx, "Int", 2, "Ptr*", &pen := 0)
        DllCall("gdiplus\GdipDrawPath", "Ptr", gfx, "Ptr", pen, "Ptr", path)
        DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
    }
    DllCall("gdiplus\GdipDeletePath", "Ptr", path)
}

CreateGlassRectHBitmap(x, y, w, h, radius, fillHex, strokeHex := "", strokePx := 1.0, alpha := 0x9E) {
    global g_ThemeBgBmp
    if (!IsSet(g_ThemeBgBmp) || !g_ThemeBgBmp)
        return 0
    EnsureGdipToken()

    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", w, "Int", h, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &pBmp := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pBmp, "Ptr*", &g := 0)
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", g, "Int", 4)
    ; Draw the exact matching slice of the wallpaper behind this card/bar.
    DllCall("gdiplus\GdipDrawImageRectRectI", "Ptr", g, "Ptr", g_ThemeBgBmp, "Int", 0, "Int", 0, "Int", w, "Int", h, "Int", x, "Int", y, "Int", w, "Int", h, "Int", 2, "Ptr", 0, "Ptr", 0, "Ptr", 0)

    inset := strokePx / 2.0
    path := _GdipBuildRoundedPath(inset, inset, w - strokePx, h - strokePx, radius)
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", HexToArgb(fillHex, alpha), "Ptr*", &brush := 0)
    DllCall("gdiplus\GdipFillPath", "Ptr", g, "Ptr", brush, "Ptr", path)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)

    if (strokeHex != "" && strokePx > 0) {
        DllCall("gdiplus\GdipCreatePen1", "UInt", HexToArgb(strokeHex, 204), "Float", strokePx, "Int", 2, "Ptr*", &pen := 0)
        DllCall("gdiplus\GdipDrawPath", "Ptr", g, "Ptr", pen, "Ptr", path)
        DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
    }
    DllCall("gdiplus\GdipDeletePath", "Ptr", path)
    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", pBmp, "Ptr*", &hbm := 0, "UInt", 0)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", pBmp)
    return hbm
}

MaterialCard(guiObj, x, y, w, h, title := "", pal := "", radiusOverride := -1, titleWidth := -1, hero := false) {
    static CARD_SHADOW_PX := 2.5
    if (!IsObject(pal))
        pal := GetMaterialPalette()

    rad := (radiusOverride >= 0) ? radiusOverride : pal.radius
    if (hero)
        rad := Min(14, rad + 2)
    useShadow := (pal.cardStyle = "Elevated") ? (hero ? CARD_SHADOW_PX + 1.0 : CARD_SHADOW_PX) : 0
    useSheen := (pal.cardStyle = "Elevated")
    strokeHex := hero ? MixHex(pal.outline, pal.accent, 0.35) : pal.outline
    glassAlpha := hero ? 0xB2 : 0x9C
    glassHbm := CreateGlassRectHBitmap(x, y, w, h, rad, pal.surface, strokeHex, hero ? 1.2 : 1.0, glassAlpha)
    hbm := glassHbm ? glassHbm : CreateGradientRectHBitmap(w, h, rad, pal.surface, pal.surfaceBot, strokeHex, hero ? 1.2 : 1.0, pal.bg, useShadow, useSheen)
    bgPic := guiObj.AddPicture("x" x " y" y " w" w " h" h " Disabled", "HBITMAP:" hbm)
    DllCall("SetWindowPos", "Ptr", bgPic.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)

    if (title != "") {
        barColor := hero ? pal.accent : MixHex(pal.subText, pal.outline, 0.35)
        barHbm := CreateRoundedRectHBitmap(hero ? 3 : 2, 13, 2, barColor, "", 0, pal.surface)
        guiObj.AddPicture("x" (x + 13) " y" (y + 12) " w" (hero ? 3 : 2) " h13 Disabled", "HBITMAP:" barHbm)
        titleColor := hero ? pal.text : pal.subText
        guiObj.SetFont((hero ? "s9 bold c" : "s8 bold c") titleColor, "Segoe UI")
        tw := (titleWidth > 0) ? titleWidth : (w - 36)
        bgOpt := glassHbm ? "+BackgroundTrans" : ("+Background" pal.surface)
        guiObj.AddText("x" (x + 22) " y" (y + 10) " w" tw " h18 +0x80 " bgOpt, title)
    }
    guiObj.SetFont("s9 norm cDefault", "Segoe UI")
    return bgPic
}

AddMaterialEdit(guiObj, x, y, w, h, defaultText := "", extraOpts := "", pal := "", parentBg := "") {
    static H_PAD := 7
    static V_PAD := 3

    if (!IsObject(pal))
        pal := GetMaterialPalette()

    pBg := (parentBg != "") ? NormalizeHexColor(parentBg) : pal.surface
    rad := Min(pal.radius, 7)
    boxHbm := CreateRoundedRectHBitmap(w, h, rad, pal.inputBg, pal.outline, 1.0, pBg)
    guiObj.AddPicture("x" x " y" y " w" w " h" h " Disabled", "HBITMAP:" boxHbm)

    guiObj.SetFont("s9 norm c" pal.text, "Segoe UI")
    editCtrl := guiObj.AddEdit("x" (x + H_PAD) " y" (y + V_PAD) " w" (w - H_PAD * 2) " h" (h - V_PAD * 2) " -E0x200 -Border -Tabstop " extraOpts, defaultText)
    guiObj.SetFont("s9 norm cDefault", "Segoe UI")
    return editCtrl
}

InstallSafeFocusGuard(guiObj) {
    static WM_ACTIVATE := 0x0006
    static WM_MOUSEACTIVATE := 0x0021
    static WM_LBUTTONDOWN := 0x0201
    static guarded := Map()
    static hooked := false

    for oldHwnd in guarded.Clone() {
        if (!WinExist("ahk_id " oldHwnd))
            guarded.Delete(oldHwnd)
    }

    sink := guiObj.AddText("x-200 y-200 w1 h1 +Tabstop")
    guarded[guiObj.Hwnd] := { gui: guiObj, sink: sink, returnHwnd: 0 }

    if (!hooked) {
        hooked := true
        OnMessage(WM_ACTIVATE, (wParam, lParam, msg, msgHwnd) => _OnGuardedActivate(guarded, wParam, msgHwnd))
        OnMessage(WM_MOUSEACTIVATE, (wParam, lParam, msg, msgHwnd) => _OnGuardedMouseActivate(guarded, wParam, lParam, msgHwnd))
        OnMessage(WM_LBUTTONDOWN, (wParam, lParam, msg, msgHwnd) => _OnGuardedLButtonDown(guarded, msgHwnd))
    }
    return sink
}

ClearGuiInputFocus(guiObj, sink := "", clearAllEdits := false) {
    if (!IsObject(guiObj))
        return
    try guiHwnd := guiObj.Hwnd
    catch
        return
    isActive := WinActive("ahk_id " guiHwnd)
    focusedHwnd := isActive ? DllCall("GetFocus", "Ptr") : 0
    if (isActive && IsObject(sink) && focusedHwnd != sink.Hwnd) {
        if (_IsTextInputHwnd(focusedHwnd))
            try SendMessage(0x00B1, -1, 0, , "ahk_id " focusedHwnd)
        try sink.Focus()
    } else if (isActive && !IsObject(sink)) {
        try DllCall("SetFocus", "Ptr", guiHwnd)
    }
    if (clearAllEdits) {
        for ctrl in guiObj {
            if (ctrl is Gui.Edit)
                try SendMessage(0x00B1, -1, 0, , "ahk_id " ctrl.Hwnd)
        }
    }
}

_IsTextInputHwnd(hwnd) {
    if (!hwnd)
        return false
    try cls := WinGetClass("ahk_id " hwnd)
    catch
        return false
    return (cls = "Edit" || cls = "ComboBox" || cls = "ComboLBox" || cls = "msctls_hotkey32")
}

_OnGuardedMouseActivate(guarded, wParam, lParam, msgHwnd) {
    global ROBLOX_INSTANCE
    rootHwnd := DllCall("GetAncestor", "Ptr", msgHwnd, "UInt", 2, "Ptr")
    if (!guarded.Has(rootHwnd))
        return
    entry := guarded[rootHwnd]
    entry.returnHwnd := 0

    hitTest := lParam & 0xFFFF
    if (hitTest != 1) ; Non-client click (title bar drag, minimize, close)
        return

    isInput := _IsTextInputHwnd(msgHwnd)
    if (!isInput && msgHwnd = rootHwnd) {
        try {
            MouseGetPos(, , &hoverWin, &hoverCtrl, 2)
            if (hoverWin = rootHwnd && _IsTextInputHwnd(hoverCtrl))
                isInput := true
        }
    }
    if (isInput)
        return

    robExe := (IsSet(ROBLOX_INSTANCE) && ROBLOX_INSTANCE != "") ? ROBLOX_INSTANCE : "RobloxPlayerBeta.exe"
    robHwnd := WinActive("ahk_exe " robExe)
    if (robHwnd)
        entry.returnHwnd := robHwnd
}

_OnGuardedLButtonDown(guarded, msgHwnd) {
    global ROBLOX_INSTANCE
    rootHwnd := DllCall("GetAncestor", "Ptr", msgHwnd, "UInt", 2, "Ptr")
    if (!guarded.Has(rootHwnd))
        return
    entry := guarded[rootHwnd]
    if (_IsTextInputHwnd(msgHwnd)) {
        entry.returnHwnd := 0
        return
    }
    ClearGuiInputFocus(entry.gui, entry.sink)
    if (!entry.returnHwnd && (GetKeyState("w", "P") || GetKeyState("a", "P") || GetKeyState("s", "P") || GetKeyState("d", "P"))) {
        robExe := (IsSet(ROBLOX_INSTANCE) && ROBLOX_INSTANCE != "") ? ROBLOX_INSTANCE : "RobloxPlayerBeta.exe"
        robHwnd := WinExist("ahk_exe " robExe)
        if (robHwnd)
            entry.returnHwnd := robHwnd
    }
    if (entry.returnHwnd)
        SetTimer(() => _ReturnFocusToRoblox(entry, rootHwnd), -35)
}

_ReturnFocusToRoblox(entry, rootHwnd) {
    robHwnd := entry.returnHwnd
    if (!robHwnd)
        return
    if (GetKeyState("LButton", "P")) {
        SetTimer(() => _ReturnFocusToRoblox(entry, rootHwnd), -25)
        return
    }
    entry.returnHwnd := 0
    if (!WinActive("ahk_id " rootHwnd) || !WinExist("ahk_id " robHwnd))
        return
    try {
        WinActivate("ahk_id " robHwnd)
        if !WinWaitActive("ahk_id " robHwnd, , 0.25)
            return
        Sleep(25)
        for k in ["w", "a", "s", "d"] {
            if (GetKeyState(k, "P"))
                SendInput("{Blind}{" k " down}")
        }
    }
}

_OnGuardedActivate(guarded, wParam, msgHwnd) {
    if (!guarded.Has(msgHwnd))
        return
    state := wParam & 0xFFFF
    if (state = 0)
        return
    entry := guarded[msgHwnd]
    SetTimer(() => _ClearFocusAfterActivate(entry, state), -1)
}

_ClearFocusAfterActivate(entry, state) {
    try guiHwnd := entry.gui.Hwnd
    catch
        return
    if (!WinActive("ahk_id " guiHwnd))
        return
    if (state = 2) {
        try {
            MouseGetPos(, , &hoverWin, &hoverCtrl, 2)
            if (hoverWin = guiHwnd && _IsTextInputHwnd(hoverCtrl))
                return
        }
    }
    ClearGuiInputFocus(entry.gui, entry.sink, true)
}

AddHelpBadge(guiObj, x, y, title, message, pal := "") {
    if (!IsObject(pal))
        pal := GetMaterialPalette()

    hbm := CreateRoundedRectHBitmap(18, 16, 8, pal.tonal, "", 0, pal.surface)
    guiObj.AddPicture("x" x " y" y " w18 h16", "HBITMAP:" hbm)
    guiObj.SetFont("s8 bold c" pal.accent, "Segoe UI")
    lbl := guiObj.AddText("x" x " y" y " w18 h16 +0x200 +0x80 Center +BackgroundTrans", "?")
    guiObj.SetFont("s9 norm cDefault", "Segoe UI")
    lbl.OnEvent("Click", (*) => InfoPopup.Show(title, message))
    return lbl
}

class MaterialHeader {
    __New(guiObj, x, y, w, title, versionText, pal := "") {
        static HDR_H := 38
        static ICON_SIZE := 20
        static PILL_W := 130
        static PILL_H := 24

        this.pal := IsObject(pal) ? pal : GetMaterialPalette()
        this.lastText := ""
        this.lastColor := ""

        topHex := MixHex(this.pal.surface, this.pal.accent, this.pal.backdrop = "Accent Glow" ? 0.14 : 0.04)
        glassHbm := CreateGlassRectHBitmap(x, y, w, HDR_H, Min(this.pal.radius, 12), topHex, this.pal.outline, 1.0, 0x94)
        hbm := glassHbm ? glassHbm : CreateGradientRectHBitmap(w, HDR_H, Min(this.pal.radius, 12), topHex, this.pal.surface, this.pal.outline, 1.0, this.pal.bg, 2.0, true)
        bgPic := guiObj.AddPicture("x" x " y" y " w" w " h" HDR_H " Disabled", "HBITMAP:" hbm)
        DllCall("SetWindowPos", "Ptr", bgPic.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)

        iconPath := A_ScriptDir "\images\StockFisch.png"
        if FileExist(iconPath)
            guiObj.AddPicture("x" (x + 12) " y" (y + 9) " w" ICON_SIZE " h" ICON_SIZE " +Background" topHex, "HBITMAP:" LoadHQBitmap(iconPath, ICON_SIZE, ICON_SIZE))

        guiObj.SetFont("s11 bold c" this.pal.text, "Segoe UI")
        guiObj.AddText("x" (x + 38) " y" (y + 7) " w96 h22 +0x80 +BackgroundTrans", title)

        verX := x + 138
        verW := Max(56, Min(116, StrLen(versionText) * 7 + 14))
        verHbm := CreateRoundedRectHBitmap(verW, 18, 9, this.pal.tonal, "", 0, topHex)
        guiObj.AddPicture("x" verX " y" (y + 10) " w" verW " h18 Disabled", "HBITMAP:" verHbm)
        guiObj.SetFont("s8 bold c" this.pal.accent, "Segoe UI")
        guiObj.AddText("x" verX " y" (y + 10) " w" verW " h18 +0x200 Center +BackgroundTrans", versionText)

        pillX := x + w - PILL_W - 10
        pillY := y + 7
        this.pillW := PILL_W
        this.pillH := PILL_H
        this.pillBg := MixHex(topHex, this.pal.surface, 0.5)
        pHbm := CreateRoundedRectHBitmap(PILL_W, PILL_H, 12, this.pal.inputBg, this.pal.outline, 1.0, this.pillBg)
        this.pillPic := guiObj.AddPicture("x" pillX " y" pillY " w" PILL_W " h" PILL_H " Disabled", "HBITMAP:" pHbm)
        guiObj.SetFont("s8 bold c" this.pal.subText, "Segoe UI")
        this.pillTxt := guiObj.AddText("x" (pillX + 6) " y" pillY " w" (PILL_W - 12) " h" PILL_H " +0x200 +0x80 Center +BackgroundTrans", "Waiting...")
        guiObj.SetFont("s9 norm cDefault", "Segoe UI")
    }

    SetStatus(text, stateKind := "wait") {
        static COLOR_OK := "3DDFA0"
        static COLOR_WARN := "FFB347"

        col := (stateKind = "ok") ? COLOR_OK : (stateKind = "joining" ? this.pal.accent : COLOR_WARN)
        badgeText := "● " text
        if (badgeText = this.lastText && col = this.lastColor)
            return

        this.lastText := badgeText
        this.lastColor := col
        stroke := (stateKind = "ok") ? MixHex(col, this.pal.outline, 0.45) : this.pal.outline
        pHbm := CreateRoundedRectHBitmap(this.pillW, this.pillH, 12, this.pal.inputBg, stroke, 1.0, this.pillBg)
        this.pillPic.Value := "HBITMAP:" pHbm
        this.pillTxt.SetFont("s8 bold c" col, "Segoe UI")
        this.pillTxt.Value := badgeText
    }
}

class MaterialProgressBar {
    __New(guiObj, x, y, w, h := 8, parentBg := "", pal := "") {
        this.pal := IsObject(pal) ? pal : GetMaterialPalette()
        this.parentBg := (parentBg != "") ? NormalizeHexColor(parentBg) : this.pal.surface
        this.w := w
        this.h := h
        ; Each render returns a new handle. Transfer ownership to the picture
        ; so replacing the image releases the old one, even on long sessions.
        this.lastStep := 0

        this.pic := guiObj.AddPicture("x" x " y" y " w" w " h" h " Disabled", "HBITMAP:" this._Render(0))
    }

    SetPercent(pct) {
        global g_MainGui
        if (IsSet(g_MainGui) && g_MainGui) {
            try {
                if (WinGetMinMax("ahk_id " g_MainGui.Hwnd) = -1)
                    return
                WinGetClientPos(, , , &gh, "ahk_id " g_MainGui.Hwnd)
                if (gh <= 180)
                    return
            }
        }
        clamped := IsNumber(pct) ? Max(0, Min(100, Round(pct + 0.0))) : 0
        step := (clamped = 0 || clamped = 100) ? clamped : (Round(clamped / 4) * 4)
        if (step = this.lastStep)
            return
        ; A failed display update must not interrupt fishing. Keep the last
        ; good image and allow the next progress change to retry.
        bitmap := this._Render(step)
        if !bitmap
            return
        try {
            this.pic.Value := "HBITMAP:" bitmap
            this.lastStep := step
        } catch ValueError {
            return
        }
    }

    _Render(pct) {
        static GDIP_PIXELFORMAT_ARGB := 0x26200A
        static GDIP_SMOOTHING_AA := 4

        EnsureGdipToken()
        dpi := A_ScreenDPI / 96.0
        pw := Max(4, Round(this.w * dpi))
        ph := Max(4, Round(this.h * dpi))
        r := (ph - 1.0) / 2.0

        DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", pw, "Int", ph, "Int", 0, "Int", GDIP_PIXELFORMAT_ARGB, "Ptr", 0, "Ptr*", &bmp := 0)
        DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &gfx := 0)
        DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", gfx, "Int", GDIP_SMOOTHING_AA)
        DllCall("gdiplus\GdipGraphicsClear", "Ptr", gfx, "UInt", HexToArgb(this.parentBg, 255))

        _GdipFillGradStrokeRounded(gfx, 0.5, 0.5, pw - 1.5, ph - 1.5, r, this.pal.inputBg, this.pal.inputBg, this.pal.outline, 1.0 * dpi)
        if (pct > 0) {
            fillW := Max(ph, Round(((pw - 2.0) * pct) / 100.0))
            _GdipFillGradStrokeRounded(gfx, 1.0, 1.0, fillW, ph - 2.5, (ph - 2.5) / 2.0, this.pal.accent, this.pal.accentLight, "", 0, false, true)
        }

        DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", bmp, "Ptr*", &hbm := 0, "UInt", 0)
        DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gfx)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
        return hbm
    }
}

class MaterialSwitch {
    static SWITCH_W := 36
    static SWITCH_H := 20

    __New(guiObj, x, y, initialVal := 0, parentBg := "", pal := "") {
        this.pal := IsObject(pal) ? pal : GetMaterialPalette()
        this.parentBg := (parentBg != "") ? NormalizeHexColor(parentBg) : this.pal.surface
        this.val := initialVal ? 1 : 0
        this.locked := false
        this.lockFeature := ""
        this.callbacks := []

        hbm := this._RenderBitmap()
        this.ctrl := guiObj.AddPicture("x" x " y" y " w" MaterialSwitch.SWITCH_W " h" MaterialSwitch.SWITCH_H, "HBITMAP:" hbm)
        this.ctrl.OnEvent("Click", (*) => this._HandleClick())
    }

    Value {
        get => this.val
        set {
            next := Value ? 1 : 0
            if (next = this.val)
                return
            this.val := next
            this.ctrl.Value := "HBITMAP:" this._RenderBitmap()
        }
    }

    Visible {
        get => this.ctrl.Visible
        set => this.ctrl.Visible := Value
    }

    Enabled {
        get => this.ctrl.Enabled
        set => this.ctrl.Enabled := Value
    }

    OnEvent(eventName, callback) {
        if (eventName = "Click" || eventName = "Change")
            this.callbacks.Push(callback)
    }

    SetLocked(isLocked, featureName := "") {
        next := isLocked ? true : false
        this.lockFeature := featureName
        if (next = this.locked)
            return
        this.locked := next
        try this.ctrl.Value := "HBITMAP:" this._RenderBitmap()
    }

    _HandleClick() {
        if (this.locked) {
            ShowMemoryRequiredPopup(this.lockFeature)
            return
        }
        this.Value := !this.val
        for cb in this.callbacks
            cb(this, "")
    }

    _RenderBitmap() {
        static GDIP_PIXELFORMAT_ARGB := 0x26200A
        static GDIP_SMOOTHING_AA := 4

        EnsureGdipToken()
        dpi := A_ScreenDPI / 96.0
        w := Max(2, Round(MaterialSwitch.SWITCH_W * dpi))
        h := Max(2, Round(MaterialSwitch.SWITCH_H * dpi))

        DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", w, "Int", h, "Int", 0, "Int", GDIP_PIXELFORMAT_ARGB, "Ptr", 0, "Ptr*", &bmp := 0)
        DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &gfx := 0)
        DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", gfx, "Int", GDIP_SMOOTHING_AA)
        DllCall("gdiplus\GdipGraphicsClear", "Ptr", gfx, "UInt", HexToArgb(this.parentBg, 255))

        if (this.locked) {
            trackFill := MixHex(this.parentBg, this.pal.outline, 0.35)
            trackStroke := MixHex(this.parentBg, this.pal.subText, 0.35)
            _GdipFillGradStrokeRounded(gfx, 1.0, 1.0, w - 2.5, h - 2.5, (h - 2.5) / 2.0, trackFill, trackFill, trackStroke, 1.2 * dpi)
        } else {
            trackFill := this.val ? this.pal.accent : MixHex(this.parentBg, this.pal.text, 0.09)
            trackStroke := this.val ? "" : this.pal.subText
            _GdipFillGradStrokeRounded(gfx, 1.0, 1.0, w - 2.5, h - 2.5, (h - 2.5) / 2.0, trackFill, this.val ? this.pal.accentDark : trackFill, trackStroke, 1.4 * dpi)
        }

        thumbSize := this.val ? (h * 0.68) : (h * 0.52)
        thumbX := this.val ? (w - thumbSize - h * 0.16) : (h * 0.24)
        thumbY := (h - thumbSize) / 2.0
        thumbColor := this.locked ? MixHex(this.parentBg, this.pal.subText, 0.45) : (this.val ? this.pal.accentText : this.pal.subText)
        DllCall("gdiplus\GdipCreateSolidFill", "UInt", HexToArgb(thumbColor, 255), "Ptr*", &tBrush := 0)
        DllCall("gdiplus\GdipFillEllipse", "Ptr", gfx, "Ptr", tBrush, "Float", thumbX, "Float", thumbY, "Float", thumbSize, "Float", thumbSize)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", tBrush)

        DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", bmp, "Ptr*", &hbm := 0, "UInt", 0)
        DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gfx)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
        return hbm
    }
}

class MaterialTabs {
    __New(guiObj, x, y, w, labels, pal := "", onChange := "", widths := "") {
        static BAR_H := 34
        static TAB_PAD := 4

        this.gui := guiObj
        this.pal := IsObject(pal) ? pal : GetMaterialPalette()
        this.labels := labels
        this.onChange := onChange
        this._val := 1
        this.initialized := false
        this.activeTab := 0
        this.tabControls := []
        this.seenHwnds := Map()
        this.hiddenSet := Map()
        this.pills := []
        this.pillStates := []

        glassHbm := CreateGlassRectHBitmap(x, y, w, BAR_H, Min(this.pal.radius, 12), this.pal.surfaceAlt, this.pal.outline, 1.0, 0x94)
        barHbm := glassHbm ? glassHbm : CreateGradientRectHBitmap(w, BAR_H, Min(this.pal.radius, 12), this.pal.surfaceAlt, this.pal.surfaceBot, this.pal.outline, 1.0, this.pal.bg, 1.5, true)
        guiObj.AddPicture("x" x " y" y " w" w " h" BAR_H " Disabled", "HBITMAP:" barHbm)

        count := labels.Length
        slotW := (w - TAB_PAD * 2) / count
        nextX := x + TAB_PAD
        Loop count {
            idx := A_Index
            tx := Round(nextX)
            nextX += widths is Array ? widths[idx] : slotW
            tw := Round(nextX) - tx - 2
            ty := y + TAB_PAD
            th := BAR_H - TAB_PAD * 2
            this.tabControls.Push([])

            pillHbm := CreateRoundedRectHBitmap(tw, th, Min(this.pal.radius, 9), this.pal.surfaceAlt, "", 0, this.pal.surfaceAlt)
            pic := guiObj.AddPicture("x" tx " y" ty " w" tw " h" th, "HBITMAP:" pillHbm)
            guiObj.SetFont("s9 bold c" this.pal.subText, "Segoe UI")
            txt := guiObj.AddText("x" tx " y" ty " w" tw " h" th " +0x200 +0x80 Center +BackgroundTrans", labels[idx])
            guiObj.SetFont("s9 norm cDefault", "Segoe UI")

            this.pills.Push({ pic: pic, txt: txt, w: tw, h: th })
            this.pillStates.Push(false)
            pic.OnEvent("Click", this._MakeTabClick(idx))
            txt.OnEvent("Click", this._MakeTabClick(idx))
            RegisterHoverTarget(txt.Hwnd, this._MakePillHover(idx, true), this._MakePillHover(idx, false))
        }
        this._SnapshotExistingControls()
    }

    Value => this._val

    _MakeTabClick(idx) => (*) => this.Choose(idx)
    _MakePillHover(idx, entering) => (*) => this._OnPillHover(idx, entering)

    _OnPillHover(idx, entering) {
        if (this.pillStates[idx])
            return
        p := this.pills[idx]
        fill := entering ? MixHex(this.pal.surfaceAlt, this.pal.text, 0.09) : this.pal.surfaceAlt
        hbm := CreateRoundedRectHBitmap(p.w, p.h, Min(this.pal.radius, 9), fill, "", 0.0, this.pal.surfaceAlt)
        p.pic.Value := "HBITMAP:" hbm
    }

    _SnapshotExistingControls() {
        for ctrl in this.gui
            this.seenHwnds[ctrl.Hwnd] := true
    }

    UseTab(idx := 0) {
        if (this.activeTab > 0 && this.activeTab <= this.tabControls.Length) {
            for ctrl in this.gui {
                if (!this.seenHwnds.Has(ctrl.Hwnd)) {
                    this.seenHwnds[ctrl.Hwnd] := true
                    this.tabControls[this.activeTab].Push(ctrl)
                }
            }
        } else if (idx != 0) {
            this._SnapshotExistingControls()
        }
        this.activeTab := idx
    }

    Untrack(ctrl) {
        this.hiddenSet[ctrl.Hwnd] := true
    }

    Choose(idx, fireCallback := true) {
        static WM_SETREDRAW := 0x000B
        static RDW_FLAGS := 0x0585

        if (idx < 1 || idx > this.tabControls.Length)
            return
        if (this.initialized && idx = this._val)
            return
        if (this.activeTab > 0)
            this.UseTab(0)

        prevDHW := A_DetectHiddenWindows
        DetectHiddenWindows(true)
        try SendMessage(WM_SETREDRAW, 0, 0, , "ahk_id " this.gui.Hwnd)

        for tabIdx, ctrls in this.tabControls {
            showTab := (tabIdx = idx)
            if (!this.initialized || tabIdx = idx || tabIdx = this._val) {
                for ctrl in ctrls {
                    if (showTab && this.hiddenSet.Has(ctrl.Hwnd))
                        continue
                    try ctrl.Visible := showTab
                }
            }
            if (!this.initialized || this.pillStates[tabIdx] != showTab) {
                this._PaintPill(tabIdx, showTab)
                this.pillStates[tabIdx] := showTab
            }
        }

        this.initialized := true
        this._val := idx
        if (fireCallback && IsObject(this.onChange))
            this.onChange(this)

        try SendMessage(WM_SETREDRAW, 1, 0, , "ahk_id " this.gui.Hwnd)
        try DllCall("RedrawWindow", "Ptr", this.gui.Hwnd, "Ptr", 0, "Ptr", 0, "UInt", RDW_FLAGS)
        DetectHiddenWindows(prevDHW)
    }

    _PaintPill(idx, active) {
        p := this.pills[idx]
        if (active) {
            hbm := _RenderActiveTabPill(p.w, p.h, Min(this.pal.radius, 9), this.pal)
        } else {
            hbm := CreateRoundedRectHBitmap(p.w, p.h, Min(this.pal.radius, 9), this.pal.surfaceAlt, "", 0.0, this.pal.surfaceAlt)
        }
        p.pic.Value := "HBITMAP:" hbm
        p.txt.SetFont((active ? "s9 bold c" : "s9 norm c") (active ? this.pal.text : this.pal.subText), "Segoe UI")
        p.txt.Redraw()
    }
}

_RenderActiveTabPill(w, h, r, pal) {
    static GDIP_PIXELFORMAT_ARGB := 0x26200A
    static GDIP_SMOOTHING_AA := 4

    EnsureGdipToken()
    dpi := A_ScreenDPI / 96.0
    pw := Max(2, Round(w * dpi))
    ph := Max(2, Round(h * dpi))
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", pw, "Int", ph, "Int", 0, "Int", GDIP_PIXELFORMAT_ARGB, "Ptr", 0, "Ptr*", &bmp := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &gfx := 0)
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", gfx, "Int", GDIP_SMOOTHING_AA)
    DllCall("gdiplus\GdipGraphicsClear", "Ptr", gfx, "UInt", HexToArgb(pal.surfaceAlt, 255))

    topCol := MixHex(pal.tonal, pal.accent, 0.16)
    _GdipFillGradStrokeRounded(gfx, 0.5, 0.5, pw - 1.5, ph - 1.5, r * dpi, topCol, pal.tonal, pal.accent, 1.0 * dpi, true)
    barW := Round(pw * 0.42)
    barH := Max(2.0, 2.2 * dpi)
    _GdipFillRoundedArgb(gfx, (pw - barW) / 2.0, ph - barH - 2.0 * dpi, barW, barH, barH / 2.0, HexToArgb(pal.accent, 255))

    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", bmp, "Ptr*", &hbm := 0, "UInt", 0)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gfx)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
    return hbm
}
