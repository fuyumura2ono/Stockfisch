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
#Include Components\Material.ahk
#Include Components\Border.ahk
#Include Components\Button.ahk
#Include Components\InfoPopup.ahk
#Include Dialogs\AddMutationDialog.ahk
#Include Dialogs\ConfigDialogs.ahk

GetGui() {
    global FULL_VER, APPEARANCE, SETTINGS, HeaderBar

    pal := GetMaterialPalette(APPEARANCE)
    Border.DefaultColor := "0x" pal.outline
    button.DefaultTextColor := "0x" pal.text
    button.DefaultBg := "0x" pal.accent

    onTop := APPEARANCE.Has("always_on_top") ? (APPEARANCE["always_on_top"] ? 1 : 0) : 1
    opacityPct := APPEARANCE.Has("window_opacity") ? APPEARANCE["window_opacity"] : 100

    mg := Gui(onTop ? "+AlwaysOnTop" : "")
    mg.BackColor := "0x" pal.bg
    mg.Title := "StockFisch | " FULL_VER
    mg.SetFont(, "Segoe UI")
    SetGuiIcons(mg, pal)
    ApplyMaterialWindowChrome(mg, pal)

    global g_ThemeBgPic := 0, g_ThemeBgBmp := 0
    static themeBgMap := Map(
        "Toradora", "images\toradora_bg.png",
        "Toradora Classic", "images\toradora_classic_bg.png",
        "Homura", "images\homura_bg.png"
    )
    curTheme := SETTINGS.Has("last_theme") ? SETTINGS["last_theme"] : ""
    if (curTheme = "Madoka") {
        curTheme := "Homura"
        SETTINGS["last_theme"] := "Homura"
    }
    if (themeBgMap.Has(curTheme)) {
        bgPath := A_ScriptDir "\" themeBgMap[curTheme]
        if FileExist(bgPath) {
            EnsureGdipToken()
            DllCall("gdiplus\GdipCreateBitmapFromFile", "WStr", bgPath, "Ptr*", &bgBmp := 0)
            g_ThemeBgBmp := bgBmp
            g_ThemeBgPic := mg.AddPicture("x0 y0 w504 h640 +0x4000000", bgPath)
        }
    }

    global g_MainFocusSink := InstallSafeFocusGuard(mg)
    HeaderBar := MaterialHeader(mg, 12, 8, 480, "StockFisch", FULL_VER, pal)
    fitTab := (ctrl, *) => FitMainTab(mg, ctrl)
    MainTab := MaterialTabs(mg, 12, 52, 480, ["Home", "Appraise", "More", "Webhook", "Settings", "Changes", "Credits"], pal, fitTab, [54, 77, 54, 72, 77, 69, 69])
    global g_MainGui := mg, g_MainTab := MainTab, g_MemOnlyControls := []
    BuildHomeTab(mg, pal, MainTab)
    BuildAppraiseTab(mg, pal, MainTab)
    BuildMoreFeaturesTab(mg, pal, MainTab)
    BuildWebhookTab(mg, pal, MainTab)
    BuildSettingsTab(mg, pal, MainTab)
    BuildChangelogTab(mg, pal, MainTab)
    BuildCreditsTab(mg, pal, MainTab)

    MainTab.UseTab(0)
    if (IsSet(g_ThemeBgPic) && g_ThemeBgPic)
        DllCall("SetWindowPos", "Ptr", g_ThemeBgPic.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)
    ApplyMaterialControlThemes(mg, pal)
    winPos := ClampWindowPos(504, 640, 1080, 70)
    mg.Show("NoActivate w504 h640 x" winPos.x " y" winPos.y)
    ApplyGuiOpacity(mg, opacityPct, pal)
    ApplyStreamproofToHwnd(mg.Hwnd)
    SyncMemOnlyControlsUi()
    UpdateRobloxUiState()
    UpdateMacroStatus("OFF", "---", "---")

    MainTab.Choose(1)
    if (SETTINGS.Has("just_updated") && SETTINGS["just_updated"]) {
        SETTINGS["just_updated"] := false
        SaveSettingsFile()
        MainTab.Choose(6)
    }
    ClearInputFocus(mg)

    mg.OnEvent("Close", (*) => ExitApp())
    mg.OnEvent("Size", OnMainGuiSize)
}

ClearInputFocus(guiObj) {
    global g_MainFocusSink
    sink := (IsSet(g_MainFocusSink) && IsObject(g_MainFocusSink)) ? g_MainFocusSink : ""
    ClearGuiInputFocus(guiObj, sink, true)
}

SetGuiIcons(mg, pal := "") {
    isDark := IsObject(pal) ? pal.isDark : true
    titleIconPath := A_ScriptDir "\images\StockFisch.png"
    taskIconPath  := A_ScriptDir "\images\StockFisch.png"
    prevDHW := A_DetectHiddenWindows
    DetectHiddenWindows(true)
    if FileExist(titleIconPath)
        SendMessage(0x0080, 0, LoadHQIcon(titleIconPath, 16), , "ahk_id " mg.Hwnd)
    if FileExist(taskIconPath)
        SendMessage(0x0080, 1, LoadHQIcon(taskIconPath, 32), , "ahk_id " mg.Hwnd)
    DetectHiddenWindows(prevDHW)
}

FitMainTab(mg, tabs) {
    global g_ThemeBgPic
    static heights := [640, 504, 791, 668, 704, 490, 512]
    if (DllCall("user32\IsIconic", "Ptr", mg.Hwnd, "Int"))
        return
    h := heights[tabs.Value]
    if (IsSet(g_ThemeBgPic) && g_ThemeBgPic)
        try g_ThemeBgPic.Move(0, 0, 504, h)
    mg.Show("NoActivate w504 h" h)
    ClearInputFocus(mg)
}

OnMainGuiSize(gObj, minMax, w, h) {
    static wasMinimized := false
    if (minMax = -1) {
        wasMinimized := true
        return
    }
    if (minMax = 0 && wasMinimized) {
        wasMinimized := false
        SetTimer(SyncMainGuiSizeAfterRestore, -30)
    }
}

SyncMainGuiSizeAfterRestore() {
    global Macro, APPEARANCE, g_MainGui, g_MainTab
    if (!IsSet(g_MainGui) || !g_MainGui || !IsSet(g_MainTab) || !g_MainTab)
        return
    isRunning := (IsSet(Macro) && Macro && Macro.cycleEnabled && Macro.phase != "OFF")
    if (APPEARANCE.Has("compact_while_running") && APPEARANCE["compact_while_running"] && isRunning)
        ApplyCompactMode(true)
    else
        FitMainTab(g_MainGui, g_MainTab)
}

ApplyCompactMode(running) {
    global g_MainGui, g_MainTab, APPEARANCE, g_ThemeBgPic
    if (!IsSet(g_MainGui) || !g_MainGui || !IsSet(g_MainTab) || !g_MainTab)
        return
    if (!APPEARANCE.Has("compact_while_running") || !APPEARANCE["compact_while_running"])
        return
    if (DllCall("user32\IsIconic", "Ptr", g_MainGui.Hwnd, "Int"))
        return
    if (running) {
        try g_MainTab.Choose(1, false)
        if (IsSet(g_ThemeBgPic) && g_ThemeBgPic)
            try g_ThemeBgPic.Move(0, 0, 504, 248)
        try g_MainGui.Show("NoActivate w504 h248")
    } else {
        try FitMainTab(g_MainGui, g_MainTab)
    }
}

SaveCompactWhileRunning(val) {
    global APPEARANCE, SETTINGS, Macro
    v := val ? 1 : 0
    APPEARANCE["compact_while_running"] := v
    SETTINGS["appearance"]["compact_while_running"] := v
    SaveSettingsFile()
    if (!v)
        ApplyCompactMode(false)
    else if (Macro.cycleEnabled && Macro.phase != "OFF")
        ApplyCompactMode(true)
}

IsStreamproofEnabled() {
    global APPEARANCE
    return APPEARANCE.Has("streamproof_enabled") && APPEARANCE["streamproof_enabled"] ? true : false
}

ApplyStreamproofToHwnd(hwnd) {
    if (!hwnd)
        return
    ; WDA_EXCLUDEFROMCAPTURE (0x11) hides the window from OBS, Discord screenshare, and screenshots.
    try DllCall("user32\SetWindowDisplayAffinity", "Ptr", hwnd, "UInt", IsStreamproofEnabled() ? 0x11 : 0x0)
}

SaveStreamproofEnabled(val) {
    global APPEARANCE, SETTINGS, g_MainGui, g_HuntTracker, g_Waypoints, g_TreasureMap, NoMemSettingsGui
    v := val ? 1 : 0
    APPEARANCE["streamproof_enabled"] := v
    SETTINGS["appearance"]["streamproof_enabled"] := v
    SaveSettingsFile()
    if (IsSet(g_MainGui) && g_MainGui)
        ApplyStreamproofToHwnd(g_MainGui.Hwnd)
    if (IsSet(NoMemSettingsGui) && IsObject(NoMemSettingsGui))
        ApplyStreamproofToHwnd(NoMemSettingsGui.Hwnd)
    for st in [g_HuntTracker, g_Waypoints, g_TreasureMap] {
        if (IsObject(st) && IsObject(st.gui))
            ApplyStreamproofToHwnd(st.gui.Hwnd)
    }
}

global g_NightVisionEnabled := false
global g_NightVisionOrigRamps := Map()

GetNightVisionDisplayDevices() {
    devices := []
    dd := Buffer(840, 0)
    NumPut("UInt", 840, dd, 0)
    idx := 0
    while DllCall("user32\EnumDisplayDevicesW", "Ptr", 0, "UInt", idx, "Ptr", dd.Ptr, "UInt", 0) {
        flags := NumGet(dd, 324, "UInt")
        if (flags & 1) { ; DISPLAY_DEVICE_ATTACHED_TO_DESKTOP
            devName := StrGet(dd.Ptr + 4, 32, "UTF-16")
            if (devName != "")
                devices.Push(devName)
        }
        idx += 1
    }
    return devices
}

SetNightVisionGamma(enable, swCtrl := 0) {
    global g_NightVisionEnabled, g_NightVisionOrigRamps

    if (!enable) {
        RestoreNightVisionGamma()
        return true
    }

    ramp := Buffer(1536, 0)
    Loop 256 {
        i := A_Index - 1
        val := Max(0, Min(65535, Round(Sqrt(i / 255.0) * 65535.0)))
        NumPut("UShort", val, ramp, i * 2)
        NumPut("UShort", val, ramp, (256 + i) * 2)
        NumPut("UShort", val, ramp, (512 + i) * 2)
    }

    applied := 0
    devices := GetNightVisionDisplayDevices()
    if (devices.Length = 0)
        devices := [""]

    for _, devName in devices {
        hdc := (devName != "")
            ? DllCall("gdi32\CreateDCW", "WStr", "DISPLAY", "WStr", devName, "Ptr", 0, "Ptr", 0, "Ptr")
            : DllCall("user32\GetDC", "Ptr", 0, "Ptr")
        if (!hdc)
            continue
        try {
            key := (devName != "") ? devName : "__PRIMARY__"
            if (!g_NightVisionOrigRamps.Has(key)) {
                orig := Buffer(1536, 0)
                if (DllCall("gdi32\GetDeviceGammaRamp", "Ptr", hdc, "Ptr", orig.Ptr))
                    g_NightVisionOrigRamps[key] := orig
            }
            if (DllCall("gdi32\SetDeviceGammaRamp", "Ptr", hdc, "Ptr", ramp.Ptr))
                applied += 1
        } finally {
            if (devName != "")
                DllCall("gdi32\DeleteDC", "Ptr", hdc)
            else
                DllCall("user32\ReleaseDC", "Ptr", 0, "Ptr", hdc)
        }
    }

    if (applied = 0) {
        g_NightVisionEnabled := false
        if (IsObject(swCtrl))
            try swCtrl.Value := 0
        MsgBox("Windows rejected the display gamma boost.`nIf Windows HDR is turned on in Display Settings, Windows disables gamma ramps.", "Night Vision (Gamma)", "Iconi 0x40000")
        return false
    }

    g_NightVisionEnabled := true
    return true
}

RestoreNightVisionGamma() {
    global g_NightVisionEnabled, g_NightVisionOrigRamps
    if (!g_NightVisionEnabled && g_NightVisionOrigRamps.Count = 0)
        return
    for key, orig in g_NightVisionOrigRamps {
        isPrimary := (key = "__PRIMARY__")
        hdc := isPrimary
            ? DllCall("user32\GetDC", "Ptr", 0, "Ptr")
            : DllCall("gdi32\CreateDCW", "WStr", "DISPLAY", "WStr", key, "Ptr", 0, "Ptr", 0, "Ptr")
        if (!hdc)
            continue
        try DllCall("gdi32\SetDeviceGammaRamp", "Ptr", hdc, "Ptr", orig.Ptr)
        finally {
            if (isPrimary)
                DllCall("user32\ReleaseDC", "Ptr", 0, "Ptr", hdc)
            else
                DllCall("gdi32\DeleteDC", "Ptr", hdc)
        }
    }
    g_NightVisionOrigRamps := Map()
    g_NightVisionEnabled := false
}

RegisterMemOnlyControl(ctrl, featureName) {
    global g_MemOnlyControls
    if (!IsSet(g_MemOnlyControls) || !IsObject(g_MemOnlyControls))
        g_MemOnlyControls := []
    g_MemOnlyControls.Push({ ctrl: ctrl, name: featureName })
}

