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

; Use Windows 11 Segoe UI Variable Text when installed (avoids custom "Segoe UI"
; registry font substitutes like pixel fonts and renders crisp native app text).
global UI_FONT := FileExist(A_WinDir "\Fonts\SegUIVar.ttf") ? "Segoe UI Variable Text" : "Segoe UI"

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
    isLiquid := (backdrop = "Liquid Glass")
    if (isLiquid)
        radius := Max(radius, 18)

    if (backdrop = "Accent Glow")
        bg := MixHex(bg, accent, isDark ? 0.035 : 0.025)
    else if (isLiquid)
        bg := MixHex(bg, accent, isDark ? 0.06 : 0.03)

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
    static LIQUID_PCT := 95

    pct := Max(MIN_PCT, Min(MAX_PCT, Round(opacityPct + 0)))
    if (IsObject(pal) && pal.backdrop = "Soft Frosted (94%)" && pct = MAX_PCT)
        pct := FROST_PCT
    else if (IsObject(pal) && pal.backdrop = "Liquid Glass" && pct = MAX_PCT)
        pct := LIQUID_PCT
    alpha := (pct >= MAX_PCT) ? "Off" : Round((pct / 100.0) * 255)
    try WinSetTransparent(alpha, "ahk_id " guiObj.Hwnd)
}

; Builds a lush dark studio light-field backdrop for Liquid Glass when no custom
; wallpaper is selected, giving cards real glowing light orbs & lines to refract.
PrepareLiquidGlassStudioBackdrop(winW, winH, pal) {
    global g_ThemeBgBmp, g_ThemeBgBlurBmp
    EnsureGdipToken()
    dpi := A_ScreenDPI / 96.0
    tw := Max(16, Round(winW * dpi))
    th := Max(16, Round(winH * dpi))

    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", tw, "Int", th, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &bmp := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &g := 0)
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", g, "Int", 4)

    ; Deep ambient vertical base gradient
    baseTop := MixHex(pal.bg, pal.accent, 0.14)
    baseBot := MixHex(pal.bg, "05070D", 0.45)
    rect := Buffer(16, 0)
    NumPut("Float", 0, rect, 0), NumPut("Float", 0, rect, 4)
    NumPut("Float", tw, rect, 8), NumPut("Float", th, rect, 12)
    DllCall("gdiplus\GdipCreateLineBrushFromRect", "Ptr", rect.Ptr, "UInt", HexToArgb(baseTop, 255), "UInt", HexToArgb(baseBot, 255), "Int", 2, "Int", 3, "Ptr*", &bgBr := 0)
    DllCall("gdiplus\GdipFillRectangle", "Ptr", g, "Ptr", bgBr, "Float", 0, "Float", 0, "Float", tw, "Float", th)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", bgBr)

    ; Soft glowing refractive light orbs (accent, cyan, violet, magenta-rose)
    orbs := [
        [0.18, 0.16, 0.42, pal.accent, 0x62],
        [0.84, 0.20, 0.44, "5EE7FF",   0x4A],
        [0.62, 0.62, 0.48, "B57BFF",   0x44],
        [0.24, 0.84, 0.40, "FF7AD9",   0x38],
        [0.88, 0.88, 0.36, pal.accent, 0x48]
    ]
    for _, o in orbs {
        ox := o[1] * tw, oy := o[2] * th, orad := o[3] * Min(tw, th)
        _GdipDrawSoftOrb(g, ox, oy, orad, o[4], o[5])
    }

    ; Subtle diagonal light ribbons that visibly bend when refracted through card rims
    DllCall("gdiplus\GdipCreatePen1", "UInt", 0x16FFFFFF, "Float", 1.5 * dpi, "Int", 2, "Ptr*", &ribPen := 0)
    Loop 5 {
        ry := (A_Index * 0.19) * th
        DllCall("gdiplus\GdipDrawBezier", "Ptr", g, "Ptr", ribPen,
            "Float", -20.0, "Float", ry,
            "Float", tw * 0.35, "Float", ry - 48.0 * dpi,
            "Float", tw * 0.65, "Float", ry + 48.0 * dpi,
            "Float", tw + 20.0, "Float", ry - 18.0 * dpi)
    }
    DllCall("gdiplus\GdipDeletePen", "Ptr", ribPen)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g)

    ; Build blurred copy for silky frosted glass interiors
    bw1 := Max(8, Round(tw / 6.0)), bh1 := Max(8, Round(th / 6.0))
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", bw1, "Int", bh1, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &sm := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", sm, "Ptr*", &gs := 0)
    DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", gs, "Int", 7)
    DllCall("gdiplus\GdipDrawImageRectI", "Ptr", gs, "Ptr", bmp, "Int", 0, "Int", 0, "Int", bw1, "Int", bh1)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gs)

    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", tw, "Int", th, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &blurred := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", blurred, "Ptr*", &gb := 0)
    DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", gb, "Int", 7)
    DllCall("gdiplus\GdipDrawImageRectI", "Ptr", gb, "Ptr", sm, "Int", 0, "Int", 0, "Int", tw, "Int", th)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gb)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", sm)

    g_ThemeBgBmp := bmp
    g_ThemeBgBlurBmp := blurred

    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", bmp, "Ptr*", &hbm := 0, "UInt", 0)
    return hbm
}

_GdipDrawSoftOrb(gfx, cx, cy, rad, hexCol, maxAlpha) {
    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &path := 0)
    DllCall("gdiplus\GdipAddPathEllipse", "Ptr", path, "Float", cx - rad, "Float", cy - rad, "Float", rad * 2.0, "Float", rad * 2.0)
    DllCall("gdiplus\GdipCreatePathGradientFromPath", "Ptr", path, "Ptr*", &pBrush := 0)
    DllCall("gdiplus\GdipSetPathGradientCenterColor", "Ptr", pBrush, "UInt", HexToArgb(hexCol, maxAlpha))
    sur := Buffer(4, 0)
    NumPut("UInt", HexToArgb(hexCol, 0), sur, 0)
    cnt := 1
    DllCall("gdiplus\GdipSetPathGradientSurroundColorsWithCount", "Ptr", pBrush, "Ptr", sur.Ptr, "Int*", &cnt)
    DllCall("gdiplus\GdipFillPath", "Ptr", gfx, "Ptr", pBrush, "Ptr", path)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", pBrush)
    DllCall("gdiplus\GdipDeletePath", "Ptr", path)
}

