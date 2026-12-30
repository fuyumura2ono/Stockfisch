; ============================================================================
;  StockFisch — Background Mode Dialog (ViGEmBus Virtual Xbox 360 Controller)
;  SPDX-License-Identifier: AGPL-3.0-only
; ============================================================================
#Requires AutoHotkey v2.0

global BgModePanel := 0

OpenBackgroundMode(*) {
    global BgModePanel, APPEARANCE
    if BgModePanel {
        try BgModePanel.win.Show()
        return
    }

    pal := GetMaterialPalette(APPEARANCE)
    g := Gui("+AlwaysOnTop", "StockFisch | Background Mode")
    g.BackColor := "0x" pal.bg
    ApplyMaterialWindowChrome(g, pal)
    bgFocusSink := InstallSafeFocusGuard(g)
    g.SetFont("s9 c" pal.text, "Segoe UI")

    MaterialCard(g, 12, 10, 416, 186, "Background Mode (Virtual Xbox Controller)", pal, -1, -1, true)
    vigemSw := MaterialSwitch(g, 26, 40, IsViGEmModeEnabled() ? 1 : 0, pal.surface, pal)
    g.AddText("x68 y41 w196 h18 +0x80 c" pal.text " +Background" pal.surface, "Enable Background Fishing").SetFont("s9 bold")
    vigemDrvTxt := g.AddText("x268 y42 w146 h18 Right +0x80 c" pal.accent " +Background" pal.surface, "")
    vigemDrvTxt.SetFont("s8 bold")

    vigemInstBtn := button(g, "Install Driver", 26, 72, {w: 122, h: 26, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    vigemTestBtn := button(g, "Test Pad", 158, 72, {w: 122, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    closeBtn := button(g, "Close", 290, 72, {w: 124, h: 26, variant: "outlined", bg: pal.surface, textColor: pal.text, parentBg: pal.surface, fontSize: 9})

    g.AddText("x26 y108 w388 h78 +0x80 c" pal.subText " +Background" pal.surface,
        "Works on Windows Home & Pro via Nefarius ViGEmBus (virtual Xbox 360 pad).`n"
        . "Cover Roblox with Chrome/Discord (do NOT minimize Roblox) and press F1.`n"
        . "Auto-plugs on F1 start and auto-unplugs on stop so normal keys stay clean.`n"
        . "Needs Memory Mode. Mouse-only rods (Stellarwave/Bellona) need Roblox in front."
    ).SetFont("s8")

    refreshStatus(*) {
        drvOk := IsViGEmDriverInstalled()
        vigemDrvTxt.Value := drvOk ? "Driver: Installed" : "Driver: Missing"
    }

    onViGEmToggle(ctrl, *) {
        wantOn := ctrl.Value ? 1 : 0
        if (wantOn && IsNoMemoryModeEnabled()) {
            ctrl.Value := 0
            MsgBox("Background Mode reads Roblox memory while Chrome covers Roblox.`n`nTurn OFF No-Mem first.", "Background Mode", "Iconi 0x40000")
            return
        }
        if (wantOn && !IsViGEmDriverInstalled()) {
            if (!InstallViGEmBusDriver()) {
                ctrl.Value := 0
                refreshStatus()
                return
            }
        }
        SetViGEmModeEnabled(wantOn)
        refreshStatus()
    }

    onViGEmInstall(*) {
        InstallViGEmBusDriver()
        refreshStatus()
    }

    onViGEmTest(*) {
        TestViGEmController()
        refreshStatus()
    }

    onClose(*) {
        BgModePanel := 0
        g.Destroy()
    }

    vigemSw.OnEvent("Click", onViGEmToggle)
    vigemInstBtn.OnEvent("Click", onViGEmInstall)
    vigemTestBtn.OnEvent("Click", onViGEmTest)
    closeBtn.OnEvent("Click", onClose)
    g.OnEvent("Close", onClose)
    g.OnEvent("Escape", onClose)

    BgModePanel := {win: g}
    ApplyMaterialControlThemes(g, pal)
    refreshStatus()
    g.Show("w440 h208")
    ClearGuiInputFocus(g, bgFocusSink, true)
    ApplyStreamproofToHwnd(g.Hwnd)
}