SyncMemOnlyControlsUi() {
    global g_MemOnlyControls
    global AppraiseStatusText, AltarEnchantStatusText, MainTotemStatusText, HarpoonSpearStatusText, RodRecorderStatusText, AdaptStatusText

    locked := IsNoMemoryModeEnabled()
    if (IsSet(g_MemOnlyControls) && IsObject(g_MemOnlyControls)) {
        for _, item in g_MemOnlyControls {
            try item.ctrl.SetLocked(locked, item.name)
        }
    }

    lockMsg := "Locked: Turn off No-Mem (memory-reading feature)"
    if (locked) {
        if (IsSet(AppraiseStatusText) && AppraiseStatusText)
            try AppraiseStatusText.Value := lockMsg
        if (IsSet(AltarEnchantStatusText) && AltarEnchantStatusText)
            try AltarEnchantStatusText.Value := lockMsg
        if (IsSet(MainTotemStatusText) && MainTotemStatusText)
            try MainTotemStatusText.Value := lockMsg
        if (IsSet(HarpoonSpearStatusText) && HarpoonSpearStatusText)
            try HarpoonSpearStatusText.Value := lockMsg
        if (IsSet(RodRecorderStatusText) && RodRecorderStatusText)
            try RodRecorderStatusText.Value := lockMsg
        if (IsSet(AdaptStatusText) && AdaptStatusText)
            try AdaptStatusText.Value := "No-Memory Mode: using Manual Tuning Sliders"
    } else {
        if (IsSet(AppraiseStatusText) && AppraiseStatusText)
            try AppraiseStatusText.Value := "Status: Ready."
        if (IsSet(AltarEnchantStatusText) && AltarEnchantStatusText)
            try AltarEnchantStatusText.Value := "Status: Ready."
        try MainTotemStatusText.Value := GetAutoTotemPreviewStatus()
        try UpdateHarpoonSpearStatusUi()
        try UpdateRodRecorderStatusUi()
        try UpdateAdaptStatusUi()
    }
}