IsGlassThemeActive(pal := "") {
    global g_ThemeBgBmp
    if (IsSet(g_ThemeBgBmp) && g_ThemeBgBmp)
        return true
    return IsObject(pal) && pal.backdrop = "Liquid Glass"
}

; Updates a +BackgroundTrans label cleanly without ghosting over glass/wallpaper cards.
SetTransLabelText(ctrl, newText) {
    if (!IsObject(ctrl))
        return
    try {
        if (ctrl.Value = newText)
            return
        ctrl.Value := newText
        if (IsGlassThemeActive()) {
            parentHwnd := DllCall("user32\GetParent", "Ptr", ctrl.Hwnd, "Ptr")
            if (parentHwnd) {
                ctrl.GetPos(&cx, &cy, &cw, &ch)
                rc := Buffer(16, 0)
                NumPut("Int", cx, rc, 0), NumPut("Int", cy, rc, 4)
                NumPut("Int", cx + cw, rc, 8), NumPut("Int", cy + ch, rc, 12)
                DllCall("user32\InvalidateRect", "Ptr", parentHwnd, "Ptr", rc.Ptr, "Int", 1)
                DllCall("user32\UpdateWindow", "Ptr", parentHwnd)
            }
        }
        ctrl.Redraw()
    }
}

; Pre-scales wallpaper to exact window dimensions (preventing right-side glass cutoff)
; and builds a multi-pass frosted blurred copy for iOS-style Liquid Glass cards.
PrepareThemeBackdropBitmaps(bgPath, winW, winH) {
    global g_ThemeBgBmp, g_ThemeBgBlurBmp
    EnsureGdipToken()
    dpi := A_ScreenDPI / 96.0
    tw := Max(16, Round(winW * dpi))
    th := Max(16, Round(winH * dpi))

    DllCall("gdiplus\GdipCreateBitmapFromFile", "WStr", bgPath, "Ptr*", &src := 0)
    if (!src)
        return 0

    ; 1. Exact scaled wallpaper bitmap (for pixel-aligned glass crops)
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", tw, "Int", th, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &scaled := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", scaled, "Ptr*", &g1 := 0)
    DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", g1, "Int", 7)
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", g1, "Int", 4)
    DllCall("gdiplus\GdipDrawImageRectI", "Ptr", g1, "Ptr", src, "Int", 0, "Int", 0, "Int", tw, "Int", th)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g1)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", src)

    ; 2. Frosted Gaussian-like blur copy (downscale 1/7x -> 1/3x -> 1x bicubic)
    bw1 := Max(8, Round(tw / 7.0)), bh1 := Max(8, Round(th / 7.0))
    bw2 := Max(12, Round(tw / 3.0)), bh2 := Max(12, Round(th / 3.0))
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", bw1, "Int", bh1, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &sm1 := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", sm1, "Ptr*", &gs1 := 0)
    DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", gs1, "Int", 7)
    DllCall("gdiplus\GdipDrawImageRectI", "Ptr", gs1, "Ptr", scaled, "Int", 0, "Int", 0, "Int", bw1, "Int", bh1)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gs1)

    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", bw2, "Int", bh2, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &sm2 := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", sm2, "Ptr*", &gs2 := 0)
    DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", gs2, "Int", 7)
    DllCall("gdiplus\GdipDrawImageRectI", "Ptr", gs2, "Ptr", sm1, "Int", 0, "Int", 0, "Int", bw2, "Int", bh2)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gs2)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", sm1)

    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", tw, "Int", th, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &blurred := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", blurred, "Ptr*", &gb := 0)
    DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", gb, "Int", 7)
    DllCall("gdiplus\GdipDrawImageRectI", "Ptr", gb, "Ptr", sm2, "Int", 0, "Int", 0, "Int", tw, "Int", th)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gb)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", sm2)

    g_ThemeBgBmp := scaled
    g_ThemeBgBlurBmp := blurred

    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", scaled, "Ptr*", &hbm := 0, "UInt", 0)
    return hbm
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
    r := Min(r, Min(w, h) * 0.49)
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

; Paints the exact underlying frosted card slice behind child widgets (buttons, switches,
; ? badges, inputs) so rounded widget corners blend seamlessly with zero square dark edges.
_GdipFillCardBacking(gfx, x, y, pw, ph, pal, fallbackHex := "") {
    global g_ThemeBgBmp, g_ThemeBgBlurBmp
    hasWall := (IsSet(g_ThemeBgBmp) && g_ThemeBgBmp)
    if (!hasWall) {
        bg := (fallbackHex != "") ? fallbackHex : pal.surface
        DllCall("gdiplus\GdipGraphicsClear", "Ptr", gfx, "UInt", HexToArgb(bg, 255))
        return
    }
    dpi := A_ScreenDPI / 96.0
    px := Round(x * dpi), py := Round(y * dpi)
    isLiquid := (pal.backdrop = "Liquid Glass")
    src := (isLiquid && IsSet(g_ThemeBgBlurBmp) && g_ThemeBgBlurBmp) ? g_ThemeBgBlurBmp : g_ThemeBgBmp
    DllCall("gdiplus\GdipDrawImageRectRectI", "Ptr", gfx, "Ptr", src, "Int", 0, "Int", 0, "Int", pw, "Int", ph, "Int", px, "Int", py, "Int", pw, "Int", ph, "Int", 2, "Ptr", 0, "Ptr", 0, "Ptr", 0)
    alpha := isLiquid ? 0x56 : 0x9C
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", HexToArgb(pal.surface, alpha), "Ptr*", &tint := 0)
    DllCall("gdiplus\GdipFillRectangle", "Ptr", gfx, "Ptr", tint, "Float", 0, "Float", 0, "Float", pw, "Float", ph)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", tint)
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

CreateGlassRectHBitmap(x, y, w, h, radius, fillHex, strokeHex := "", strokePx := 1.0, alpha := 0x9E, isLiquid := false, onCard := false) {
    global g_ThemeBgBmp, g_ThemeBgBlurBmp
    hasWall := (IsSet(g_ThemeBgBmp) && g_ThemeBgBmp)
    if (!hasWall && !isLiquid)
        return 0
    EnsureGdipToken()

    dpi := A_ScreenDPI / 96.0
    pw := Max(2, Round(w * dpi))
    ph := Max(2, Round(h * dpi))
    px := Round(x * dpi)
    py := Round(y * dpi)
    pr := Min(radius * dpi, Min(pw, ph) * 0.48)
    sp := strokePx * dpi

    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", pw, "Int", ph, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &pBmp := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pBmp, "Ptr*", &g := 0)
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", g, "Int", 4)
    DllCall("gdiplus\GdipSetPixelOffsetMode", "Ptr", g, "Int", 2)

    if (hasWall) {
        srcBmp := (isLiquid && IsSet(g_ThemeBgBlurBmp) && g_ThemeBgBlurBmp) ? g_ThemeBgBlurBmp : g_ThemeBgBmp
        DllCall("gdiplus\GdipDrawImageRectRectI", "Ptr", g, "Ptr", srcBmp, "Int", 0, "Int", 0, "Int", pw, "Int", ph, "Int", px, "Int", py, "Int", pw, "Int", ph, "Int", 2, "Ptr", 0, "Ptr", 0, "Ptr", 0)
        if (onCard) {
            palCur := GetMaterialPalette()
            cardAlpha := isLiquid ? 0x56 : 0x9C
            DllCall("gdiplus\GdipCreateSolidFill", "UInt", HexToArgb(palCur.surface, cardAlpha), "Ptr*", &cTint := 0)
            DllCall("gdiplus\GdipFillRectangle", "Ptr", g, "Ptr", cTint, "Float", 0, "Float", 0, "Float", pw, "Float", ph)
            DllCall("gdiplus\GdipDeleteBrush", "Ptr", cTint)
        }
    } else {
        DllCall("gdiplus\GdipGraphicsClear", "Ptr", g, "UInt", HexToArgb(MixHex(fillHex, "000000", 0.35), 255))
    }

    inset := Max(1.0, sp * 0.75)
    path := _GdipBuildRoundedPath(inset, inset, Max(2.0, pw - inset * 2.0), Max(2.0, ph - inset * 2.0), pr)

    if (isLiquid) {
        ; 1. Two-zone optical lens refraction on large cards (skip multi-zoom bevel on tiny pills)
        if (hasWall && !onCard && pw >= 80 && ph >= 40) {
            srcSharp := g_ThemeBgBmp
            srcBlur := (IsSet(g_ThemeBgBlurBmp) && g_ThemeBgBlurBmp) ? g_ThemeBgBlurBmp : g_ThemeBgBmp
            DllCall("gdiplus\GdipGetImageWidth", "Ptr", srcSharp, "UInt*", &imgW := 0)
            DllCall("gdiplus\GdipGetImageHeight", "Ptr", srcSharp, "UInt*", &imgH := 0)

            ; Outer refracted bevel (stronger radial zoom around the curved glass lip)
            DllCall("gdiplus\GdipSetClipPath", "Ptr", g, "Ptr", path, "Int", 0)
            bevelZoom := 1.22
            bsw := Max(4, Round(pw / bevelZoom)), bsh := Max(4, Round(ph / bevelZoom))
            bsx := Max(0, Min(imgW - bsw, Round(px + (pw - bsw) * 0.5)))
            bsy := Max(0, Min(imgH - bsh, Round(py + (ph - bsh) * 0.5)))
            DllCall("gdiplus\GdipDrawImageRectRectI", "Ptr", g, "Ptr", srcSharp, "Int", 0, "Int", 0, "Int", pw, "Int", ph, "Int", bsx, "Int", bsy, "Int", bsw, "Int", bsh, "Int", 2, "Ptr", 0, "Ptr", 0, "Ptr", 0)

            ; Inner frosted glass body (gentle 1.04x convex lens zoom, inset by bevel thickness)
            bevelPx := Min(10.0 * dpi, Min(pw, ph) * 0.22)
            innerPath := _GdipBuildRoundedPath(inset + bevelPx, inset + bevelPx, Max(4.0, pw - sp - bevelPx * 2.0), Max(4.0, ph - sp - bevelPx * 2.0), Max(2.0, pr - bevelPx * 0.6))
            DllCall("gdiplus\GdipSetClipPath", "Ptr", g, "Ptr", innerPath, "Int", 0)
            inZoom := 1.04
            isw := Max(4, Round(pw / inZoom)), ish := Max(4, Round(ph / inZoom))
            isx := Max(0, Min(imgW - isw, Round(px + (pw - isw) * 0.5)))
            isy := Max(0, Min(imgH - ish, Round(py + (ph - ish) * 0.5)))
            DllCall("gdiplus\GdipDrawImageRectRectI", "Ptr", g, "Ptr", srcBlur, "Int", 0, "Int", 0, "Int", pw, "Int", ph, "Int", isx, "Int", isy, "Int", isw, "Int", ish, "Int", 2, "Ptr", 0, "Ptr", 0, "Ptr", 0)
            DllCall("gdiplus\GdipDeletePath", "Ptr", innerPath)
            DllCall("gdiplus\GdipResetClip", "Ptr", g)
        }

        ; 2. Plush wet translucent glass tint (light specular top -> rich deep bottom)
        topAlpha := hasWall ? Max(0x36, Min(0x62, Round(alpha * 0.44))) : 0xB8
        botAlpha := hasWall ? Max(0x5A, Min(0x88, Round(alpha * 0.68))) : 0xDC
        topCol := HexToArgb(MixHex(fillHex, "FFFFFF", 0.16), topAlpha)
        botCol := HexToArgb(MixHex(fillHex, "000000", 0.16), botAlpha)
        rect := Buffer(16, 0)
        NumPut("Float", 0, rect, 0), NumPut("Float", 0, rect, 4)
        NumPut("Float", pw, rect, 8), NumPut("Float", ph, rect, 12)
        DllCall("gdiplus\GdipCreateLineBrushFromRect", "Ptr", rect.Ptr, "UInt", topCol, "UInt", botCol, "Int", 1, "Int", 3, "Ptr*", &gBrush := 0)
        DllCall("gdiplus\GdipFillPath", "Ptr", g, "Ptr", gBrush, "Ptr", path)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", gBrush)

        ; 3. Curved convex top glass dome highlight + bottom exit caustic glow (squishy pill feel!)
        DllCall("gdiplus\GdipSetClipPath", "Ptr", g, "Ptr", path, "Int", 0)
        domeH := Max(14.0, Min(ph * 0.46, 56.0 * dpi))
        domePath := _GdipBuildRoundedPath(2.0 * dpi, 1.5 * dpi, Max(4.0, pw - 4.0 * dpi), domeH, Max(4.0, pr * 0.9))
        sRect := Buffer(16, 0)
        NumPut("Float", 0, sRect, 0), NumPut("Float", 0, sRect, 4)
        NumPut("Float", pw, sRect, 8), NumPut("Float", domeH + 2.0 * dpi, sRect, 12)
        DllCall("gdiplus\GdipCreateLineBrushFromRect", "Ptr", sRect.Ptr, "UInt", 0x36FFFFFF, "UInt", 0x00FFFFFF, "Int", 1, "Int", 3, "Ptr*", &sBrush := 0)
        DllCall("gdiplus\GdipFillPath", "Ptr", g, "Ptr", sBrush, "Ptr", domePath)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", sBrush)
        DllCall("gdiplus\GdipDeletePath", "Ptr", domePath)

        ; Bottom caustic bounce light (soft luminous glow where light exits bottom lip)
        botH := Max(8.0, Min(ph * 0.22, 22.0 * dpi))
        botRect := Buffer(16, 0)
        NumPut("Float", 0, botRect, 0), NumPut("Float", ph - botH, botRect, 4)
        NumPut("Float", pw, botRect, 8), NumPut("Float", botH, botRect, 12)
        DllCall("gdiplus\GdipCreateLineBrushFromRect", "Ptr", botRect.Ptr, "UInt", 0x00FFFFFF, "UInt", 0x20B8E8FF, "Int", 1, "Int", 3, "Ptr*", &botBr := 0)
        DllCall("gdiplus\GdipFillRectangle", "Ptr", g, "Ptr", botBr, "Float", 0, "Float", ph - botH, "Float", pw, "Float", botH)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", botBr)
        DllCall("gdiplus\GdipResetClip", "Ptr", g)

        ; 4. Prismatic rainbow light-scattering dispersion rim (6-stop physical spectrum!)
        ;    Outer chromatic bloom (soft rainbow scatter) + crisp specular glass edge
        bRect := Buffer(16, 0)
        NumPut("Float", 0, bRect, 0), NumPut("Float", 0, bRect, 4)
        NumPut("Float", pw, bRect, 8), NumPut("Float", ph, bRect, 12)
        DllCall("gdiplus\GdipCreateLineBrushFromRect", "Ptr", bRect.Ptr, "UInt", 0xCCFFFFFF, "UInt", 0x88FFFFFF, "Int", 2, "Int", 3, "Ptr*", &prismBrush := 0)
        cols := Buffer(24, 0), pos := Buffer(24, 0)
        NumPut("UInt", 0xC8FFFFFF, cols, 0)   ; bright white specular corner
        NumPut("UInt", 0xB870F4FF, cols, 4)   ; iridescent cyan
        NumPut("UInt", 0xA8C894FF, cols, 8)   ; lavender-violet
        NumPut("UInt", 0xA8FF8AE2, cols, 12)  ; prismatic rose/magenta
        NumPut("UInt", 0xB0FFE28A, cols, 16)  ; warm gold caustic
        NumPut("UInt", 0xB88CF7FF, cols, 20)  ; icy cyan exit highlight
        NumPut("Float", 0.00, pos, 0)
        NumPut("Float", 0.22, pos, 4)
        NumPut("Float", 0.44, pos, 8)
        NumPut("Float", 0.66, pos, 12)
        NumPut("Float", 0.84, pos, 16)
        NumPut("Float", 1.00, pos, 20)
        DllCall("gdiplus\GdipSetLinePresetBlend", "Ptr", prismBrush, "Ptr", cols.Ptr, "Ptr", pos.Ptr, "Int", 6)

        ; Soft outer chromatic dispersion halo (clipped cleanly on large cards)
        if (!onCard && pw >= 60 && ph >= 32) {
            innerRim := _GdipBuildRoundedPath(inset + 1.4 * dpi, inset + 1.4 * dpi, Max(2.0, pw - inset * 2.0 - 2.8 * dpi), Max(2.0, ph - inset * 2.0 - 2.8 * dpi), Max(1.0, pr - 1.2 * dpi))
            DllCall("gdiplus\GdipCreatePen2", "Ptr", prismBrush, "Float", 2.6 * dpi, "Int", 2, "Ptr*", &bloomPen := 0)
            DllCall("gdiplus\GdipDrawPath", "Ptr", g, "Ptr", bloomPen, "Ptr", innerRim)
            DllCall("gdiplus\GdipDeletePen", "Ptr", bloomPen)
            DllCall("gdiplus\GdipDeletePath", "Ptr", innerRim)
        }

        ; Crisp outer prismatic specular border
        DllCall("gdiplus\GdipCreatePen2", "Ptr", prismBrush, "Float", Max(1.3 * dpi, sp), "Int", 2, "Ptr*", &rimPen := 0)
        DllCall("gdiplus\GdipDrawPath", "Ptr", g, "Ptr", rimPen, "Ptr", path)
        DllCall("gdiplus\GdipDeletePen", "Ptr", rimPen)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", prismBrush)

        ; Razor-sharp top white specular catchlight
        if (pw > 28 && ph > 14) {
            DllCall("gdiplus\GdipCreatePen1", "UInt", 0x7AFFFFFF, "Float", 1.1 * dpi, "Int", 2, "Ptr*", &hiPen := 0)
            DllCall("gdiplus\GdipDrawLine", "Ptr", g, "Ptr", hiPen, "Float", pr * 0.85, "Float", 1.4 * dpi, "Float", pw - pr * 0.85, "Float", 1.4 * dpi)
            DllCall("gdiplus\GdipDeletePen", "Ptr", hiPen)
        }
    } else {
        DllCall("gdiplus\GdipCreateSolidFill", "UInt", HexToArgb(fillHex, alpha), "Ptr*", &brush := 0)
        DllCall("gdiplus\GdipFillPath", "Ptr", g, "Ptr", brush, "Ptr", path)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)

        if (strokeHex != "" && strokePx > 0) {
            DllCall("gdiplus\GdipCreatePen1", "UInt", HexToArgb(strokeHex, 204), "Float", sp, "Int", 2, "Ptr*", &pen := 0)
            DllCall("gdiplus\GdipDrawPath", "Ptr", g, "Ptr", pen, "Ptr", path)
            DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
        }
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

    isLiquid := (pal.backdrop = "Liquid Glass")
    rad := (radiusOverride >= 0) ? radiusOverride : pal.radius
    if (hero)
        rad := Min(20, rad + 2)
    useShadow := (pal.cardStyle = "Elevated") ? (hero ? CARD_SHADOW_PX + 1.0 : CARD_SHADOW_PX) : 0
    useSheen := (pal.cardStyle = "Elevated")
    strokeHex := hero ? MixHex(pal.outline, pal.accent, 0.35) : pal.outline
    glassAlpha := hero ? 0xB2 : 0x9C
    glassHbm := CreateGlassRectHBitmap(x, y, w, h, rad, pal.surface, strokeHex, hero ? 1.2 : 1.0, glassAlpha, isLiquid)
    hbm := glassHbm ? glassHbm : CreateGradientRectHBitmap(w, h, rad, pal.surface, pal.surfaceBot, strokeHex, hero ? 1.2 : 1.0, pal.bg, useShadow, useSheen)
    bgPic := guiObj.AddPicture("x" x " y" y " w" w " h" h " Disabled", "HBITMAP:" hbm)
    DllCall("SetWindowPos", "Ptr", bgPic.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)

    if (title != "") {
        barColor := hero ? pal.accent : MixHex(pal.subText, pal.outline, 0.35)
        barHbm := CreateRoundedRectHBitmap(hero ? 3 : 2, 13, 0, barColor, "", 0, barColor)
        guiObj.AddPicture("x" (x + 13) " y" (y + 12) " w" (hero ? 3 : 2) " h13 Disabled", "HBITMAP:" barHbm)
        titleColor := hero ? pal.text : pal.subText
        guiObj.SetFont((hero ? "s10 w600 q5 c" : "s9 w600 q5 c") titleColor, UI_FONT)
        tw := (titleWidth > 0) ? titleWidth : (w - 36)
        bgOpt := (glassHbm || isLiquid) ? "+BackgroundTrans" : ("+Background" pal.surface)
        guiObj.AddText("x" (x + 22) " y" (y + 10) " w" tw " h19 +0x80 " bgOpt, title)
    }
    guiObj.SetFont("s9 norm q5 cDefault", UI_FONT)
    return bgPic
}

AddMaterialEdit(guiObj, x, y, w, h, defaultText := "", extraOpts := "", pal := "", parentBg := "") {
    static H_PAD := 7
    static V_PAD := 3

    if (!IsObject(pal))
        pal := GetMaterialPalette()

    pBg := (parentBg != "") ? NormalizeHexColor(parentBg) : pal.surface
    rad := Min(pal.radius, 8)
    if (IsGlassThemeActive(pal)) {
        EnsureGdipToken()
        dpi := A_ScreenDPI / 96.0
        pw := Max(2, Round(w * dpi)), ph := Max(2, Round(h * dpi))
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", pw, "Int", ph, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &bmp := 0)
        DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &gfx := 0)
        DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", gfx, "Int", 4)
        _GdipFillCardBacking(gfx, x, y, pw, ph, pal, pBg)
        _GdipFillGradStrokeRounded(gfx, 0.8 * dpi, 0.8 * dpi, pw - 1.6 * dpi, ph - 1.6 * dpi, rad * dpi, pal.inputBg, pal.inputBg, pal.outline, 1.0 * dpi)
        DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", bmp, "Ptr*", &boxHbm := 0, "UInt", 0)
        DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gfx)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
    } else {
        boxHbm := CreateRoundedRectHBitmap(w, h, rad, pal.inputBg, pal.outline, 1.0, pBg)
    }
    guiObj.AddPicture("x" x " y" y " w" w " h" h " Disabled", "HBITMAP:" boxHbm)

    guiObj.SetFont("s9 norm q5 c" pal.text, UI_FONT)
    editCtrl := guiObj.AddEdit("x" (x + H_PAD) " y" (y + V_PAD) " w" (w - H_PAD * 2) " h" (h - V_PAD * 2) " -E0x200 -Border -Tabstop " extraOpts, defaultText)
    guiObj.SetFont("s9 norm q5 cDefault", UI_FONT)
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
    static MA_NOACTIVATE := 3
    rootHwnd := DllCall("GetAncestor", "Ptr", msgHwnd, "UInt", 2, "Ptr")
    if (!guarded.Has(rootHwnd))
        return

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

    ; If Roblox is currently focused, let the click hit StockFisch tabs/switches/buttons
    ; WITHOUT activating StockFisch (MA_NOACTIVATE) so Roblox never loses focus or WASD.
    ; Unlike WS_EX_NOACTIVATE, this preserves taskbar icon, DWM, and Streamproof visibility.
    robExe := (IsSet(ROBLOX_INSTANCE) && ROBLOX_INSTANCE != "") ? ROBLOX_INSTANCE : "RobloxPlayerBeta.exe"
    if (WinActive("ahk_exe " robExe))
        return MA_NOACTIVATE
}