BuildHomeTab(mg, pal, MainTab) {
    global MAIN, HOTKEYS, SETTINGS, USERPREFS, CONFIGS_DIR
    global RodEquipped, StatusText, PowerText, ProgressText, CaughtText, LostText, SuccessRateText, LiveProgressBar, AdaptStatusText
    global TuningEditMap
    TuningEditMap := Map()

    MainTab.UseTab(1)
    MaterialCard(mg, 12, 94, 480, 144, "Live Session", pal, -1, -1, true)
    mg.AddText("x26 y122 w96 h18 c" pal.subText " +Background" pal.surface, "Rod equipped").SetFont("s9")
    RodEquipped := mg.AddText("x124 y122 w354 h18 +0x80 c" pal.accent " +Background" pal.surface, GetRodDisplayText())
    RodEquipped.SetFont("s9 bold")

    StatusText   := mg.AddText("x26 y144 w268 h18 +0x80 +0x4000 c" pal.text " +Background" pal.surface, "Status: ---")
    PowerText    := mg.AddText("x298 y144 w88 h18 c" pal.subText " +Background" pal.surface, "Power: ---")
    ProgressText := mg.AddText("x390 y144 w88 h18 Right c" pal.subText " +Background" pal.surface, "Prog: ---")
    for lbl in [StatusText, PowerText, ProgressText]
        lbl.SetFont("s9")

    LiveProgressBar := MaterialProgressBar(mg, 26, 166, 452, 10, pal.surface, pal)

    CaughtText      := AddStatTile(mg, 24,  183, 144, 46, "Caught",     "0",    pal)
    LostText        := AddStatTile(mg, 179, 183, 144, 46, "Lost",       "0",    pal)
    SuccessRateText := AddStatTile(mg, 334, 183, 144, 46, "Catch rate", "0.0%", pal)

    MaterialCard(mg, 12, 246, 480, 234, "Tuning Adjustments", pal, -1, 146)
    autoAdaptSw := MaterialSwitch(mg, 310, 250, IsAutoAdaptEnabled(), pal.surface, pal)
    autoAdaptSw.OnEvent("Click", (ctrl, *) => SetAutoAdaptEnabled(ctrl.Value))
    RegisterMemOnlyControl(autoAdaptSw, "Auto-Adapt")
    mg.AddText("x352 y251 w104 h18 c" pal.text " +Background" pal.surface, "Auto-Adapt").SetFont("s9 bold")
    AddHelpBadge(mg, 461, 251, "Auto-Adapt", "Live-scales tracking from each rod's bar width, fish speed, and overshoots (learns across catches). Turn off for fixed manual sliders only.", pal)

    tuningRows := [
        { key: "update_rate",         label: "Update rate",         fmt: "{:d}",   min: 1,    max: 35,   isInt: true,  dec: 0, range: "1 - 35",     title: "Update Rate",         tip: "Controls how often the macro updates balancing decisions (ms)." },
        { key: "prediction_strength", label: "Prediction strength", fmt: "{:.1f}", min: 1.0,  max: 20.0, isInt: false, dec: 1, range: "1.0 - 20.0", title: "Prediction Strength", tip: "How far ahead the macro predicts bar movement." },
        { key: "neutral_duty_cycle",  label: "Neutral duty cycle",  fmt: "{:.1f}", min: 0.20, max: 0.60, isInt: false, dec: 2, range: "0.20 - 0.60",title: "Neutral duty cycle",  tip: "Base hold-versus-release bias while balancing." },
        { key: "close_threshold",     label: "Close threshold",     fmt: "{:.2f}", min: 0.01, max: 0.10, isInt: false, dec: 2, range: "0.01 - 0.10",title: "Close Threshold",     tip: "Distance threshold where fine balancing starts." },
        { key: "velocity_damping",    label: "Velocity damping",    fmt: "{:d}",   min: 10.0, max: 60.0, isInt: true,  dec: 0, range: "10 - 60",    title: "Velocity Damping",    tip: "Velocity limit before switching back to stronger correction." },
        { key: "proportional_gain",   label: "Proportional gain",   fmt: "{:.2f}", min: 0.10, max: 1.50, isInt: false, dec: 2, range: "0.10 - 1.50",title: "Proportional Gain",   tip: "How strongly the macro reacts to position error." },
        { key: "derivative_gain",     label: "Derivative gain",     fmt: "{:.2f}", min: 0.00, max: 1.00, isInt: false, dec: 2, range: "0.00 - 1.00",title: "Derivative Gain",     tip: "How strongly the macro damps bar speed to stop swaying." },
        { key: "edge_boundary",       label: "Edge boundary",       fmt: "{:.2f}", min: 0.02, max: 0.30, isInt: false, dec: 2, range: "0.02 - 0.30",title: "Edge Boundary",       tip: "Edge margin before forcing recovery." }
    ]

    for idx, row in tuningRows {
        ry := 273 + (idx - 1) * 22
        mg.AddText("x26 y" ry " w168 h18 c" pal.text " +Background" pal.surface, row.label).SetFont("s9")
        AddHelpBadge(mg, 201, ry + 1, row.title, row.tip, pal)
        editCtrl := AddMaterialEdit(mg, 254, ry - 2, 71, 20, Format(row.fmt, MAIN[row.key]), "", pal, pal.surface)
        TuningEditMap[row.key] := { ctrl: editCtrl, isInt: row.isInt, dec: row.dec, fmt: row.fmt }
        mg.AddText("x337 y" ry " w141 h18 c" pal.subText " +Background" pal.surface, row.range).SetFont("s9")
        BindTuningField(editCtrl, row)
    }

    AdaptStatusText := mg.AddText("x26 y453 w452 h18 +0x80 c" pal.accent " +Background" pal.surface, "")
    AdaptStatusText.SetFont("s8 bold")
    UpdateAdaptStatusUi()

    global g_NoMemSwitch, g_PassiveSwitch
    MaterialCard(mg, 12, 488, 480, 60, "Quick Hotkeys", pal, -1, 140)
    noMemSw := MaterialSwitch(mg, 152, 491, IsNoMemoryModeEnabled(), pal.surface, pal)
    g_NoMemSwitch := noMemSw
    noMemSw.OnEvent("Click", (ctrl, *) => SetNoMemoryModeEnabled(ctrl.Value))
    mg.AddText("x194 y492 w74 h18 c" pal.text " +Background" pal.surface, "No-Mem").SetFont("s9 bold")
    AddHelpBadge(mg, 270, 492, "No-Memory Mode", "Zero OpenProcess / zero memory reading. Uses pure screen pixel vision for Cast, Shake, and Reel (works with Physics or PD). Disables memory-only features like auto rod detection, Boss Dodge, Appraise, and Waypoints.", pal)
    passiveSw := MaterialSwitch(mg, 310, 491, IsPassiveModeEnabled(), pal.surface, pal)
    g_PassiveSwitch := passiveSw
    passiveSw.OnEvent("Click", (ctrl, *) => SetPassiveModeEnabled(ctrl.Value))
    mg.AddText("x352 y492 w104 h18 c" pal.text " +Background" pal.surface, "Passive Mode").SetFont("s9 bold")
    AddHelpBadge(mg, 461, 492, "Passive Mode", "Waits quietly without casting or shaking. Cast manually, and StockFisch automatically takes over the reel/minigame once a fish bites.", pal)
    global g_HotkeySummaryText
    hkSummary := "Start: " HOTKEYS["start_macro"] " | Fix: " HOTKEYS["fix_roblox"] " | Reload: " HOTKEYS["reload"]
    g_HotkeySummaryText := mg.AddText("x26 y516 w184 h19 +0x80 c" pal.text " +Background" pal.surface, hkSummary)
    g_HotkeySummaryText.SetFont("s9")
    noMemCfgBtn := button(mg, "No-Mem", 214, 512, {w: 76, h: 24, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    noMemCfgBtn.OnEvent("Click", OpenNoMemSettingsDialog)
    bgModeBtn := button(mg, "Bg Mode", 296, 512, {w: 82, h: 24, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    bgModeBtn.OnEvent("Click", OpenBackgroundMode)
    editHkBtn := button(mg, "Edit Keys", 384, 512, {w: 94, h: 24, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    editHkBtn.OnEvent("Click", (*) => MainTab.Choose(5))

    MaterialCard(mg, 12, 556, 480, 76, "Profiles & Config", pal)
    configList := ListConfigs()
    ddlItems := configList.Length > 0 ? configList : ["No configs"]
    ConfigDDL := mg.AddDDL("x26 y581 w199 h200", ddlItems)
    lastConfig := SETTINGS.Has("last_config") ? SETTINGS["last_config"] : ""
    if (lastConfig != "" && configList.Length > 0) {
        try ControlChooseString(lastConfig, ConfigDDL)
        catch
            ConfigDDL.Choose(1)
    } else {
        ConfigDDL.Choose(1)
    }

    LoadConfigBtn   := button(mg, "Load", 235, 580, {w: 55, h: 24, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    SaveConfigBtn   := button(mg, "Save", 295, 580, {w: 54, h: 24, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    NewConfigBtn    := button(mg, "New",  354, 580, {w: 55, h: 24, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    DeleteConfigBtn := button(mg, "Del",  414, 580, {w: 62, h: 24, variant: "outlined", bg: pal.surface, textColor: pal.text, parentBg: pal.surface, fontSize: 9})

    LoadConfigBtn.OnEvent("Click", (*) => OnLoadConfig(ConfigDDL))
    SaveConfigBtn.OnEvent("Click", (*) => OnSaveConfig(ConfigDDL))
    NewConfigBtn.OnEvent("Click", (*) => OnNewConfig(ConfigDDL))
    DeleteConfigBtn.OnEvent("Click", (*) => OnDeleteConfig(ConfigDDL))

    OpenConfigsBtn := mg.AddText("x26 y611 w126 h16 c" pal.subText " +Background" pal.surface, "Configs folder")
    OpenConfigsBtn.SetFont("s8 underline")
    OpenConfigsBtn.OnEvent("Click", (*) => Run("explorer.exe `"" CONFIGS_DIR "`""))

    ImportConfigsBtn := mg.AddText("x160 y611 w58 h16 c" pal.subText " +Background" pal.surface, "Import")
    ImportConfigsBtn.SetFont("s8 underline")
    ImportConfigsBtn.OnEvent("Click", (*) => OnImportConfigs(ConfigDDL))

    ExportConfigBtn := mg.AddText("x225 y611 w59 h16 c" pal.subText " +Background" pal.surface, "Export")
    ExportConfigBtn.SetFont("s8 underline")
    ExportConfigBtn.OnEvent("Click", (*) => OnExportConfig(ConfigDDL))

    OpenAdvSettingsBtn := mg.AddText("x339 y611 w137 h16 Right c" pal.accent " +Background" pal.surface, "Adv. Settings")
    OpenAdvSettingsBtn.SetFont("s8 bold underline")
    OpenAdvSettingsBtn.OnEvent("Click", (*) => GetAdvSettingsGui())
}

AddStatTile(mg, x, y, w, h, label, valueText, pal) {
    tileHbm := CreateRoundedRectHBitmap(w, h, Min(pal.radius, 8), pal.inputBg, pal.outline, 1.0, pal.surface)
    mg.AddPicture("x" x " y" y " w" w " h" h " Disabled", "HBITMAP:" tileHbm)
    mg.SetFont("s8 c" pal.subText, "Segoe UI")
    mg.AddText("x" x " y" (y + 5) " w" w " h14 Center +BackgroundTrans", label)
    mg.SetFont("s12 bold c" pal.text, "Segoe UI")
    valCtrl := mg.AddText("x" x " y" (y + 20) " w" w " h22 Center +Background" pal.inputBg, valueText)
    mg.SetFont("s9 norm cDefault", "Segoe UI")
    return valCtrl
}

BindTuningField(editCtrl, row) {
    editCtrl.OnEvent("LoseFocus", (*) => OnTuningFieldLoseFocus(editCtrl, row))
}

OnTuningFieldLoseFocus(editCtrl, row) {
    if (IsAdaptiveShownValue(row.key, Trim(editCtrl.Value)))
        return
    ValidateAndSaveMain(row.key, editCtrl, row.min, row.max, row.isInt, row.dec)
}

BuildAppraiseTab(mg, pal, MainTab) {
    global MAIN, HOTKEYS, AutoAppraise, AppraiseStatusText

    MainTab.UseTab(2)
    MaterialCard(mg, 12, 94, 480, 134, "Appraise Settings", pal)

    AutoAppraise := MaterialSwitch(mg, 26, 124, MAIN["auto_appraise_enabled"], pal.surface, pal)
    mg.AddText("x82 y125 w316 h19 c" pal.text " +Background" pal.surface, "Master Switch (" HOTKEYS["start_macro"] " runs Appraise)").SetFont("s9")
    AddHelpBadge(mg, 454, 126, "Master Switch", "When on, starting the macro appraises instead of fishing.", pal)

    Border(mg, 26, 153, 452, 1, pal.outline)

    mg.AddText("x26 y166 w129 h19 c" pal.text " +Background" pal.surface, "Target Mutation").SetFont("s9")
    AddHelpBadge(mg, 160, 167, "Mutation", "Pick your desired mutation for Auto Appraise.", pal)

    mutationItems := ["Mythical", "Abyssal", "Glossy", "Electric", "Negative", "Amber", "Fossilized", "Silver", "Darkened", "Scorched", "Albino", "Lunar", "Mosaic", "Translucent", "Shiny", "Big", "Midas", "Hexed", "Frozen", "Sparkling"]
    savedMutation := Trim(MAIN["auto_appraise_mutation"])
    if (savedMutation != "" && !HasArrayValue(mutationItems, savedMutation))
        mutationItems.Push(savedMutation)

    addBtn := button(mg, "+", 269, 163, {w: 29, h: 22, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 10})
    AutoAppraiseMutation := mg.AddDDL("x305 y163 w171 h140", mutationItems)
    try ControlChooseString(savedMutation, AutoAppraiseMutation)
    catch
        AutoAppraiseMutation.Choose(1)

    AppraiseStatusText := mg.AddText("x26 y197 w450 h22 c" pal.accent " +Background" pal.surface, "Status: Ready.")
    AppraiseStatusText.SetFont("s9 bold")

    AutoAppraise.OnEvent("Click", SaveAutoAppraiseEnabled)
    AutoAppraiseMutation.OnEvent("Change", (ctrl, *) => (IsNoMemoryModeEnabled() ? (ShowMemoryRequiredPopup("Auto Appraise"), ControlChooseString(MAIN["auto_appraise_mutation"], ctrl)) : SaveAutoAppraiseMutation(ctrl)))
    addBtn.OnEvent("Click", (*) => OnAddMutationClicked(AutoAppraiseMutation))
    RegisterMemOnlyControl(AutoAppraise, "Auto Appraise")
    RegisterMemOnlyControl(addBtn, "Auto Appraise")

    MaterialCard(mg, 12, 236, 480, 132, "How to Use", pal)
    guideLines := [
        "• Hold the fish you want appraised before starting.",
        "• Stand right next to the Appraiser NPC.",
        "• Press " HOTKEYS["start_macro"] " to start appraising, " HOTKEYS["stop_appraise"] " to stop.",
        "• Webhook alerts when your target mutation lands."
    ]
    for idx, line in guideLines
        mg.AddText("x26 y" (264 + (idx - 1) * 23) " w450 h19 c" pal.subText " +Background" pal.surface, line).SetFont("s9")

    MaterialCard(mg, 12, 376, 480, 114, "Gauntlet Mutation Filter (Beta)", pal)
    mg.AddText("x26 y405 w102 h18 c" pal.text " +Background" pal.surface, "Keep Mutations").SetFont("s9")
    reelMutEdit := AddMaterialEdit(mg, 132, 402, 260, 22, GetTargetReelMutation(), "", pal, pal.surface)
    reelMutBtn := button(mg, "Save", 400, 401, {w: 76, h: 24, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    reelMutBtn.OnEvent("Click", (*) => SetTargetReelMutation(reelMutEdit.Value))
    reelMutEdit.OnEvent("LoseFocus", (*) => (IsNoMemoryModeEnabled() ? 0 : SetTargetReelMutation(reelMutEdit.Value)))
    huntOnlyMutSw := MaterialSwitch(mg, 26, 434, IsMutFilterHuntOnly(), pal.surface, pal)
    huntOnlyMutSw.OnEvent("Click", (ctrl, *) => SetMutFilterHuntOnly(ctrl.Value))
    RegisterMemOnlyControl(reelMutBtn, "Gauntlet Mutation Filter")
    RegisterMemOnlyControl(huntOnlyMutSw, "Gauntlet Mutation Filter")
    mg.AddText("x82 y435 w390 h18 c" pal.text " +Background" pal.surface, "Only filter fish below -50% Progress Speed (catch normal fish)").SetFont("s9")
    mg.AddText("x26 y463 w450 h16 +0x80 c" pal.subText " +Background" pal.surface, "Comma-separated (e.g. Mythical, Abyssal). Blank catches everything.").SetFont("s8")
}

HasArrayValue(arr, target) {
    for item in arr {
        if (item = target)
            return true
    }
    return false
}

OnAddMutationClicked(ddl) {
    newMutation := Trim(GetAddMutationDialog())
    if (newMutation = "")
        return
    ddl.Add([newMutation])
    ControlChooseString(newMutation, ddl)
    SaveAutoAppraiseMutation(ddl)
}

BuildMoreFeaturesTab(mg, pal, MainTab) {
    global MAIN, HOTKEYS, AltarEnchantToggle, TerminusModeToggle, TerminusAutoSpamToggle, AutoHarpoonToggle, AltarEnchantStatusText, HarpoonSpearStatusText, RodRecorderStatusText
    global MainTotem1Ddl, MainTotem2Ddl, MainTotemModeDdl, MainTotemIntervalEdit, MainTotemEnableCb, MainTotemPublicCb, MainTotemSaveBtn, MainTotemStatusText

    MainTab.UseTab(3)

    MaterialCard(mg, 12, 94, 480, 137, "Boss & Terminus Modes", pal)
    huntsBtn := button(mg, "Hunts", 204, 97, {w: 62, h: 21, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    huntsBtn.OnEvent("Click", OpenHuntListDialog)
    wpBtn := button(mg, "Waypoints", 272, 97, {w: 84, h: 21, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    wpBtn.OnEvent("Click", OpenWaypointsDialog)
    huntTrackBtn := button(mg, IsHuntTrackerEnabled() ? "Tracker: ON" : "Tracker: OFF", 362, 97, {w: 114, h: 21, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    huntTrackBtn.OnEvent("Click", (*) => ToggleHuntTracker(huntTrackBtn))
    huntSw := MaterialSwitch(mg, 26, 121, IsHuntBossQuirksEnabled(), pal.surface, pal)
    huntSw.OnEvent("Click", (ctrl, *) => SetHuntBossQuirksEnabled(ctrl.Value))
    mg.AddText("x82 y122 w355 h18 +0x80 c" pal.text " +Background" pal.surface, "Hunt & Boss Quirks (Dodge & Meters)").SetFont("s9")
    AddHelpBadge(mg, 454, 122, "Hunt & Boss Quirks", "Auto-dodges boss hazards (lasers, wyverns, SunRay, whirlpools, projectiles) and handles special meters (Bloop, Charybdis, Kraken). Turn off for pure vanilla tracking.", pal)
    TerminusModeToggle := MaterialSwitch(mg, 26, 149, MAIN["terminus_mode_enabled"], pal.surface, pal)
    TerminusModeToggle.OnEvent("Click", SaveTerminusModeEnabled)
    mg.AddText("x82 y150 w355 h18 +0x80 c" pal.text " +Background" pal.surface, "Terminus Mode (" HOTKEYS["start_macro"] " keeps reeling only)").SetFont("s9")
    AddHelpBadge(mg, 454, 150, "Terminus Mode (Master Switch)", "When on, " HOTKEYS["start_macro"] " waits for any active reel bar and keeps playing it without casting, shaking, or stopping at 100%. Turn off for normal fishing.", pal)
    TerminusAutoSpamToggle := MaterialSwitch(mg, 26, 177, IsTerminusAutoSpamEnabled(), pal.surface, pal)
    TerminusAutoSpamToggle.OnEvent("Click", (ctrl, *) => SetTerminusAutoSpamEnabled(ctrl.Value))
    RegisterMemOnlyControl(huntsBtn, "Hunt List")
    RegisterMemOnlyControl(wpBtn, "Waypoints")
    RegisterMemOnlyControl(huntTrackBtn, "Hunt Tracker")
    RegisterMemOnlyControl(huntSw, "Hunt & Boss Quirks")
    RegisterMemOnlyControl(TerminusModeToggle, "Terminus Mode")
    RegisterMemOnlyControl(TerminusAutoSpamToggle, "Auto Terminus Runner")
    mg.AddText("x82 y178 w355 h18 +0x80 c" pal.text " +Background" pal.surface, "Auto Terminus Runner (Beta)").SetFont("s9")
    AddHelpBadge(mg, 454, 178, "Auto Terminus Runner (Beta)", "Equips Terminus from your hotbar or inventory and retries after a loss. Enable boss quirks for dodges and meters. Run details are saved to rod-data\terminus_deep_ui.log.", pal)
    mg.AddText("x26 y205 w286 h18 +0x80 c" pal.subText " +Background" pal.surface, "Try Halibut Harpoon for a full 25-stage clear.").SetFont("s9")
    setupBtn := button(mg, "Recommended setup", 320, 202, {w: 156, h: 22, variant: "tonal", textColor: pal.accent, parentBg: pal.surface, fontSize: 9})
    setupBtn.OnEvent("Click", (*) => InfoPopup.Show("Recommended Terminus setup",
        "Equip the Halibut Harpoon with the Piercing and Crested enchantments.`n`n"
        . "Use Obsidian-Bone bait and Shell of Swiftness and Endurance. Start your run during Starfall."))

    MaterialCard(mg, 12, 237, 480, 84, "Altar Enchant", pal)
    mg.AddText("x148 y240 w44 h18 c" pal.subText " +Background" pal.surface, "Target").SetFont("s8")
    altarTargetEdit := AddMaterialEdit(mg, 194, 238, 200, 20, GetAltarTargetEnchants(), "", pal, pal.surface)
    altarTargetBtn := button(mg, "Save", 400, 238, {w: 76, h: 20, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 8})
    altarTargetBtn.OnEvent("Click", (*) => SetAltarTargetEnchants(altarTargetEdit.Value))
    altarTargetEdit.OnEvent("LoseFocus", (*) => (IsNoMemoryModeEnabled() ? 0 : SetAltarTargetEnchants(altarTargetEdit.Value)))
    AltarEnchantToggle := MaterialSwitch(mg, 26, 262, MAIN["altar_enchant_enabled"], pal.surface, pal)
    AltarEnchantToggle.OnEvent("Click", SaveAltarEnchantEnabled)
    mg.AddText("x82 y263 w160 h19 c" pal.text " +Background" pal.surface, "Master Switch (" HOTKEYS["start_macro"] ")").SetFont("s9")
    relicItems := ["Enchant Relic", "Exalted Relic", "Cosmic Relic", "Crystalized Relic", "Hexed Relic", "Abyssal Relic", "Atlantean Relic", "Fossilized Relic", "Greedy Relic", "Mosaic Relic", "Translucent Relic", "Twisted Relic"]
    altarRelicDdl := mg.AddDDL("x250 y261 w192 h200", relicItems)
    try ControlChooseString(GetAltarRelicName(), altarRelicDdl)
    catch
        altarRelicDdl.Choose(1)
    altarRelicDdl.OnEvent("Change", (ctrl, *) => (IsNoMemoryModeEnabled() ? (ShowMemoryRequiredPopup("Altar Enchant"), ControlChooseString(GetAltarRelicName(), ctrl)) : SetAltarRelicName(ctrl.Text)))
    RegisterMemOnlyControl(altarTargetBtn, "Altar Enchant")
    RegisterMemOnlyControl(AltarEnchantToggle, "Altar Enchant")
    AddHelpBadge(mg, 454, 264, "Altar Enchant Master Switch", "When on, pressing " HOTKEYS["start_macro"] " auto-equips the selected Relic via ``, enchants at Keepers Altar, and stops on Target enchant or max power.", pal)
    AltarEnchantStatusText := mg.AddText("x26 y285 w304 h18 +0x80 c" pal.accent " +Background" pal.surface, "Status: Ready.")
    AltarEnchantStatusText.SetFont("s9 bold")
    altarMutSw := MaterialSwitch(mg, 336, 283, IsAltarUseMutated(), pal.surface, pal)
    altarMutSw.OnEvent("Click", (ctrl, *) => SetAltarUseMutated(ctrl.Value))
    mg.AddText("x378 y284 w72 h18 c" pal.text " +Background" pal.surface, "Mutated").SetFont("s9")
    AddHelpBadge(mg, 454, 284, "Altar Mutated Relics", "OFF = clean relics only (mutation:no). ON = random mutated relics (mutation:yes).", pal)
    RegisterMemOnlyControl(altarMutSw, "Altar Enchant")
    mg.AddText("x26 y302 w450 h15 +0x80 c" pal.subText " +Background" pal.surface, "Stand at Keepers Altar, press " HOTKEYS["start_macro"] " (auto-picks & re-equips selected relic).").SetFont("s8")

    MaterialCard(mg, 12, 327, 480, 176, "Auto Totem (Multi-Totem)", pal)
    mg.AddText("x26 y353 w68 h18 c" pal.text " +Background" pal.surface, "Totem 1").SetFont("s9")
    MainTotem1Ddl := mg.AddDDL("x99 y350 w238 h180")
    scanBtn := button(mg, "Scan", 347, 350, {w: 129, h: 22, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    scanBtn.OnEvent("Click", (*) => RefreshMainTotemDdls(true))

    mg.AddText("x26 y380 w68 h18 c" pal.text " +Background" pal.surface, "Totem 2").SetFont("s9")
    MainTotem2Ddl := mg.AddDDL("x99 y377 w238 h180")
    AddHelpBadge(mg, 347, 380, "Multi-Totem", "Pick Totem 1 and optional Totem 2. On Expire checks live weather/cycle; Interval pops every N seconds.", pal)

    mg.AddText("x26 y407 w68 h18 c" pal.text " +Background" pal.surface, "Mode").SetFont("s9")
    MainTotemModeDdl := mg.AddDDL("x99 y404 w134 h100", ["On Expire", "Interval"])
    mg.AddText("x242 y407 w71 h18 c" pal.text " +Background" pal.surface, "Every (s)").SetFont("s9")
    MainTotemIntervalEdit := AddMaterialEdit(mg, 318, 404, 75, 21, MAIN["auto_totem_interval_sec"], "", pal, pal.surface)

    MainTotemEnableCb := MaterialSwitch(mg, 26, 434, MAIN["auto_totem_enabled"], pal.surface, pal)
    mg.AddText("x68 y435 w65 h18 c" pal.text " +Background" pal.surface, "Enable").SetFont("s9")
    MainTotemPublicCb := MaterialSwitch(mg, 143, 434, MAIN["public_server_enabled"], pal.surface, pal)
    mg.AddText("x185 y435 w113 h18 c" pal.text " +Background" pal.surface, "Public Server").SetFont("s9")
    MainTotemSaveBtn := button(mg, "Save", 347, 431, {w: 129, h: 26, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    MainTotemSaveBtn.OnEvent("Click", SaveMainTotemSettings)
    MainTotem1Ddl.OnEvent("Change", (ctrl, *) => (IsNoMemoryModeEnabled() ? ShowMemoryRequiredPopup("Auto Totem") : AutoSaveMainTotemSelection()))
    MainTotem2Ddl.OnEvent("Change", (ctrl, *) => (IsNoMemoryModeEnabled() ? ShowMemoryRequiredPopup("Auto Totem") : AutoSaveMainTotemSelection()))
    MainTotemModeDdl.OnEvent("Change", (ctrl, *) => (IsNoMemoryModeEnabled() ? ShowMemoryRequiredPopup("Auto Totem") : AutoSaveMainTotemSelection()))
    MainTotemEnableCb.OnEvent("Click", AutoSaveMainTotemSelection)
    MainTotemPublicCb.OnEvent("Click", AutoSaveMainTotemSelection)
    RegisterMemOnlyControl(scanBtn, "Auto Totem")
    RegisterMemOnlyControl(MainTotemEnableCb, "Auto Totem")
    RegisterMemOnlyControl(MainTotemPublicCb, "Auto Totem")
    RegisterMemOnlyControl(MainTotemSaveBtn, "Auto Totem")
    MainTotemStatusText := mg.AddText("x26 y463 w450 h18 +0x80 c" pal.accent " +Background" pal.surface, "")
    MainTotemStatusText.SetFont("s9 bold")
    mg.AddText("x26 y481 w450 h15 +0x80 c" pal.subText " +Background" pal.surface, "Supports all hotbar totems (Aurora auto-uses Sundial if Day).").SetFont("s8")
    RefreshMainTotemDdls(false)

    MaterialCard(mg, 12, 509, 480, 174, "Harpoon & Spear", pal, -1, 160)
    twigBtn := button(mg, "Splitbranch", 180, 512, {w: 112, h: 21, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    twigBtn.OnEvent("Click", OpenSplitbranch)
    cagesBtn := button(mg, "Crab Cages", 298, 512, {w: 88, h: 21, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    cagesBtn.OnEvent("Click", (*) => OpenCrabCages())
    eggsBtn := button(mg, "Auto Eggs", 392, 512, {w: 84, h: 21, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    eggsBtn.OnEvent("Click", (*) => OpenAutoEgg())
    AutoHarpoonToggle := MaterialSwitch(mg, 26, 534, MAIN["auto_harpoon_enabled"], pal.surface, pal)
    AutoHarpoonToggle.OnEvent("Click", SaveAutoHarpoonEnabled)
    mg.AddText("x68 y535 w369 h18 +0x80 c" pal.text " +Background" pal.surface, "Auto Harpoon (" HOTKEYS["start_macro"] " aims, shoots & pulls)").SetFont("s9 bold")
    AddHelpBadge(mg, 454, 535, "Auto Harpoon (Master Switch)", "When on, pressing " HOTKEYS["start_macro"] " scans Workspace roaming fish, filters by name/rarity, aims with 3D lead, shoots, and auto-pulls. Turn off for normal fishing.", pal)

    mg.AddText("x26 y562 w53 h18 c" pal.subText " +Background" pal.surface, "Filter").SetFont("s9")
    hpFilterEdit := AddMaterialEdit(mg, 84, 559, 304, 20, GetAutoHarpoonFilter(), "", pal, pal.surface)
    hpFilterBtn := button(mg, "Save", 398, 558, {w: 78, h: 22, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    hpFilterBtn.OnEvent("Click", (*) => SetAutoHarpoonFilter(hpFilterEdit.Value))
    hpFilterEdit.OnEvent("LoseFocus", (*) => SetAutoHarpoonFilter(hpFilterEdit.Value))

    hpSw := MaterialSwitch(mg, 26, 588, IsHarpoonPullEnabled(), pal.surface, pal)
    hpSw.OnEvent("Click", (ctrl, *) => SetHarpoonPullEnabled(ctrl.Value))
    mg.AddText("x68 y589 w150 h18 c" pal.text " +Background" pal.surface, "Harpoon Auto-Pull").SetFont("s9")

    crySw := MaterialSwitch(mg, 233, 588, IsHarpoonCrystalMode(), pal.surface, pal)
    crySw.OnEvent("Click", (ctrl, *) => SetHarpoonCrystalMode(ctrl.Value))
    mg.AddText("x275 y589 w201 h18 c" pal.text " +Background" pal.surface, "Crystal Crasher (2x)").SetFont("s9")

    spSw := MaterialSwitch(mg, 26, 615, IsSpearStabEnabled(), pal.surface, pal)
    spSw.OnEvent("Click", (ctrl, *) => SetSpearStabEnabled(ctrl.Value))
    mg.AddText("x68 y616 w150 h18 c" pal.text " +Background" pal.surface, "Spear Auto-Stab").SetFont("s9")

    hpAfkSw := MaterialSwitch(mg, 233, 615, IsAutoHarpoonAfkMoveEnabled(), pal.surface, pal)
    hpAfkSw.OnEvent("Click", (ctrl, *) => SetAutoHarpoonAfkMoveEnabled(ctrl.Value))
    mg.AddText("x275 y616 w201 h18 c" pal.text " +Background" pal.surface, "AFK Swim (W/Q/E)").SetFont("s9")

    RegisterMemOnlyControl(twigBtn, "Splitbranch")
    RegisterMemOnlyControl(cagesBtn, "Crab Cages")
    RegisterMemOnlyControl(eggsBtn, "Auto Eggs")
    RegisterMemOnlyControl(AutoHarpoonToggle, "Auto Harpoon")
    RegisterMemOnlyControl(hpFilterBtn, "Auto Harpoon")
    RegisterMemOnlyControl(hpSw, "Harpoon Auto-Pull")
    RegisterMemOnlyControl(crySw, "Crystal Crasher")
    RegisterMemOnlyControl(spSw, "Spear Auto-Stab")
    RegisterMemOnlyControl(hpAfkSw, "AFK Swim")

    HarpoonSpearStatusText := mg.AddText("x26 y641 w450 h18 +0x80 c" pal.accent " +Background" pal.surface, "")
    HarpoonSpearStatusText.SetFont("s9 bold")
    UpdateHarpoonSpearStatusUi()
    mg.AddText("x26 y660 w450 h15 +0x80 c" pal.subText " +Background" pal.surface, "Separate names or rarities with commas. Leave blank for all.").SetFont("s8")

    MaterialCard(mg, 12, 689, 480, 90, "Rod Data Collector (JSON)", pal, -1, 218)
    expInvBtn := button(mg, "Export Inv", 250, 692, {w: 90, h: 20, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 8})
    expInvBtn.OnEvent("Click", ExportInventoryList)
    bossLogBtn := button(mg, IsBossDeepLogEnabled() ? "Deep Log: ON" : "Deep Log: OFF", 347, 692, {w: 129, h: 20, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 8})
    bossLogBtn.OnEvent("Click", (*) => ToggleBossDeepLog(bossLogBtn))
    recSw := MaterialSwitch(mg, 26, 714, IsRodRecorderEnabled(), pal.surface, pal)
    recSw.OnEvent("Click", (ctrl, *) => SetRodRecorderEnabled(ctrl.Value))
    mg.AddText("x68 y715 w176 h18 c" pal.text " +Background" pal.surface, "Record Rod Data to JSON").SetFont("s9")
    expRodsBtn := button(mg, "Export Rods", 250, 711, {w: 90, h: 24, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    expRodsBtn.OnEvent("Click", ExportRodList)
    openRecBtn := button(mg, "Open Folder", 347, 711, {w: 129, h: 24, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    openRecBtn.OnEvent("Click", (*) => OpenRodDataFolder())
    RegisterMemOnlyControl(expInvBtn, "Export Inventory")
    RegisterMemOnlyControl(bossLogBtn, "Boss Deep Log")
    RegisterMemOnlyControl(recSw, "Rod Data Collector")
    RegisterMemOnlyControl(expRodsBtn, "Export Rods")
    RodRecorderStatusText := mg.AddText("x26 y739 w450 h16 +0x80 c" pal.accent " +Background" pal.surface, "")
    RodRecorderStatusText.SetFont("s9 bold")
    UpdateRodRecorderStatusUi()
    mg.AddText("x26 y755 w450 h15 c" pal.subText " +Background" pal.surface, "Buffers in RAM and saves per-rod JSON after each catch.").SetFont("s8")
}

BuildWebhookTab(mg, pal, MainTab) {
    global WEBHOOK
    MainTab.UseTab(4)
    MaterialCard(mg, 12, 94, 480, 92, "Webhook Endpoint", pal, -1, 200)
    RemoteBotBtn := button(mg, "Remote Bot", 369, 97, {w: 107, h: 19, variant: "tonal", textColor: pal.accent, parentBg: pal.surface, fontSize: 8})
    RemoteBotBtn.OnEvent("Click", OpenDiscordRemoteDialog)
    WebhookUrlEdit := AddMaterialEdit(mg, 26, 119, 330, 22, "", "Password", pal, pal.surface)
    TestWebhookBtn := button(mg, "Test", 369, 119, {w: 107, h: 23, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})

    WebhookEnabled := MaterialSwitch(mg, 26, 152, WEBHOOK["webhook_enabled"], pal.surface, pal)
    mg.AddText("x68 y153 w70 h19 c" pal.text " +Background" pal.surface, "Enable").SetFont("s9")
    mg.AddText("x152 y153 w107 h19 c" pal.text " +Background" pal.surface, "Interval (min)").SetFont("s9")
    WebhookInterval := AddMaterialEdit(mg, 264, 150, 92, 22, "", "", pal, pal.surface)
    SaveWebhookBtn := button(mg, "Save", 369, 150, {w: 107, h: 23, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})

    MaterialCard(mg, 12, 194, 480, 148, "Summary Fields", pal)
    SummaryFishCb         := MaterialSwitch(mg, 26, 222, WEBHOOK["webhook_summary_fish"], pal.surface, pal)
    mg.AddText("x68 y223 w167 h19 c" pal.text " +Background" pal.surface, "Fish Caught/Lost").SetFont("s9")
    SummarySuccessRateCb  := MaterialSwitch(mg, 26, 250, WEBHOOK["webhook_summary_success_rate"], pal.surface, pal)
    mg.AddText("x68 y251 w167 h19 c" pal.text " +Background" pal.surface, "Success Rate").SetFont("s9")
    SummaryRodCb          := MaterialSwitch(mg, 26, 278, WEBHOOK["webhook_summary_rod"], pal.surface, pal)
    mg.AddText("x68 y279 w167 h19 c" pal.text " +Background" pal.surface, "Rod").SetFont("s9")
    SummaryConfigCb       := MaterialSwitch(mg, 26, 306, WEBHOOK["webhook_summary_config"], pal.surface, pal)
    mg.AddText("x68 y307 w167 h19 c" pal.text " +Background" pal.surface, "Active Config").SetFont("s9")

    SummaryTotemStateCb   := MaterialSwitch(mg, 254, 222, WEBHOOK["webhook_summary_totem_state"], pal.surface, pal)
    mg.AddText("x296 y223 w175 h19 c" pal.text " +Background" pal.surface, "Auto Totem State").SetFont("s9")
    SummaryTotemPopsCb    := MaterialSwitch(mg, 254, 250, WEBHOOK["webhook_summary_totem_pops"], pal.surface, pal)
    mg.AddText("x296 y251 w175 h19 c" pal.text " +Background" pal.surface, "Totems Popped").SetFont("s9")
    SummarySessionTimeCb  := MaterialSwitch(mg, 254, 278, WEBHOOK["webhook_summary_session_time"], pal.surface, pal)
    mg.AddText("x296 y279 w175 h19 c" pal.text " +Background" pal.surface, "Session Runtime").SetFont("s9")
    SummaryCastTimeoutsCb := MaterialSwitch(mg, 254, 306, WEBHOOK["webhook_summary_cast_timeouts"], pal.surface, pal)
    mg.AddText("x296 y307 w175 h19 c" pal.text " +Background" pal.surface, "Cast Timeouts").SetFont("s9")

    MaterialCard(mg, 12, 350, 480, 302, "Alerts", pal)
    AlertTotemFailedCb := MaterialSwitch(mg, 26, 378, WEBHOOK["webhook_alert_totem_failed"], pal.surface, pal)
    mg.AddText("x68 y379 w174 h19 c" pal.text " +Background" pal.surface, "Totem Failed").SetFont("s9")

    AlertAppraiseGoalCb := MaterialSwitch(mg, 254, 378, WEBHOOK["webhook_alert_appraise_goal"], pal.surface, pal)
    mg.AddText("x296 y379 w180 h19 c" pal.text " +Background" pal.surface, "Appraise Goal").SetFont("s9")

    AlertQuestDoneCb := MaterialSwitch(mg, 26, 406, WEBHOOK["webhook_alert_quest_done"], pal.surface, pal)
    mg.AddText("x68 y407 w174 h19 c" pal.text " +Background" pal.surface, "Quest Completed").SetFont("s9")

    AlertNoCatchCb := MaterialSwitch(mg, 254, 406, WEBHOOK["webhook_alert_no_catch"], pal.surface, pal)
    mg.AddText("x296 y407 w180 h19 c" pal.text " +Background" pal.surface, "No Catch (5 min)").SetFont("s9")

    AlertHuntCb := MaterialSwitch(mg, 26, 434, WEBHOOK.Has("webhook_alert_hunt") ? WEBHOOK["webhook_alert_hunt"] : 1, pal.surface, pal)
    mg.AddText("x68 y435 w174 h19 c" pal.text " +Background" pal.surface, "Hunt Detected").SetFont("s9")

    HuntStopFishCb := MaterialSwitch(mg, 254, 434, WEBHOOK.Has("hunt_alert_stop_fishing") ? WEBHOOK["hunt_alert_stop_fishing"] : 0, pal.surface, pal)
    mg.AddText("x296 y435 w180 h19 c" pal.text " +Background" pal.surface, "Pause on Hunt").SetFont("s9")

    AlertQuestProgCb := MaterialSwitch(mg, 26, 462, WEBHOOK.Has("webhook_alert_quest_progress") ? WEBHOOK["webhook_alert_quest_progress"] : 0, pal.surface, pal)
    mg.AddText("x68 y463 w174 h19 c" pal.text " +Background" pal.surface, "Quest Progress").SetFont("s9")

    AlertOxygenCb := MaterialSwitch(mg, 254, 462, WEBHOOK.Has("webhook_alert_oxygen") ? WEBHOOK["webhook_alert_oxygen"] : 0, pal.surface, pal)
    mg.AddText("x296 y463 w180 h19 c" pal.text " +Background" pal.surface, "Low Oxygen (<25%)").SetFont("s9")

    ReportOnStopCb := MaterialSwitch(mg, 26, 490, WEBHOOK.Has("webhook_report_on_stop") ? WEBHOOK["webhook_report_on_stop"] : 0, pal.surface, pal)
    mg.AddText("x68 y491 w174 h19 c" pal.text " +Background" pal.surface, "Report on Stop").SetFont("s9")

    AlertDisconnectCb := MaterialSwitch(mg, 254, 490, WEBHOOK.Has("webhook_alert_disconnect") ? WEBHOOK["webhook_alert_disconnect"] : 1, pal.surface, pal)
    mg.AddText("x296 y491 w180 h19 c" pal.text " +Background" pal.surface, "Disconnect Alert").SetFont("s9")

    AlertTerminusCb := MaterialSwitch(mg, 26, 518, WEBHOOK.Has("webhook_alert_terminus") ? WEBHOOK["webhook_alert_terminus"] : 1, pal.surface, pal)
    mg.AddText("x68 y519 w200 h19 c" pal.text " +Background" pal.surface, "Terminus Fail / Clear").SetFont("s9")

    mg.AddText("x26 y549 w90 h18 c" pal.subText " +Background" pal.surface, "Target Hunt").SetFont("s9")
    huntItems := [
        "Any Hunt",
        "Abaia",
        "Baby Bloop",
        "Beluga",
        "Bloop",
        "Blue Whale",
        "Colossal Ancient Dragon",
        "Colossal Blue Dragon",
        "Colossal Ethereal Dragon",
        "Dreadfin",
        "Fin Whale",
        "Flower Guardian",
        "Frostwyrm",
        "Goldwraith",
        "Goliath Siphonophore",
        "Helios Sunray",
        "Humpback Whale",
        "Kerauno Wyrm",
        "Kraken",
        "Legionnaire Lamprey",
        "Leviathan",
        "Livyatan",
        "Megalodon",
        "Megamouth Shark",
        "Monstrous Cusk",
        "Mossjaw",
        "Mosslurker",
        "Narwhal",
        "Nuke",
        "Octophant",
        "Olympian Devil",
        "Omnithal",
        "Orca",
        "Plesiosaur",
        "Pliosaur",
        "Reef Titan",
        "Rotbloom",
        "Scylla",
        "Sea Leviathan",
        "Sei Whale",
        "Serpent",
        "Shark",
        "Skeletal Leviathan",
        "Skolopendra",
        "Styx Angler",
        "Terrosunder",
        "Tidecrasher Archon",
        "Whale Shark",
        "Wyvern"
    ]
    AlertHuntFilterDdl := mg.AddDDL("x118 y546 w358 h220", huntItems)
    savedHunt := WEBHOOK.Has("hunt_alert_filter") ? WEBHOOK["hunt_alert_filter"] : "Any Hunt"
    try ControlChooseString(savedHunt, AlertHuntFilterDdl)
    catch
        AlertHuntFilterDdl.Choose(1)

    mg.AddText("x26 y579 w90 h18 c" pal.subText " +Background" pal.surface, "Fish Alert").SetFont("s9")
    AlertFishNamesEdit := AddMaterialEdit(mg, 118, 576, 358, 21, "", "", pal, pal.surface)
    mg.AddText("x26 y600 w450 h15 +0x80 c" pal.subText " +Background" pal.surface, "Comma-separated fish names (e.g. Megalodon, Scylla, Bloop Fish).").SetFont("s8")

    mg.AddText("x26 y623 w90 h18 c" pal.subText " +Background" pal.surface, "Rarity Alert").SetFont("s9")
    AlertRarityDdl := mg.AddDDL("x118 y620 w358 h140", ["None", "Mythical+", "Exotic+", "Secret+", "Limited/Event"])
    savedRarity := WEBHOOK.Has("webhook_alert_rarity") ? WEBHOOK["webhook_alert_rarity"] : "None"
    try ControlChooseString(savedRarity, AlertRarityDdl)
    catch
        AlertRarityDdl.Choose(1)

    WebhookUrlEdit.Value := WEBHOOK["webhook_url"]
    WebhookEnabled.Value := WEBHOOK["webhook_enabled"]
    WebhookInterval.Value := WEBHOOK["webhook_summary_interval_min"]
    AlertFishNamesEdit.Value := WEBHOOK["webhook_alert_fish_names"]

    SendTestWebhook(*) {
        url := Trim(WebhookUrlEdit.Value)
        if (url = "") {
            MsgBox("Enter a webhook URL first.", "Webhook")
            return
        }
        try {
            payload := '{"flags":32768,"components":[{"type":17,"accent_color":5763719,"components":[{"type":10,"content":"## StockFisch Webhook Test\nYour webhook is configured correctly."}]}]}'
            wr := ComObject("WinHttp.WinHttpRequest.5.1")
            wr.SetTimeouts(2500, 2500, 4000, 4000)
            wr.Open("POST", url (InStr(url, "?") ? "&" : "?") "with_components=true", true)
            wr.SetRequestHeader("Content-Type", "application/json")
            SendAndWaitResponsive(wr, payload, 15000)
            status := wr.Status
            if (status < 200 || status >= 300)
                throw Error("HTTP " status ": " wr.ResponseText)
            TestWebhookBtn.ctrl.Value := "Sent!"
            SetTimer(RevertTestBtn, -1500)
        } catch as err {
            MsgBox("Failed to send: " err.Message, "Webhook Error")
        }
    }

    RevertTestBtn(*) {
        try TestWebhookBtn.ctrl.Value := "Test"
    }

    SaveWebhookSettings(*) {
        rawInterval := Trim(WebhookInterval.Value)
        if !RegExMatch(rawInterval, "^\d+$") || (rawInterval + 0) < 1 {
            WebhookInterval.Value := WEBHOOK["webhook_summary_interval_min"]
            MsgBox("Interval must be a whole number greater than 0.", "Invalid Value")
            return
        }

        WEBHOOK["webhook_url"] := Trim(WebhookUrlEdit.Value)
        WEBHOOK["webhook_enabled"] := WebhookEnabled.Value
        WEBHOOK["webhook_summary_interval_min"] := rawInterval + 0
        WEBHOOK["webhook_alert_fish_names"] := Trim(AlertFishNamesEdit.Value)
        SaveSettingsFile()

        SaveWebhookBtn.ctrl.Value := "Saved!"
        SetTimer(RevertWebhookBtn, -1500)
    }

    RevertWebhookBtn(*) {
        try SaveWebhookBtn.ctrl.Value := "Save"
    }

    PersistWebhookFlag(key, value) {
        WEBHOOK[key] := value
        SaveSettingsFile()
    }

    TestWebhookBtn.OnEvent("Click", SendTestWebhook)
    SaveWebhookBtn.OnEvent("Click", SaveWebhookSettings)

    SummaryFishCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_summary_fish", ctrl.Value))
    SummarySuccessRateCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_summary_success_rate", ctrl.Value))
    SummaryRodCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_summary_rod", ctrl.Value))
    SummaryConfigCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_summary_config", ctrl.Value))
    SummaryTotemStateCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_summary_totem_state", ctrl.Value))
    SummaryTotemPopsCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_summary_totem_pops", ctrl.Value))
    SummarySessionTimeCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_summary_session_time", ctrl.Value))
    SummaryCastTimeoutsCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_summary_cast_timeouts", ctrl.Value))
    AlertTotemFailedCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_alert_totem_failed", ctrl.Value))
    AlertAppraiseGoalCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_alert_appraise_goal", ctrl.Value))
    AlertQuestDoneCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_alert_quest_done", ctrl.Value))
    AlertQuestProgCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_alert_quest_progress", ctrl.Value))
    AlertOxygenCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_alert_oxygen", ctrl.Value))
    ReportOnStopCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_report_on_stop", ctrl.Value))
    AlertDisconnectCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_alert_disconnect", ctrl.Value))
    AlertTerminusCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_alert_terminus", ctrl.Value))
    AlertRarityDdl.OnEvent("Change", (ctrl, *) => (IsNoMemoryModeEnabled() ? (ShowMemoryRequiredPopup("Rarity Alert"), ControlChooseString(WEBHOOK.Has("webhook_alert_rarity") ? WEBHOOK["webhook_alert_rarity"] : "None", ctrl)) : PersistWebhookFlag("webhook_alert_rarity", ctrl.Text)))
    AlertNoCatchCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_alert_no_catch", ctrl.Value))
    AlertHuntCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("webhook_alert_hunt", ctrl.Value))
    HuntStopFishCb.OnEvent("Click", (ctrl, *) => PersistWebhookFlag("hunt_alert_stop_fishing", ctrl.Value))
    AlertHuntFilterDdl.OnEvent("Change", (ctrl, *) => (IsNoMemoryModeEnabled() ? (ShowMemoryRequiredPopup("Target Hunt Alert"), ControlChooseString(WEBHOOK.Has("hunt_alert_filter") ? WEBHOOK["hunt_alert_filter"] : "Any Hunt", ctrl)) : PersistWebhookFlag("hunt_alert_filter", ctrl.Text)))
    AlertFishNamesEdit.OnEvent("LoseFocus", (*) => (IsNoMemoryModeEnabled() ? 0 : PersistWebhookFlag("webhook_alert_fish_names", Trim(AlertFishNamesEdit.Value))))

    RegisterMemOnlyControl(SummaryRodCb, "Rod Summary Field")
    RegisterMemOnlyControl(SummaryTotemStateCb, "Auto Totem Summary")
    RegisterMemOnlyControl(SummaryTotemPopsCb, "Totems Popped Summary")
    RegisterMemOnlyControl(AlertTotemFailedCb, "Totem Failed Alert")
    RegisterMemOnlyControl(AlertAppraiseGoalCb, "Appraise Goal Alert")
    RegisterMemOnlyControl(AlertQuestDoneCb, "Quest Completed Alert")
    RegisterMemOnlyControl(AlertQuestProgCb, "Quest Progress Alert")
    RegisterMemOnlyControl(AlertTerminusCb, "Terminus Alert")
    RegisterMemOnlyControl(AlertOxygenCb, "Low Oxygen Alert")
    RegisterMemOnlyControl(AlertHuntCb, "Hunt Detected Alert")
    RegisterMemOnlyControl(HuntStopFishCb, "Pause on Hunt")
}

BuildSettingsTab(mg, pal, MainTab) {
    global SETTINGS, APPEARANCE, APPDATA_DIR

    MainTab.UseTab(5)
    MaterialCard(mg, 12, 94, 480, 128, "Hotkeys", pal)

    hkRows := [
        { key: "start_macro",   label: "Start Macro",     def: "F1", tip: "" },
        { key: "stop_appraise", label: "Stop Appraising", def: "F2", tip: "" },
        { key: "fix_roblox",    label: "Fix Roblox",      def: "F3", tip: "Re-attaches StockFisch to Roblox and reloads offsets for your build." },
        { key: "reload",        label: "Reload Macro",    def: "F4", tip: "" }
    ]
    for idx, row in hkRows {
        ry := 121 + (idx - 1) * 23
        mg.AddText("x26 y" ry " w146 h18 c" pal.text " +Background" pal.surface, row.label).SetFont("s9")
        if (row.tip != "")
            AddHelpBadge(mg, 174, ry + 1, row.label, row.tip, pal)
        val := SETTINGS["hotkeys"].Has(row.key) ? SETTINGS["hotkeys"][row.key] : row.def
        hkCtrl := mg.AddHotkey("x352 y" (ry - 1) " w124 h20 -Tabstop", val)
        BindHotkeyControl(hkCtrl, row.key)
    }

    MaterialCard(mg, 12, 228, 480, 464, "Appearance & Material UI", pal)
    builtInThemes := GetBuiltInThemes()
    themeNames := []
    for name, _ in builtInThemes
        themeNames.Push(name)
    themeNames.Push("Custom")

    mg.AddText("x26 y255 w158 h18 c" pal.text " +Background" pal.surface, "Theme Preset").SetFont("s9")
    ThemeDDL := mg.AddDDL("x281 y252 w195 h240", themeNames)
    lastTheme := SETTINGS.Has("last_theme") ? SETTINGS["last_theme"] : "Custom"
    if (lastTheme = "Madoka")
        lastTheme := "Homura"
    try ControlChooseString(lastTheme != "" ? lastTheme : "Custom", ThemeDDL)
    catch
        ThemeDDL.Choose(themeNames.Length)

    mg.AddText("x26 y283 w158 h18 c" pal.text " +Background" pal.surface, "Corner Style").SetFont("s9")
    RadiusDDL := mg.AddDDL("x281 y280 w195 h120", ["Material (12px)", "Soft (6px)", "Sharp (0px)"])
    curRad := APPEARANCE.Has("ui_radius") ? (APPEARANCE["ui_radius"] + 0) : 12
    RadiusDDL.Choose(curRad >= 10 ? 1 : (curRad >= 4 ? 2 : 3))

    mg.AddText("x26 y311 w158 h18 c" pal.text " +Background" pal.surface, "Card Surface").SetFont("s9")
    CardStyleDDL := mg.AddDDL("x281 y308 w195 h120", ["Elevated", "Outlined", "Flat"])
    curStyle := APPEARANCE.Has("card_style") ? APPEARANCE["card_style"] : "Elevated"
    try ControlChooseString(curStyle, CardStyleDDL)
    catch
        CardStyleDDL.Choose(1)

    mg.AddText("x26 y339 w158 h18 c" pal.text " +Background" pal.surface, "Backdrop Style").SetFont("s9")
    BackdropDDL := mg.AddDDL("x281 y336 w195 h120", ["Accent Glow", "Solid", "Soft Frosted (94%)"])
    curBackdrop := APPEARANCE.Has("backdrop_style") ? APPEARANCE["backdrop_style"] : "Accent Glow"
    try ControlChooseString(curBackdrop, BackdropDDL)
    catch
        BackdropDDL.Choose(1)

    mg.AddText("x26 y367 w158 h18 c" pal.text " +Background" pal.surface, "Window Opacity").SetFont("s9")
    OpacityDDL := mg.AddDDL("x281 y364 w195 h140", ["100%", "95%", "90%", "85%", "80%", "75%"])
    curOpacity := APPEARANCE.Has("window_opacity") ? (APPEARANCE["window_opacity"] + 0) : 100
    try ControlChooseString(curOpacity "%", OpacityDDL)
    catch
        OpacityDDL.Choose(1)

    mg.AddText("x26 y395 w112 h18 c" pal.text " +Background" pal.surface, "Always on Top").SetFont("s9")
    curOnTop := APPEARANCE.Has("always_on_top") ? APPEARANCE["always_on_top"] : 1
    AlwaysOnTopSw := MaterialSwitch(mg, 144, 394, curOnTop, pal.surface, pal)

    mg.AddText("x216 y395 w206 h18 c" pal.text " +Background" pal.surface, "Compact While Running").SetFont("s9")
    curCompact := APPEARANCE.Has("compact_while_running") ? APPEARANCE["compact_while_running"] : 0
    CompactRunSw := MaterialSwitch(mg, 432, 394, curCompact, pal.surface, pal)
    CompactRunSw.OnEvent("Click", (ctrl, *) => SaveCompactWhileRunning(ctrl.Value))

    Border(mg, 26, 421, 452, 1, pal.outline)

    colorSpecs := [
        { key: "accent_color", label: "Accent Color" },
        { key: "bg_color",     label: "Background" },
        { key: "text_color",   label: "Text Color" },
        { key: "border_color", label: "Outline / Border" }
    ]
    appearanceFields := []
    for idx, spec in colorSpecs {
        cy := 431 + (idx - 1) * 27
        hexVal := NormalizeHexColor(APPEARANCE[spec.key])
        mg.AddText("x26 y" cy " w182 h18 c" pal.text " +Background" pal.surface, spec.label).SetFont("s9")
        hexEdit := AddMaterialEdit(mg, 318, cy - 2, 99, 21, hexVal, "Limit6", pal, pal.surface)
        swHbm := CreateRoundedRectHBitmap(38, 21, Min(pal.radius, 6), hexVal, pal.outline, 1.0, pal.surface)
        swatch := mg.AddPicture("x436 y" (cy - 2) " w38 h21", "HBITMAP:" swHbm)
        field := { key: spec.key, ctrl: hexEdit, swatch: swatch, label: spec.label }
        appearanceFields.Push(field)
        BindColorFieldEvents(mg, field, ThemeDDL, pal)
    }

    mg.AddText("x26 y541 w450 h16 c" pal.subText " +Background" pal.surface, "Click any swatch to pick a color. Press Apply to reload UI.").SetFont("s8")

    openDataBtn   := button(mg, "Data Folder", 26,  564, {w: 96, h: 28, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    resetThemeBtn := button(mg, "Defaults",    206, 564, {w: 84, h: 28, variant: "outlined", bg: pal.surface, textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    applyThemeBtn := button(mg, "Apply",       298, 564, {w: 98, h: 28, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})

    mg.AddText("x26 y602 w100 h18 c" pal.text " +Background" pal.surface, "Auto-Update").SetFont("s9")
    autoUpdSw := MaterialSwitch(mg, 128, 601, IsUpdateAutoEnabled(), pal.surface, pal)
    autoUpdSw.OnEvent("Click", (ctrl, *) => SaveUpdateSetting("auto_update", ctrl.Value))

    mg.AddText("x185 y602 w120 h18 c" pal.text " +Background" pal.surface, "Include Beta").SetFont("s9")
    betaUpdSw := MaterialSwitch(mg, 308, 601, IsUpdateBetaEnabled(), pal.surface, pal)
    betaUpdSw.OnEvent("Click", (ctrl, *) => SaveUpdateSetting("include_beta", ctrl.Value))

    checkUpdBtn := button(mg, "Check", 403, 599, {w: 73, h: 22, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    checkUpdBtn.OnEvent("Click", (*) => CheckForUpdatesManually())

    mg.AddText("x26 y631 w104 h18 c" pal.text " +Background" pal.surface, "Streamproof").SetFont("s9")
    streamproofSw := MaterialSwitch(mg, 144, 630, IsStreamproofEnabled(), pal.surface, pal)
    streamproofSw.OnEvent("Click", (ctrl, *) => SaveStreamproofEnabled(ctrl.Value))

    mg.AddText("x216 y631 w180 h18 c" pal.text " +Background" pal.surface, "Night Vision (Gamma)").SetFont("s9")
    AddHelpBadge(mg, 402, 631, "Night Vision (Gamma)", "External Windows display gamma boost (zero Roblox memory writes). Brightens dark underwater/night areas and auto-restores normal gamma on toggle off or exit.", pal)
    nightVisionSw := MaterialSwitch(mg, 432, 630, 0, pal.surface, pal)
    nightVisionSw.OnEvent("Click", (ctrl, *) => SetNightVisionGamma(ctrl.Value, ctrl))

    mg.AddText("x26 y660 w118 h18 c" pal.text " +Background" pal.surface, "Anonymous Stats").SetFont("s9")
    AddHelpBadge(mg, 148, 660, "Anonymous Usage Stats", "Sends a random anonymous ID + app version every 5 min to count Total & Online users on GitHub. Never sends your IP, Roblox username, or personal data. Turn off anytime.", pal)
    telemetrySw := MaterialSwitch(mg, 178, 659, IsTelemetryEnabled() ? 1 : 0, pal.surface, pal)
    telemetrySw.OnEvent("Click", (ctrl, *) => SetTelemetryEnabled(ctrl.Value))

    ThemeDDL.OnEvent("Change", (*) => ApplyThemePreset(ThemeDDL, builtInThemes, appearanceFields, pal))
    OpacityDDL.OnEvent("Change", (ctrl, *) => ApplyLiveOpacity(mg, ctrl))
    AlwaysOnTopSw.OnEvent("Click", (ctrl, *) => ApplyLiveAlwaysOnTop(mg, ctrl))
    openDataBtn.OnEvent("Click", (*) => Run("explorer.exe `"" APPDATA_DIR "`""))
    resetThemeBtn.OnEvent("Click", (*) => ResetAppearanceToDefaults())
    applyThemeBtn.OnEvent("Click", (*) => ApplyAppearanceChanges(appearanceFields, RadiusDDL, CardStyleDDL, BackdropDDL, ThemeDDL))
}

BindHotkeyControl(ctrl, key) {
    ctrl.OnEvent("Change", (c, *) => UpdateHotkey(key, c))
}

BindColorFieldEvents(mg, field, ThemeDDL, pal) {
    field.swatch.OnEvent("Click", (*) => OnSwatchPicked(mg, field, ThemeDDL, pal))
    field.ctrl.OnEvent("Change", (*) => OnHexTyped(field, ThemeDDL, pal))
}

SaveUpdateSetting(key, val) {
    global UPDATE, SETTINGS
    v := val ? 1 : 0
    UPDATE[key] := v
    SETTINGS["update"][key] := v
    SaveSettingsFile()
    if (key = "include_beta")
        ClearUpdateCheckCache()
}

CheckForUpdatesManually() {
    global FULL_VER
    if (reason := GetUpdaterBlockReason()) != "" {
        MsgBox(reason, "StockFisch", "Iconi")
        return
    }
    if UpdateCheckBusy() {
        MsgBox("An update check or download is already running.", "StockFisch", "Iconi")
        return
    }
    ClearUpdateCheckCache()
    remoteVer := CheckForAvailableUpdate()
    if (remoteVer != "")
        GetUpdDialog(FULL_VER, remoteVer)
    else
        MsgBox("You are up to date (" FULL_VER (IsUpdateBetaEnabled() ? ", Beta channel" : ", Stable channel") ").", "StockFisch", "Iconi")
}

OnSwatchPicked(mg, field, ThemeDDL, pal) {
    picked := PickHexColorDialog(mg.Hwnd, field.ctrl.Value)
    if (picked = "")
        return
    field.ctrl.Value := picked
    UpdateSwatchBitmap(field.swatch, picked, pal)
    try ControlChooseString("Custom", ThemeDDL)
}

OnHexTyped(field, ThemeDDL, pal) {
    raw := StrUpper(Trim(field.ctrl.Value))
    if !RegExMatch(raw, "^[0-9A-F]{6}$")
        return
    UpdateSwatchBitmap(field.swatch, raw, pal)
    try ControlChooseString("Custom", ThemeDDL)
}

UpdateSwatchBitmap(swatch, hexVal, pal) {
    hbm := CreateRoundedRectHBitmap(38, 21, Min(pal.radius, 6), hexVal, pal.outline, 1.0, pal.surface)
    swatch.Value := "HBITMAP:" hbm
}

ApplyLiveOpacity(mg, ctrl) {
    global APPEARANCE, SETTINGS
    pct := Integer(RegExReplace(ctrl.Text, "[^\d]", ""))
    ApplyGuiOpacity(mg, pct)
    APPEARANCE["window_opacity"] := pct
    SETTINGS["appearance"]["window_opacity"] := pct
    SaveSettingsFile()
}

ApplyLiveAlwaysOnTop(mg, ctrl) {
    global APPEARANCE, SETTINGS
    val := ctrl.Value ? 1 : 0
    try WinSetAlwaysOnTop(val, "ahk_id " mg.Hwnd)
    APPEARANCE["always_on_top"] := val
    SETTINGS["appearance"]["always_on_top"] := val
    SaveSettingsFile()
}

ResetAppearanceToDefaults() {
    global APPEARANCE, SETTINGS
    defs := GetDefaultSettings()["appearance"]
    for key, val in defs {
        APPEARANCE[key] := val
        SETTINGS["appearance"][key] := val
    }
    SETTINGS["last_theme"] := "StockFisch"
    SaveSettingsFile()
    ReloadMacro()
}

BuildChangelogTab(mg, pal, MainTab) {
    global FULL_VER

    MainTab.UseTab(6)
    MaterialCard(mg, 12, 94, 480, 384, "Version " FULL_VER "  |  Dec 2026", pal)

    changelog := [
        "Verified Full Terminus 25/25 Clear (Halibut Harpoon & Auto-Terminus): bidirectional Stage 14/25 Kraken recovery, Stage 17 Charybdis safe dip, Stage 19/20 arrow-preserving dodges, Stage 22 Lamprey projectile ETA + reachability physics (by @prokiy), and Stage 25 Olympian Devil multi-hit reduction, early lightning detection, ScorchMark de-prioritization, and UI stage auto-resync.",
        "Replaced Windows Child Sessions with ViGEmBus Virtual Xbox 360 Controller Background Mode (Windows Home & Pro): fishes behind Chrome/Discord with zero DLLs, auto-plugs on F1 start, auto-unplugs on stop, 1-click official driver installer, and 250ms unfocused Roblox wake-up.",
        "Added opt-out Anonymous Usage Stats (Settings -> Anonymous Stats) powering the live Total Users / Online Now tracker card on GitHub (random ID + version only, zero IP/Roblox data).",
        "Fixed enchanted rod hotbar equip detection (never wraps to Magic Mirror/Whistles), hard non-rod cast safety gate, and minimized StockFisch staying minimized across casts.",
        "Added 42,441-case offline Terminus boss simulation suite (tests/test_terminus_bosses.ahk) covering Stages 14, 17, 19, 20, 22, 24, and 25."
    ]

    y := 126
    mg.SetFont("s9 norm", "Segoe UI")
    for note in changelog {
        mg.AddText("x26 y" y " w12 h18 c" pal.accent " +Background" pal.surface, "•")
        lbl := mg.AddText("x42 y" y " w434 +0x80 c" pal.text " +Background" pal.surface, note)
        lbl.GetPos(, , , &height)
        y += height + 9
    }
    mg.SetFont()
}

BuildCreditsTab(mg, pal, MainTab) {
    MainTab.UseTab(7)
    MaterialCard(mg, 12, 94, 480, 102, "", pal)
    omLogoPath := A_ScriptDir "\images\StockFisch.png"
    if FileExist(omLogoPath)
        mg.AddPicture("x26 y116 w42 h42 +Background" pal.surface, "HBITMAP:" LoadHQBitmap(omLogoPath, 42, 42))
    mg.AddText("x94 y107 w384 h26 c" pal.text " +Background" pal.surface, "StockFisch").SetFont("s14 bold")
    mg.AddText("x94 y135 w384 h19 +0x80 c" pal.accent " +Background" pal.surface, "By feedyjk").SetFont("s8 bold")
    mg.AddText("x94 y156 w384 h19 +0x80 c" pal.subText " +Background" pal.surface, "Based on OpenMacro XTernal (Misery & Shinkting)").SetFont("s8")

    MaterialCard(mg, 12, 204, 480, 266, "License & Legal Notice", pal)
    legalNotice := "Copyright (c) 2026 (@anorexc)`n`n"
        . "Licensed under the GNU Affero General Public License, version 3.0 only (AGPL-3.0-only). See LICENSE and NOTICE in the project root.`n`n"
        . "This program comes with ABSOLUTELY NO WARRANTY. Redistribution or network use requires making the full corresponding source available under AGPL-3.0.`n`n"
        . "Third-party libraries under library/ keep their respective licenses."
    mg.AddText("x26 y234 w450 h188 c" pal.subText " +Background" pal.surface, legalNotice).SetFont("s8")

    licLink := mg.AddText("x26 y438 w170 h18 c" pal.accent " +Background" pal.surface, "View AGPL-3.0 License")
    ghLink  := mg.AddText("x242 y438 w79 h18 Center c" pal.accent " +Background" pal.surface, "GitHub")
    dcLink  := mg.AddText("x354 y438 w122 h18 Right c" pal.accent " +Background" pal.surface, "Discord Server")
    for link in [licLink, ghLink, dcLink]
        link.SetFont("s9 underline")
    licLink.OnEvent("Click", (*) => Run(A_ScriptDir "\LICENSE"))
    ghLink.OnEvent("Click", (*) => Run("https://github.com/fuyumura2ono/Stockfisch"))
    dcLink.OnEvent("Click", (*) => Run("https://discord.gg/zt44dNKyhP"))

    mg.AddText("x14 y480 w476 h18 Center c" pal.subText " +Background" pal.bg, "AGPL-3.0-only  |  100% Read-Only Memory").SetFont("s8")
}

SaveAutoAppraiseEnabled(ctrl, *) {
    global MAIN, AltarEnchantToggle, TerminusModeToggle, AutoHarpoonToggle
    enabled := ctrl.Value ? 1 : 0
    MAIN["auto_appraise_enabled"] := enabled
    if (enabled) {
        MAIN["altar_enchant_enabled"] := 0
        MAIN["terminus_mode_enabled"] := 0
        MAIN["auto_harpoon_enabled"] := 0
        if (IsSet(AltarEnchantToggle) && AltarEnchantToggle)
            AltarEnchantToggle.Value := 0
        if (IsSet(TerminusModeToggle) && TerminusModeToggle)
            TerminusModeToggle.Value := 0
        if (IsSet(AutoHarpoonToggle) && AutoHarpoonToggle)
            AutoHarpoonToggle.Value := 0
    }
}

SaveAltarEnchantEnabled(ctrl, *) {
    global MAIN, AutoAppraise, TerminusModeToggle, AutoHarpoonToggle
    enabled := ctrl.Value ? 1 : 0
    MAIN["altar_enchant_enabled"] := enabled
    if (enabled) {
        MAIN["auto_appraise_enabled"] := 0
        MAIN["terminus_mode_enabled"] := 0
        MAIN["auto_harpoon_enabled"] := 0
        if (IsSet(AutoAppraise) && AutoAppraise)
            AutoAppraise.Value := 0
        if (IsSet(TerminusModeToggle) && TerminusModeToggle)
            TerminusModeToggle.Value := 0
        if (IsSet(AutoHarpoonToggle) && AutoHarpoonToggle)
            AutoHarpoonToggle.Value := 0
    }
}

SaveTerminusModeEnabled(ctrl, *) {
    global MAIN, AutoAppraise, AltarEnchantToggle, AutoHarpoonToggle
    enabled := ctrl.Value ? 1 : 0
    MAIN["terminus_mode_enabled"] := enabled
    if (enabled) {
        MAIN["auto_appraise_enabled"] := 0
        MAIN["altar_enchant_enabled"] := 0
        MAIN["auto_harpoon_enabled"] := 0
        if (IsSet(AutoAppraise) && AutoAppraise)
            AutoAppraise.Value := 0
        if (IsSet(AltarEnchantToggle) && AltarEnchantToggle)
            AltarEnchantToggle.Value := 0
        if (IsSet(AutoHarpoonToggle) && AutoHarpoonToggle)
            AutoHarpoonToggle.Value := 0
    }
}

SaveAutoHarpoonEnabled(ctrl, *) {
    global MAIN, AutoAppraise, AltarEnchantToggle, TerminusModeToggle
    enabled := ctrl.Value ? 1 : 0
    MAIN["auto_harpoon_enabled"] := enabled
    if (enabled) {
        MAIN["auto_appraise_enabled"] := 0
        MAIN["altar_enchant_enabled"] := 0
        MAIN["terminus_mode_enabled"] := 0
        if (IsSet(AutoAppraise) && AutoAppraise)
            AutoAppraise.Value := 0
        if (IsSet(AltarEnchantToggle) && AltarEnchantToggle)
            AltarEnchantToggle.Value := 0
        if (IsSet(TerminusModeToggle) && TerminusModeToggle)
            TerminusModeToggle.Value := 0
    }
}

SaveAutoAppraiseMutation(ctrl, *) {
    global MAIN, SETTINGS
    selected := Trim(ctrl.Text)
    if (selected = "")
        return
    MAIN["auto_appraise_mutation"] := selected
    SETTINGS["main"]["auto_appraise_mutation"] := selected
    SaveSettingsFile()
}

GetRodDisplayText() {
    global ROD
    return (ROD != "" ? ROD : GetAttachStatusText())
}

GetAttachStatusText() {
    global g_BuildUnsupported, g_AttachFailReason
    if (IsNoMemoryModeEnabled())
        return GetNoMemRobloxHwnd() ? "No-Memory Mode (Pixel Vision)" : "Waiting for Roblox (No-Mem)..."
    if (!GetRobloxPID())
        return "Waiting for Roblox..."
    if (IsSet(g_BuildUnsupported) && g_BuildUnsupported)
        return "Unsupported Roblox build (beta)"
    if (IsSet(g_AttachFailReason) && g_AttachFailReason = "offsets")
        return "Offsets don't fit this build yet"
    if (IsSet(g_AttachFailReason) && g_AttachFailReason = "api")
        return "Can't reach OpenMacro servers"
    if (IsMemoryReady() && IsInFischGame())
        return "Joining..."
    return "Join a Fisch server"
}

UpdateRobloxUiState() {
    global RodEquipped, HeaderBar, ROD
    if IsSet(RodEquipped) && RodEquipped
        RodEquipped.Text := GetRodDisplayText()

    if IsSet(HeaderBar) && HeaderBar {
        if (IsNoMemoryModeEnabled()) {
            if (GetNoMemRobloxHwnd())
                HeaderBar.SetStatus("No-Mem Ready", "ok")
            else
                HeaderBar.SetStatus("No-Mem Wait", "wait")
        } else if (ROD != "")
            HeaderBar.SetStatus("Fisch Attached", "ok")
        else if (IsMemoryReady() && IsInFischGame())
            HeaderBar.SetStatus("Joining...", "joining")
        else if (GetRobloxPID())
            HeaderBar.SetStatus("Join Fisch", "wait")
        else
            HeaderBar.SetStatus("Waiting...", "wait")
    }
    if (IsNoMemoryModeEnabled())
        return
    UpdateMainTotemStatusUi()
    UpdateRodRecorderStatusUi()
    UpdateAdaptStatusUi()
    if (!IsSet(Macro) || (Macro.phase != "FISHING" && Macro.phase != "BELLONA"))
        SyncAdaptiveTuningFieldsUi("", true)
}

UpdateMainTotemStatusUi() {
    global MainTotemStatusText
    static lastTxt := ""
    if (!IsSet(MainTotemStatusText) || !MainTotemStatusText)
        return
    txt := GetAutoTotemPreviewStatus()
    if (txt != lastTxt) {
        MainTotemStatusText.Value := txt
        lastTxt := txt
    }
}

ApplyThemePreset(ddl, themes, appearanceFields, pal := "") {
    global SETTINGS, APPEARANCE
    themeName := ddl.Text
    if (!IsObject(pal))
        pal := GetMaterialPalette(APPEARANCE)

    if (themeName = "Custom") {
        customTheme := SETTINGS.Has("custom_theme") ? SETTINGS["custom_theme"] : APPEARANCE
        for field in appearanceFields {
            if (customTheme.Has(field.key)) {
                field.ctrl.Value := customTheme[field.key]
                UpdateSwatchBitmap(field.swatch, customTheme[field.key], pal)
            }
        }
        return
    }

    if (!themes.Has(themeName))
        return

    theme := themes[themeName]
    for field in appearanceFields {
        if (theme.Has(field.key)) {
            field.ctrl.Value := theme[field.key]
            UpdateSwatchBitmap(field.swatch, theme[field.key], pal)
        }
    }
}

LoadHQBitmap(path, w, h) {
    EnsureGdipToken()
    dpi := A_ScreenDPI / 96
    w := Round(w * dpi), h := Round(h * dpi)

    DllCall("gdiplus\GdipCreateBitmapFromFile", "WStr", path, "Ptr*", &src := 0)
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", w, "Int", h, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &dst := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", dst, "Ptr*", &g := 0)
    DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", g, "Int", 7)
    DllCall("gdiplus\GdipSetSmoothingMode",     "Ptr", g, "Int", 4)
    DllCall("gdiplus\GdipSetPixelOffsetMode",   "Ptr", g, "Int", 2)
    DllCall("gdiplus\GdipDrawImageRectI", "Ptr", g, "Ptr", src, "Int", 0, "Int", 0, "Int", w, "Int", h)
    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", dst, "Ptr*", &hbm := 0, "UInt", 0)

    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", dst)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", src)
    return hbm
}

LoadHQIcon(path, size) {
    EnsureGdipToken()

    DllCall("gdiplus\GdipCreateBitmapFromFile", "WStr", path, "Ptr*", &src := 0)
    DllCall("gdiplus\GdipGetImageWidth",  "Ptr", src, "UInt*", &srcW := 0)
    DllCall("gdiplus\GdipGetImageHeight", "Ptr", src, "UInt*", &srcH := 0)

    scale := Min(size / srcW, size / srcH)
    dw := Round(srcW * scale), dh := Round(srcH * scale)
    dx := (size - dw) // 2, dy := (size - dh) // 2

    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", size, "Int", size, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &dst := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", dst, "Ptr*", &g := 0)
    DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", g, "Int", 7)
    DllCall("gdiplus\GdipSetSmoothingMode",     "Ptr", g, "Int", 4)
    DllCall("gdiplus\GdipSetPixelOffsetMode",   "Ptr", g, "Int", 2)
    DllCall("gdiplus\GdipDrawImageRectI", "Ptr", g, "Ptr", src, "Int", dx, "Int", dy, "Int", dw, "Int", dh)
    DllCall("gdiplus\GdipCreateHICONFromBitmap", "Ptr", dst, "Ptr*", &hicon := 0)

    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", dst)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", src)
    return hicon
}

ApplyAppearanceChanges(appearanceFields, radiusDDL, cardStyleDDL, backdropDDL, themeDDL := "") {
    global SETTINGS, APPEARANCE

    pendingColors := Map()
    hasChanges := false
    pal := GetMaterialPalette(APPEARANCE)

    for field in appearanceFields {
        raw := StrUpper(Trim(field.ctrl.Value))
        if !RegExMatch(raw, "^[0-9A-F]{6}$") {
            field.ctrl.Value := APPEARANCE[field.key]
            field.ctrl.Focus()
            MsgBox("Please enter a valid 6-character hex color for " field.label " (e.g. FF0000).", "Invalid Color")
            return
        }
        pendingColors[field.key] := raw
        hasChanges := hasChanges || (raw != StrUpper(APPEARANCE[field.key]))
    }

    newRadius := (radiusDDL.Value = 1) ? 12 : (radiusDDL.Value = 2 ? 6 : 0)
    newCardStyle := cardStyleDDL.Text
    newBackdrop := backdropDDL.Text
    curRad := APPEARANCE.Has("ui_radius") ? (APPEARANCE["ui_radius"] + 0) : 12
    curStyle := APPEARANCE.Has("card_style") ? APPEARANCE["card_style"] : "Elevated"
    curBack := APPEARANCE.Has("backdrop_style") ? APPEARANCE["backdrop_style"] : "Accent Glow"
    hasChanges := hasChanges || (newRadius != curRad) || (newCardStyle != curStyle) || (newBackdrop != curBack)

    for field in appearanceFields {
        color := pendingColors[field.key]
        field.ctrl.Value := color
        UpdateSwatchBitmap(field.swatch, color, pal)
    }

    if !hasChanges
        return

    for key, color in pendingColors {
        APPEARANCE[key] := color
        SETTINGS["appearance"][key] := color
    }
    APPEARANCE["ui_radius"] := newRadius
    APPEARANCE["card_style"] := newCardStyle
    APPEARANCE["backdrop_style"] := newBackdrop
    SETTINGS["appearance"]["ui_radius"] := newRadius
    SETTINGS["appearance"]["card_style"] := newCardStyle
    SETTINGS["appearance"]["backdrop_style"] := newBackdrop

    if (themeDDL != "") {
        SETTINGS["last_theme"] := themeDDL.Text
        if (themeDDL.Text = "Custom") {
            for key, color in pendingColors
                SETTINGS["custom_theme"][key] := color
        }
    }

    SaveSettingsFile()
    ReloadMacro()
}

global g_LiveModeNote := ""
UpdateMacroStatus(status := "", power := "", progress := "") {
    global StatusText, PowerText, ProgressText, CaughtText, LostText, SuccessRateText, LiveProgressBar, Macro, g_LiveModeNote
    static lastStatus := "", lastPower := "", lastProgress := "", lastCaught := -1, lastLost := -1

    baseStatus := (status = "" ? "---" : status)
    if (baseStatus = "OFF")
        g_LiveModeNote := ""
    note := (IsSet(g_LiveModeNote) && g_LiveModeNote != "" && baseStatus != "OFF") ? (" · " g_LiveModeNote) : ""
    nextStatus := "Status: " baseStatus note
    if (nextStatus != lastStatus && IsSet(StatusText) && StatusText) {
        StatusText.Value := nextStatus
        lastStatus := nextStatus
    }

    nextPower := "Power: " (power = "" ? "---" : power)
    if (nextPower != lastPower && IsSet(PowerText) && PowerText) {
        PowerText.Value := nextPower
        lastPower := nextPower
    }

    nextProgress := "Prog: " (progress = "" ? "---" : progress)
    if (nextProgress != lastProgress && IsSet(ProgressText) && ProgressText) {
        ProgressText.Value := nextProgress
        lastProgress := nextProgress
        if (IsSet(LiveProgressBar) && LiveProgressBar) {
            pctVal := RegExReplace(progress, "[^0-9.]", "")
            LiveProgressBar.SetPercent(pctVal != "" ? pctVal : 0)
        }
    }

    if IsSet(Macro) {
        caught := Macro.fishCaughtCount
        lost := Macro.fishLostCount
        if (caught != lastCaught || lost != lastLost) {
            lastCaught := caught
            lastLost := lost
            total := caught + lost
            successRate := total > 0 ? (caught / total) * 100.0 : 0.0

            if IsSet(CaughtText) && CaughtText {
                CaughtText.Value := caught
                CaughtText.Redraw()
            }
            if IsSet(LostText) && LostText {
                LostText.Value := lost
                LostText.Redraw()
            }
            if IsSet(SuccessRateText) && SuccessRateText {
                SuccessRateText.Value := Format("{:.1f}%", successRate)
                SuccessRateText.Redraw()
            }
        }
    }
}

UpdateHotkey(name, ctrl) {
    global SETTINGS, HOTKEYS, g_MainGui, g_HotkeySummaryText
    newKey := ctrl.Value
    oldKey := SETTINGS["hotkeys"][name]
    if (newKey = oldKey)
        return

    actionNames := Map("start_macro", "Start Macro", "stop_appraise", "Stop Appraising", "fix_roblox", "Fix Roblox", "reload", "Reload")

    if (RegExMatch(newKey, "i)^(w|a|s|d|space)$")) {
        ans := MsgBox("Bind '" StrUpper(newKey) "' to " actionNames[name] "?`n`nMovement keys can trigger StockFisch while walking in Roblox.", "Confirm Hotkey", "YesNo Icon! Default2 0x40000")
        if (ans != "Yes") {
            ctrl.Value := oldKey
            if (IsSet(g_MainGui) && g_MainGui)
                ClearInputFocus(g_MainGui)
            return
        }
    }

    if (newKey != "") {
        for actionName, assignedKey in SETTINGS["hotkeys"] {
            if (actionName != name && assignedKey = newKey) {
                ctrl.Value := oldKey
                if (IsSet(g_MainGui) && g_MainGui)
                    ClearInputFocus(g_MainGui)
                MsgBox(newKey " is already assigned to " actionNames[actionName] ". Please choose a different key.", "Hotkey Conflict")
                return
            }
        }
    }

    callback := (name = "start_macro")   ? (*) => StartMacro()
              : (name = "stop_appraise") ? (*) => StopAppraisingHotkey()
              : (name = "fix_roblox")   ? (*) => FixRoblox()
              :                           (*) => ReloadMacro()

    HotkeyManager.ChangeHotkey(oldKey, newKey, callback)
    SETTINGS["hotkeys"][name] := newKey
    HOTKEYS[name] := newKey
    if (IsSet(g_HotkeySummaryText) && g_HotkeySummaryText)
        try g_HotkeySummaryText.Value := "Start: " HOTKEYS["start_macro"] " | Fix: " HOTKEYS["fix_roblox"] " | Reload: " HOTKEYS["reload"]
    SaveSettingsFile()
    if (IsSet(g_MainGui) && g_MainGui)
        ClearInputFocus(g_MainGui)
    TrayTip("Saved Hotkey locally.", "Settings", "Mute")
}

OnLoadConfig(ddl) {
    if (ddl.Text = "No configs")
        return
    LoadConfig(ddl.Text)
}

OnSaveConfig(ddl) {
    if (ddl.Text = "No configs")
        return
    SaveConfig(ddl.Text)
    ShowConfigSavedDialog(ddl.Text)
}

OnNewConfig(ddl) {
    name := Trim(ShowConfigNameInput())
    if (name = "")
        return
    if (ddl.Text != "No configs") {
        for cfg in ListConfigs() {
            if (cfg = name) {
                ShowConfigAlert("Duplicate Name", "A config named '" name "' already exists.")
                return
            }
        }
    }
    SaveConfig(name, true)
    if (ddl.Text = "No configs")
        ddl.Delete()
    ddl.Add([name])
    ControlChooseString(name, ddl)
}

OnDeleteConfig(ddl) {
    if (ddl.Text = "No configs")
        return
    name := ddl.Text
    if (!ShowConfigConfirmDialog(name))
        return
    DeleteConfig(name)
    RefreshConfigDDL(ddl)
}

RefreshConfigDDL(ddl, selectName := "") {
    ddl.Delete()
    configs := ListConfigs()
    if (configs.Length = 0) {
        ddl.Add(["No configs"])
        ddl.Choose(1)
        return
    }
    ddl.Add(configs)
    if (selectName != "") {
        try ControlChooseString(selectName, ddl)
        catch
            ddl.Choose(1)
    } else {
        ddl.Choose(1)
    }
}

OnImportConfigs(ddl) {
    files := FileSelect("M3", , "Import configs", "Config files (*.json)")
    if (files.Length = 0)
        return

    imported := 0, lastName := "", failed := []
    for path in files {
        name := RegExReplace(RegExReplace(path, "^.*\\"), "i)\.json$")
        if (FileExist(CONFIGS_DIR "\" name ".json")) {
            choice := ShowImportCollisionDialog(name)
            if (choice = "skip")
                continue
            if (choice = "copy")
                name := FindFreeConfigName(name)
        }
        if (ImportConfigFile(path, name)) {
            imported++
            lastName := name
        } else {
            failed.Push(name)
        }
    }

    if (imported > 0)
        RefreshConfigDDL(ddl, lastName)

    if (failed.Length > 0) {
        names := ""
        for i, f in failed
            names .= (i = 1 ? "" : ", ") f
        ShowConfigAlert("Import Failed", failed.Length " file(s) could not be imported (invalid JSON?): " names)
    } else if (imported > 0) {
        ShowConfigAlert("Import Complete", imported " config(s) imported. Select one and press Load to use it.")
    }
}

OnExportConfig(ddl) {
    if (ddl.Text = "No configs")
        return
    name := ddl.Text
    if (!FileExist(CONFIGS_DIR "\" name ".json")) {
        ShowConfigAlert("Export Failed", "Config '" name "' has no saved file yet. Save it first.")
        return
    }
    dest := FileSelect("S16", A_MyDocuments "\" name ".json", "Export config", "Config files (*.json)")
    if (dest = "")
        return
    if (!RegExMatch(dest, "i)\.json$"))
        dest .= ".json"
    if (ExportConfigFile(name, dest))
        ShowConfigAlert("Export Complete", "Config '" name "' exported.")
    else
        ShowConfigAlert("Export Failed", "Could not write to that location.")
}

DimHex(hex, factor) {
    r := Round(Integer("0x" SubStr(hex, 1, 2)) * factor)
    g := Round(Integer("0x" SubStr(hex, 3, 2)) * factor)
    b := Round(Integer("0x" SubStr(hex, 5, 2)) * factor)
    return Format("{:02X}{:02X}{:02X}", r, g, b)
}

RefreshMainTotemDdls(interactive := false) {
    global MAIN, MainTotem1Ddl, MainTotem2Ddl, MainTotemModeDdl, MainTotemIntervalEdit, MainTotemEnableCb, MainTotemPublicCb

    if (interactive)
        EnsureRobloxReady(true, true)

    list1 := GetAvailableAutoTotemList(false)
    list2 := GetAvailableAutoTotemList(true)
    try MainTotem1Ddl.Delete()
    try MainTotem2Ddl.Delete()
    MainTotem1Ddl.Add(list1)
    MainTotem2Ddl.Add(list2)

    try ControlChooseString(GetPrimaryAutoTotemName(), MainTotem1Ddl)
    catch
        MainTotem1Ddl.Choose(1)

    sec := GetSecondaryAutoTotemName()
    try ControlChooseString(sec != "" ? sec : "None", MainTotem2Ddl)
    catch
        MainTotem2Ddl.Choose(1)

    MainTotemModeDdl.Choose(MAIN["auto_totem_mode"] = "interval" ? 2 : 1)
    MainTotemIntervalEdit.Value := MAIN["auto_totem_interval_sec"]
    MainTotemEnableCb.Value := MAIN["auto_totem_enabled"] ? 1 : 0
    MainTotemPublicCb.Value := MAIN["public_server_enabled"] ? 1 : 0
    UpdateMainTotemStatusUi()
}

SyncMainTotemUi() {
    global MainTotem1Ddl
    if (IsSet(MainTotem1Ddl) && MainTotem1Ddl)
        RefreshMainTotemDdls(false)
}

SaveMainTotemSettings(*) {
    global MAIN
    global MainTotem1Ddl, MainTotem2Ddl, MainTotemModeDdl, MainTotemIntervalEdit, MainTotemEnableCb, MainTotemPublicCb

    rawInterval := Trim(MainTotemIntervalEdit.Value)
    if !RegExMatch(rawInterval, "^\d+$") || (rawInterval + 0) < 1 {
        MainTotemIntervalEdit.Value := MAIN["auto_totem_interval_sec"]
        MsgBox("Interval must be a whole number greater than 0.", "Invalid Value")
        return
    }

    t1 := (MainTotem1Ddl.Text != "") ? MainTotem1Ddl.Text : "Aurora Totem"
    t2 := (MainTotem2Ddl.Text != "") ? MainTotem2Ddl.Text : "None"
    mode := (MainTotemModeDdl.Value = 2) ? "interval" : "expire"
    sec := rawInterval + 0

    PersistMainTotemFields(MainTotemEnableCb.Value ? 1 : 0, MainTotemPublicCb.Value ? 1 : 0, t1, t2, mode, sec)
    RefreshMainTotemDdls(false)
    FlashMainTotemSavedBtn()
}

AutoSaveMainTotemSelection(*) {
    global MAIN
    global MainTotem1Ddl, MainTotem2Ddl, MainTotemModeDdl, MainTotemIntervalEdit, MainTotemEnableCb, MainTotemPublicCb

    rawInterval := Trim(MainTotemIntervalEdit.Value)
    sec := (RegExMatch(rawInterval, "^\d+$") && (rawInterval + 0) > 0)
        ? (rawInterval + 0)
        : MAIN["auto_totem_interval_sec"]

    PersistMainTotemFields(
        MainTotemEnableCb.Value ? 1 : 0,
        MainTotemPublicCb.Value ? 1 : 0,
        (MainTotem1Ddl.Text != "") ? MainTotem1Ddl.Text : "Aurora Totem",
        (MainTotem2Ddl.Text != "") ? MainTotem2Ddl.Text : "None",
        (MainTotemModeDdl.Value = 2) ? "interval" : "expire",
        sec
    )
}

PersistMainTotemFields(enabled, publicSrv, t1, t2, mode, sec) {
    global MAIN, SETTINGS, CONFIGS_DIR

    for key, val in Map(
        "auto_totem_enabled", enabled,
        "public_server_enabled", publicSrv,
        "auto_totem_name", t1,
        "auto_totem_secondary", t2,
        "auto_totem_mode", mode,
        "auto_totem_interval_sec", sec
    ) {
        MAIN[key] := val
        SETTINGS["main"][key] := val
    }

    SaveSettingsFile()
    if (SETTINGS["last_config"] != "" && FileExist(CONFIGS_DIR "\" SETTINGS["last_config"] ".json"))
        SaveConfig(SETTINGS["last_config"])
    UpdateMainTotemStatusUi()
}

FlashMainTotemSavedBtn() {
    global MainTotemSaveBtn
    static REVERT_MS := 1500
    if (!IsSet(MainTotemSaveBtn) || !MainTotemSaveBtn)
        return
    try MainTotemSaveBtn.ctrl.Value := "Saved!"
    SetTimer(RevertMainTotemSavedBtn, -REVERT_MS)
}

RevertMainTotemSavedBtn(*) {
    global MainTotemSaveBtn
    if (!IsSet(MainTotemSaveBtn) || !MainTotemSaveBtn)
        return
    try MainTotemSaveBtn.ctrl.Value := "Save"
}

ClampWindowPos(w, h, prefX, prefY) {
    try {
        MonitorGetWorkArea(, &wl, &wt, &wr, &wb)
        x := Max(wl, Min(prefX, wr - w))
        y := Max(wt, Min(prefY, wb - h))
        return { x: x, y: y }
    } catch {
        return { x: prefX, y: prefY }
    }
}