_OnGuardedLButtonDown(guarded, msgHwnd) {
    rootHwnd := DllCall("GetAncestor", "Ptr", msgHwnd, "UInt", 2, "Ptr")
    if (!guarded.Has(rootHwnd))
        return
    if (_IsTextInputHwnd(msgHwnd))
        return
    ; Only clear internal control focus if StockFisch is actually active (never steal focus from Roblox).
    if (WinActive("ahk_id " rootHwnd))
        ClearGuiInputFocus(guarded[rootHwnd].gui, guarded[rootHwnd].sink)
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

    if (IsGlassThemeActive(pal)) {
        EnsureGdipToken()
        dpi := A_ScreenDPI / 96.0
        pw := Max(2, Round(18 * dpi)), ph := Max(2, Round(18 * dpi))
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", pw, "Int", ph, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &bmp := 0)
        DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &gfx := 0)
        DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", gfx, "Int", 4)
        _GdipFillCardBacking(gfx, x, y, pw, ph, pal, pal.surface)
        _GdipFillRoundedArgb(gfx, 0.5 * dpi, 0.5 * dpi, pw - 1.0 * dpi, ph - 1.0 * dpi, (ph - 1.0 * dpi) * 0.49, HexToArgb(pal.tonal, 220))
        DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", bmp, "Ptr*", &hbm := 0, "UInt", 0)
        DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gfx)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
    } else {
        hbm := CreateRoundedRectHBitmap(18, 18, 9, pal.tonal, "", 0, pal.surface)
    }
    guiObj.AddPicture("x" x " y" y " w18 h18", "HBITMAP:" hbm)
    guiObj.SetFont("s8 w600 q5 c" pal.accent, UI_FONT)
    lbl := guiObj.AddText("x" x " y" y " w18 h18 +0x200 +0x80 Center +BackgroundTrans", "?")
    guiObj.SetFont("s9 norm q5 cDefault", UI_FONT)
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

        guiObj.SetFont("s11 bold c" this.pal.text, UI_FONT)
        guiObj.AddText("x" (x + 38) " y" (y + 7) " w96 h22 +0x80 +BackgroundTrans", title)

        verX := x + 138
        verW := Max(56, Min(116, StrLen(versionText) * 7 + 14))
        verHbm := CreateRoundedRectHBitmap(verW, 18, 9, this.pal.tonal, "", 0, topHex)
        guiObj.AddPicture("x" verX " y" (y + 10) " w" verW " h18 Disabled", "HBITMAP:" verHbm)
        guiObj.SetFont("s8 bold c" this.pal.accent, UI_FONT)
        guiObj.AddText("x" verX " y" (y + 10) " w" verW " h18 +0x200 Center +BackgroundTrans", versionText)

        pillX := x + w - PILL_W - 10
        pillY := y + 7
        this.pillW := PILL_W
        this.pillH := PILL_H
        this.pillBg := MixHex(topHex, this.pal.surface, 0.5)
        pHbm := CreateRoundedRectHBitmap(PILL_W, PILL_H, 12, this.pal.inputBg, this.pal.outline, 1.0, this.pillBg)
        this.pillPic := guiObj.AddPicture("x" pillX " y" pillY " w" PILL_W " h" PILL_H " Disabled", "HBITMAP:" pHbm)
        guiObj.SetFont("s8 bold c" this.pal.subText, UI_FONT)
        this.pillTxt := guiObj.AddText("x" (pillX + 6) " y" pillY " w" (PILL_W - 12) " h" PILL_H " +0x200 +0x80 Center +BackgroundTrans", "Waiting...")
        guiObj.SetFont("s9 norm cDefault", UI_FONT)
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
        this.pillTxt.SetFont("s8 bold c" col, UI_FONT)
        this.pillTxt.Value := badgeText
    }
}

class MaterialProgressBar {
    __New(guiObj, x, y, w, h := 8, parentBg := "", pal := "") {
        this.pal := IsObject(pal) ? pal : GetMaterialPalette()
        this.parentBg := (parentBg != "") ? NormalizeHexColor(parentBg) : this.pal.surface
        this.x := x
        this.y := y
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
        if (IsGlassThemeActive(this.pal))
            _GdipFillCardBacking(gfx, this.x, this.y, pw, ph, this.pal, this.parentBg)
        else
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
        this.x := x
        this.y := y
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
        if (IsGlassThemeActive(this.pal))
            _GdipFillCardBacking(gfx, this.x, this.y, w, h, this.pal, this.parentBg)
        else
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
            guiObj.SetFont("s9 bold c" this.pal.subText, UI_FONT)
            txt := guiObj.AddText("x" tx " y" ty " w" tw " h" th " +0x200 +0x80 Center +BackgroundTrans", labels[idx])
            guiObj.SetFont("s9 norm cDefault", UI_FONT)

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
        p.txt.SetFont((active ? "s9 bold c" : "s9 norm c") (active ? this.pal.text : this.pal.subText), UI_FONT)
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

; Top bar for sidebar-layout windows: page title on left, optional active-mode reset pill
; in the middle, and live Roblox connection status pill on the right.
class MaterialTopBar {
    __New(guiObj, x, y, w, initialTitle := "Home", pal := "", onModeReset := "") {
        static HDR_H := 38
        static PILL_W := 134
        static PILL_H := 24
        static MODE_W := 162
        static MODE_H := 24

        this.gui := guiObj
        this.pal := IsObject(pal) ? pal : GetMaterialPalette()
        this.onModeReset := onModeReset
        this.lastText := ""
        this.lastColor := ""
        this.lastMode := "__INIT__"

        isLiquid := (this.pal.backdrop = "Liquid Glass")
        topHex := MixHex(this.pal.surface, this.pal.accent, this.pal.backdrop = "Accent Glow" ? 0.10 : 0.03)
        glassHbm := CreateGlassRectHBitmap(x, y, w, HDR_H, Min(this.pal.radius, 12), topHex, this.pal.outline, 1.0, 0x94, isLiquid)
        hbm := glassHbm ? glassHbm : CreateGradientRectHBitmap(w, HDR_H, Min(this.pal.radius, 11), topHex, this.pal.surface, this.pal.outline, 1.0, this.pal.bg, 1.5, true)
        bgPic := guiObj.AddPicture("x" x " y" y " w" w " h" HDR_H " Disabled", "HBITMAP:" hbm)
        DllCall("SetWindowPos", "Ptr", bgPic.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)

        this.barBg := MixHex(topHex, this.pal.surface, 0.5)
        guiObj.SetFont("s11 w600 q5 c" this.pal.text, UI_FONT)
        this.titleTxt := guiObj.AddText("x" (x + 14) " y" (y + 8) " w176 h22 +0x80 +BackgroundTrans", initialTitle)

        ; Active non-fishing mode pill (hidden when normal fishing is active)
        modeX := x + w - PILL_W - MODE_W - 18
        modeY := y + 7
        this.modeX := modeX
        this.modeY := modeY
        this.modeW := MODE_W
        this.modeH := MODE_H
        mHbm := this._RenderPill(modeX, modeY, MODE_W, MODE_H, MixHex(this.barBg, "FFB347", 0.22), "FFB347")
        this.modePic := guiObj.AddPicture("x" modeX " y" modeY " w" MODE_W " h" MODE_H " Hidden", "HBITMAP:" mHbm)
        guiObj.SetFont("s8 w600 q5 cFFB347", UI_FONT)
        this.modeTxt := guiObj.AddText("x" (modeX + 6) " y" modeY " w" (MODE_W - 12) " h" MODE_H " +0x200 +0x80 Center +BackgroundTrans Hidden", "")
        if (IsObject(onModeReset)) {
            this.modePic.OnEvent("Click", (*) => onModeReset())
            this.modeTxt.OnEvent("Click", (*) => onModeReset())
        }

        pillX := x + w - PILL_W - 10
        pillY := y + 7
        this.pillX := pillX
        this.pillY := pillY
        this.pillW := PILL_W
        this.pillH := PILL_H
        pHbm := this._RenderPill(pillX, pillY, PILL_W, PILL_H, this.pal.inputBg, this.pal.outline)
        this.pillPic := guiObj.AddPicture("x" pillX " y" pillY " w" PILL_W " h" PILL_H " Disabled", "HBITMAP:" pHbm)
        guiObj.SetFont("s8 w600 q5 c" this.pal.subText, UI_FONT)
        this.pillTxt := guiObj.AddText("x" (pillX + 6) " y" pillY " w" (PILL_W - 12) " h" PILL_H " +0x200 +0x80 Center +BackgroundTrans", "Waiting...")
        guiObj.SetFont("s9 norm q5 cDefault", UI_FONT)
    }

    _RenderPill(px, py, pw, ph, fillHex, strokeHex) {
        if (!IsGlassThemeActive(this.pal))
            return CreateRoundedRectHBitmap(pw, ph, 12, fillHex, strokeHex, 1.0, this.barBg)
        EnsureGdipToken()
        dpi := A_ScreenDPI / 96.0
        bw := Max(2, Round(pw * dpi)), bh := Max(2, Round(ph * dpi))
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", bw, "Int", bh, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &bmp := 0)
        DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &gfx := 0)
        DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", gfx, "Int", 4)
        _GdipFillCardBacking(gfx, px, py, bw, bh, this.pal, this.barBg)
        _GdipFillGradStrokeRounded(gfx, 0.8 * dpi, 0.8 * dpi, bw - 1.6 * dpi, bh - 1.6 * dpi, (bh - 1.6 * dpi) * 0.49, fillHex, fillHex, strokeHex, 1.0 * dpi)
        DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", bmp, "Ptr*", &hbm := 0, "UInt", 0)
        DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gfx)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
        return hbm
    }

    SetPageTitle(title) {
        SetTransLabelText(this.titleTxt, title)
    }

    SetActiveMode(modeLabel := "") {
        if (modeLabel = this.lastMode)
            return
        this.lastMode := modeLabel
        show := (modeLabel != "")
        this.modePic.Visible := show
        this.modeTxt.Visible := show
        if (show)
            SetTransLabelText(this.modeTxt, modeLabel "  ×")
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
        pHbm := this._RenderPill(this.pillX, this.pillY, this.pillW, this.pillH, this.pal.inputBg, stroke)
        this.pillPic.Value := "HBITMAP:" pHbm
        this.pillTxt.SetFont("s8 w600 q5 c" col, UI_FONT)
        SetTransLabelText(this.pillTxt, badgeText)
    }
}

; Vertical sidebar navigation with the same UseTab / Choose / Untrack API as MaterialTabs.
class MaterialSidebar {
    __New(guiObj, w, h, title, versionText, labels, pal := "", onChange := "", footerText := "") {
        static ITEM_X := 10
        static ITEM_H := 34
        static ITEM_GAP := 4
        static NAV_TOP := 78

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
        this.railW := w
        this.railH := h

        isLiquid := (this.pal.backdrop = "Liquid Glass")
        glassHbm := IsGlassThemeActive(this.pal) ? _RenderSidebarSlice(0, 0, w, h, this.pal, false) : 0
        railHbm := glassHbm ? glassHbm : CreateGradientRectHBitmap(w, h, 0, this.pal.surfaceAlt, this.pal.surfaceBot, "", 0, this.pal.bg, 0, false)
        this.railPic := guiObj.AddPicture("x0 y0 w" w " h" h " Disabled", "HBITMAP:" railHbm)
        DllCall("SetWindowPos", "Ptr", this.railPic.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)

        divHbm := CreateRoundedRectHBitmap(1, h, 0, isLiquid ? MixHex(this.pal.text, this.pal.outline, 0.55) : this.pal.outline, "", 0, this.pal.bg)
        this.divPic := guiObj.AddPicture("x" w " y0 w1 h" h " Disabled", "HBITMAP:" divHbm)

        ; Brand lockup
        iconPath := A_ScriptDir "\images\StockFisch.png"
        if FileExist(iconPath)
            guiObj.AddPicture("x14 y16 w24 h24 +BackgroundTrans", "HBITMAP:" LoadHQBitmap(iconPath, 24, 24))
        guiObj.SetFont("s11 w600 q5 c" this.pal.text, UI_FONT)
        guiObj.AddText("x44 y14 w100 h20 +0x80 +BackgroundTrans", title)
        guiObj.SetFont("s8 norm q5 c" this.pal.subText, UI_FONT)
        guiObj.AddText("x44 y35 w100 h16 +0x80 +BackgroundTrans", versionText)

        sepHbm := CreateRoundedRectHBitmap(w - 24, 1, 0, this.pal.outline, "", 0, this.pal.surfaceAlt)
        guiObj.AddPicture("x12 y62 w" (w - 24) " h1 Disabled", "HBITMAP:" sepHbm)

        itemW := w - ITEM_X * 2
        Loop labels.Length {
            idx := A_Index
            iy := NAV_TOP + (idx - 1) * (ITEM_H + ITEM_GAP)
            this.tabControls.Push([])

            pillHbm := IsGlassThemeActive(this.pal) ? _RenderSidebarSlice(ITEM_X, iy, itemW, ITEM_H, this.pal, false) : CreateRoundedRectHBitmap(itemW, ITEM_H, Min(this.pal.radius, 8), this.pal.surfaceAlt, "", 0, this.pal.surfaceAlt)
            pic := guiObj.AddPicture("x" ITEM_X " y" iy " w" itemW " h" ITEM_H, "HBITMAP:" pillHbm)
            guiObj.SetFont("s9 norm q5 c" this.pal.subText, UI_FONT)
            txt := guiObj.AddText("x" (ITEM_X + 14) " y" iy " w" (itemW - 18) " h" ITEM_H " +0x200 +0x80 +BackgroundTrans", labels[idx])
            guiObj.SetFont("s9 norm q5 cDefault", UI_FONT)

            this.pills.Push({ pic: pic, txt: txt, x: ITEM_X, y: iy, w: itemW, h: ITEM_H })
            this.pillStates.Push(false)
            pic.OnEvent("Click", this._MakeTabClick(idx))
            txt.OnEvent("Click", this._MakeTabClick(idx))
            RegisterHoverTarget(txt.Hwnd, this._MakePillHover(idx, true), this._MakePillHover(idx, false))
        }

        guiObj.SetFont("s8 norm q5 c" this.pal.subText, UI_FONT)
        this.footerTxt := guiObj.AddText("x12 y" (h - 28) " w" (w - 24) " h18 Center +0x80 +BackgroundTrans", footerText)
        guiObj.SetFont("s9 norm q5 cDefault", UI_FONT)
        this._SnapshotExistingControls()
    }

    Value => this._val
    SetFooter(text) {
        SetTransLabelText(this.footerTxt, text)
    }

    _MakeTabClick(idx) => (*) => this.Choose(idx)
    _MakePillHover(idx, entering) => (*) => this._OnPillHover(idx, entering)

    _OnPillHover(idx, entering) {
        if (this.pillStates[idx])
            return
        p := this.pills[idx]
        if (IsGlassThemeActive(this.pal)) {
            hbm := _RenderSidebarSlice(p.x, p.y, p.w, p.h, this.pal, entering)
        } else {
            fill := entering ? MixHex(this.pal.surfaceAlt, this.pal.text, 0.08) : this.pal.surfaceAlt
            hbm := CreateRoundedRectHBitmap(p.w, p.h, Min(this.pal.radius, 8), fill, "", 0.0, this.pal.surfaceAlt)
        }
        p.pic.Value := "HBITMAP:" hbm
        p.txt.Redraw()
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
            hbm := _RenderActiveSidebarPill(p.x, p.y, p.w, p.h, Min(this.pal.radius, 8), this.pal)
        } else if (IsGlassThemeActive(this.pal)) {
            hbm := _RenderSidebarSlice(p.x, p.y, p.w, p.h, this.pal, false)
        } else {
            hbm := CreateRoundedRectHBitmap(p.w, p.h, Min(this.pal.radius, 8), this.pal.surfaceAlt, "", 0.0, this.pal.surfaceAlt)
        }
        p.pic.Value := "HBITMAP:" hbm
        p.txt.SetFont((active ? "s9 w600 q5 c" : "s9 norm q5 c") (active ? this.pal.text : this.pal.subText), UI_FONT)
        p.txt.Redraw()
    }
}

_GdipFillSidebarBacking(gfx, x, y, pw, ph, pal) {
    global g_ThemeBgBmp, g_ThemeBgBlurBmp
    hasWall := (IsSet(g_ThemeBgBmp) && g_ThemeBgBmp)
    if (!hasWall) {
        DllCall("gdiplus\GdipGraphicsClear", "Ptr", gfx, "UInt", HexToArgb(pal.surfaceAlt, 255))
        return
    }
    dpi := A_ScreenDPI / 96.0
    px := Round(x * dpi), py := Round(y * dpi)
    isLiquid := (pal.backdrop = "Liquid Glass")
    src := (isLiquid && IsSet(g_ThemeBgBlurBmp) && g_ThemeBgBlurBmp) ? g_ThemeBgBlurBmp : g_ThemeBgBmp
    DllCall("gdiplus\GdipDrawImageRectRectI", "Ptr", gfx, "Ptr", src, "Int", 0, "Int", 0, "Int", pw, "Int", ph, "Int", px, "Int", py, "Int", pw, "Int", ph, "Int", 2, "Ptr", 0, "Ptr", 0, "Ptr", 0)
    alpha := isLiquid ? 0x74 : 0xB4
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", HexToArgb(pal.surfaceAlt, alpha), "Ptr*", &tint := 0)
    DllCall("gdiplus\GdipFillRectangle", "Ptr", gfx, "Ptr", tint, "Float", 0, "Float", 0, "Float", pw, "Float", ph)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", tint)
}

_RenderSidebarSlice(x, y, w, h, pal, hovered := false) {
    EnsureGdipToken()
    dpi := A_ScreenDPI / 96.0
    pw := Max(2, Round(w * dpi)), ph := Max(2, Round(h * dpi))
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", pw, "Int", ph, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &bmp := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &gfx := 0)
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", gfx, "Int", 4)
    _GdipFillSidebarBacking(gfx, x, y, pw, ph, pal)
    if (hovered) {
        r := (pal.backdrop = "Liquid Glass") ? (ph * 0.48) : (Min(pal.radius, 8) * dpi)
        _GdipFillRoundedArgb(gfx, 0.5, 0.5, pw - 1.0, ph - 1.0, r, 0x26FFFFFF)
    }
    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", bmp, "Ptr*", &hbm := 0, "UInt", 0)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gfx)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
    return hbm
}

_RenderActiveSidebarPill(x, y, w, h, r, pal) {
    static GDIP_PIXELFORMAT_ARGB := 0x26200A
    static GDIP_SMOOTHING_AA := 4

    EnsureGdipToken()
    dpi := A_ScreenDPI / 96.0
    pw := Max(2, Round(w * dpi))
    ph := Max(2, Round(h * dpi))
    isLiquid := (pal.backdrop = "Liquid Glass")
    pr := isLiquid ? (ph * 0.48) : (r * dpi)

    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", pw, "Int", ph, "Int", 0, "Int", GDIP_PIXELFORMAT_ARGB, "Ptr", 0, "Ptr*", &bmp := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &gfx := 0)
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", gfx, "Int", GDIP_SMOOTHING_AA)
    if (IsGlassThemeActive(pal))
        _GdipFillSidebarBacking(gfx, x, y, pw, ph, pal)
    else
        DllCall("gdiplus\GdipGraphicsClear", "Ptr", gfx, "UInt", HexToArgb(pal.surfaceAlt, 255))

    topCol := isLiquid ? MixHex(pal.tonal, "FFFFFF", 0.22) : MixHex(pal.tonal, pal.accent, 0.14)
    _GdipFillGradStrokeRounded(gfx, 0.8 * dpi, 0.8 * dpi, pw - 1.6 * dpi, ph - 1.6 * dpi, pr, topCol, pal.tonal, isLiquid ? "8CF0FF" : MixHex(pal.accent, pal.outline, 0.45), 1.1 * dpi, true)
    ; Crisp left accent pill
    barW := Max(3.0, 3.0 * dpi)
    barH := Round(ph * 0.48)
    _GdipFillRoundedArgb(gfx, (isLiquid ? 6.0 : 3.0) * dpi, (ph - barH) / 2.0, barW, barH, barW / 2.0, HexToArgb(pal.accent, 255))

    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", bmp, "Ptr*", &hbm := 0, "UInt", 0)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", gfx)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
    return hbm
}
