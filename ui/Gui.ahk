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
    global FULL_VER, APPEARANCE, SETTINGS

    pal := GetMaterialPalette(APPEARANCE)
    Border.DefaultColor := "0x" pal.outline
    button.DefaultTextColor := "0x" pal.text
    button.DefaultBg := "0x" pal.accent

    onTop := APPEARANCE.Has("always_on_top") ? (APPEARANCE["always_on_top"] ? 1 : 0) : 1
    opacityPct := APPEARANCE.Has("window_opacity") ? APPEARANCE["window_opacity"] : 100

    mg := Gui(onTop ? "+AlwaysOnTop" : "")
    mg.BackColor := "0x" pal.bg
    mg.Title := "OpenMacro XTernal | " FULL_VER
    mg.SetFont(, "Segoe UI")
    SetGuiIcons(mg, pal)
    ApplyMaterialWindowChrome(mg, pal)

    state := { mg: mg, ytCtrls: [], tabs: "" }
    resizeFn := (ctrl, *) => ResizeMaterialGuiTab(state, ctrl)
    MainTab := MaterialTabs(mg, 12, 8, 400, ["Home", "Appraise", "More", "Settings", "Changes", "Credits"], pal, resizeFn)
    state.tabs := MainTab

    BuildHomeTab(mg, pal, MainTab, state)
    BuildAppraiseTab(mg, pal, MainTab)
    BuildMoreFeaturesTab(mg, pal, MainTab)
    BuildSettingsTab(mg, pal, MainTab)
    BuildChangelogTab(mg, pal, MainTab)
    BuildCreditsTab(mg, pal, MainTab)

    MainTab.UseTab(0)
    ApplyMaterialControlThemes(mg, pal)
    startH := state.ytCtrls.Length ? 648 : 582
    winPos := ClampWindowPos(424, startH, 1080, 90)
    mg.Show("w424 h" startH " x" winPos.x " y" winPos.y)
    ApplyGuiOpacity(mg, opacityPct)
    UpdateRobloxUiState()
    UpdateMacroStatus("OFF", "---", "---")

    MainTab.Choose(1)
    if (SETTINGS.Has("just_updated") && SETTINGS["just_updated"]) {
        SETTINGS["just_updated"] := false
        SaveSettingsFile()
        MainTab.Choose(5)
    }

    mg.OnEvent("Close", (*) => ExitApp())
}

SetGuiIcons(mg, pal := "") {
    isDark := IsObject(pal) ? pal.isDark : true
    titleIconPath := A_ScriptDir (isDark ? "\images\OpenMacro.png" : "\images\OpenMacroBlack.png")
    taskIconPath  := A_ScriptDir "\images\OpenMacro.png"
    prevDHW := A_DetectHiddenWindows
    DetectHiddenWindows(true)
    if FileExist(titleIconPath)
        SendMessage(0x0080, 0, LoadHQIcon(titleIconPath, 16), , "ahk_id " mg.Hwnd)
    if FileExist(taskIconPath)
        SendMessage(0x0080, 1, LoadHQIcon(taskIconPath, 32), , "ahk_id " mg.Hwnd)
    DetectHiddenWindows(prevDHW)
}

ResizeMaterialGuiTab(state, ctrl) {
    static TAB_WIDTH := 424
    switch ctrl.Value {
        case 1: h := state.ytCtrls.Length ? 648 : 582
        case 2: h := 338
        case 3: h := 590
        case 4: h := 614
        case 5: h := 446
        case 6: h := 472
        default: h := 582
    }
    state.mg.Show("w" TAB_WIDTH " h" h)
}

BuildHomeTab(mg, pal, MainTab, state) {
    global MAIN, HOTKEYS, SETTINGS, USERPREFS, CONFIGS_DIR
    global RodEquipped, StatusText, PowerText, ProgressText, CaughtText, LostText, SuccessRateText

    MainTab.UseTab(1)
    MaterialCard(mg, 12, 50, 400, 222, "Tuning Adjustments", pal)

    tuningRows := [
        { key: "update_rate",         label: "Update rate",        fmt: "{:d}",   min: 1,    max: 35,   isInt: true,  dec: 0, range: "1 - 35",     title: "Update Rate",         tip: "Controls how often the macro updates its balancing decisions in milliseconds. Lower values react faster but can click too often." },
        { key: "prediction_strength", label: "Prediction strength", fmt: "{:.1f}", min: 1.0,  max: 20.0, isInt: false, dec: 1, range: "1.0 - 20.0", title: "Prediction Strength", tip: "Controls how far ahead the macro predicts the player bar's movement. Higher values react earlier." },
        { key: "neutral_duty_cycle",  label: "Neutral duty cycle",  fmt: "{:.1f}", min: 0.20, max: 0.60, isInt: false, dec: 2, range: "0.20 - 0.60",title: "Neutral duty cycle",  tip: "Sets the base hold-versus-release bias while balancing. Higher values hold more often." },
        { key: "close_threshold",     label: "Close threshold",     fmt: "{:.2f}", min: 0.01, max: 0.10, isInt: false, dec: 2, range: "0.01 - 0.10",title: "Close Threshold",     tip: "How close the fish and player bar positions must be before fine balancing begins." },
        { key: "velocity_damping",    label: "Velocity damping",    fmt: "{:d}",   min: 10.0, max: 60.0, isInt: true,  dec: 0, range: "10 - 60",    title: "Velocity Damping",    tip: "How fast the player bar can move before fine balancing switches back to stronger correction." },
        { key: "proportional_gain",   label: "Proportional gain",   fmt: "{:.2f}", min: 0.10, max: 1.50, isInt: false, dec: 2, range: "0.10 - 1.50",title: "Proportional Gain",   tip: "How strongly the macro reacts to position error." },
        { key: "derivative_gain",     label: "Derivative gain",     fmt: "{:.2f}", min: 0.00, max: 1.00, isInt: false, dec: 2, range: "0.00 - 1.00",title: "Derivative Gain",     tip: "How strongly the macro reacts to movement speed to damp swaying." },
        { key: "edge_boundary",       label: "Edge boundary",       fmt: "{:.2f}", min: 0.02, max: 0.30, isInt: false, dec: 2, range: "0.02 - 0.30",title: "Edge Boundary",       tip: "How close the bar can get to either edge before forcing recovery." }
    ]

    for idx, row in tuningRows {
        ry := 78 + (idx - 1) * 23
        mg.AddText("x26 y" ry " w138 h19 c" pal.text " +Background" pal.surface, row.label).SetFont("s9")
        AddHelpBadge(mg, 170, ry + 1, row.title, row.tip, pal)
        editCtrl := mg.AddEdit("x216 y" (ry - 1) " w56 h20", Format(row.fmt, MAIN[row.key]))
        mg.AddText("x282 y" ry " w116 h19 c" pal.subText " +Background" pal.surface, row.range).SetFont("s9")
        BindTuningField(editCtrl, row)
    }

    MaterialCard(mg, 12, 280, 400, 116, "Live Session", pal)
    mg.AddText("x26 y306 w94 h19 c" pal.subText " +Background" pal.surface, "Rod Equipped:").SetFont("s9")
    RodEquipped := mg.AddText("x122 y306 w276 h19 c" pal.accent " +Background" pal.surface, GetRodDisplayText())
    RodEquipped.SetFont("s9 bold")

    StatusText      := mg.AddText("x26 y330 w210 h19 c" pal.text " +Background" pal.surface, "Status: ---")
    PowerText       := mg.AddText("x26 y350 w210 h19 c" pal.text " +Background" pal.surface, "Power: ---")
    ProgressText    := mg.AddText("x26 y370 w210 h19 c" pal.text " +Background" pal.surface, "Progress: ---")
    CaughtText      := mg.AddText("x244 y330 w154 h19 c" pal.text " +Background" pal.surface, "Caught: 0")
    LostText        := mg.AddText("x244 y350 w154 h19 c" pal.text " +Background" pal.surface, "Lost: 0")
    SuccessRateText := mg.AddText("x244 y370 w154 h19 c" pal.text " +Background" pal.surface, "Success Rate: 0.0%")
    for lbl in [StatusText, PowerText, ProgressText, CaughtText, LostText, SuccessRateText]
        lbl.SetFont("s9")

    MaterialCard(mg, 12, 404, 400, 70, "Quick Hotkeys", pal)
    hkSummary := "Start: " HOTKEYS["start_macro"] "   |   Fix: " HOTKEYS["fix_roblox"] "   |   Reload: " HOTKEYS["reload"]
    mg.AddText("x26 y434 w272 h20 c" pal.text " +Background" pal.surface, hkSummary).SetFont("s9")
    editHkBtn := button(mg, "Edit Keys", 312, 430, {w: 86, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    editHkBtn.OnEvent("Click", (*) => MainTab.Choose(4))

    MaterialCard(mg, 12, 482, 400, 88, "Profiles & Config", pal)
    configList := ListConfigs()
    ddlItems := configList.Length > 0 ? configList : ["No configs"]
    ConfigDDL := mg.AddDDL("x26 y509 w164 h200", ddlItems)
    lastConfig := SETTINGS.Has("last_config") ? SETTINGS["last_config"] : ""
    if (lastConfig != "" && configList.Length > 0) {
        try ControlChooseString(lastConfig, ConfigDDL)
        catch
            ConfigDDL.Choose(1)
    } else {
        ConfigDDL.Choose(1)
    }

    LoadConfigBtn   := button(mg, "Load", 198, 508, {w: 45, h: 24, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    SaveConfigBtn   := button(mg, "Save", 247, 508, {w: 45, h: 24, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    NewConfigBtn    := button(mg, "New",  296, 508, {w: 45, h: 24, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    DeleteConfigBtn := button(mg, "Del",  345, 508, {w: 50, h: 24, variant: "outlined", bg: pal.surface, textColor: pal.text, parentBg: pal.surface, fontSize: 9})

    LoadConfigBtn.OnEvent("Click", (*) => OnLoadConfig(ConfigDDL))
    SaveConfigBtn.OnEvent("Click", (*) => OnSaveConfig(ConfigDDL))
    NewConfigBtn.OnEvent("Click", (*) => OnNewConfig(ConfigDDL))
    DeleteConfigBtn.OnEvent("Click", (*) => OnDeleteConfig(ConfigDDL))

    OpenConfigsBtn := mg.AddText("x26 y542 w104 h18 c" pal.accent " +Background" pal.surface, "Configs folder")
    OpenConfigsBtn.SetFont("s9 underline")
    OpenConfigsBtn.OnEvent("Click", (*) => Run("explorer.exe `"" CONFIGS_DIR "`""))

    ImportConfigsBtn := mg.AddText("x136 y542 w48 h18 c" pal.accent " +Background" pal.surface, "Import")
    ImportConfigsBtn.SetFont("s9 underline")
    ImportConfigsBtn.OnEvent("Click", (*) => OnImportConfigs(ConfigDDL))

    ExportConfigBtn := mg.AddText("x190 y542 w48 h18 c" pal.accent " +Background" pal.surface, "Export")
    ExportConfigBtn.SetFont("s9 underline")
    ExportConfigBtn.OnEvent("Click", (*) => OnExportConfig(ConfigDDL))

    OpenAdvSettingsBtn := mg.AddText("x284 y542 w112 h18 Right c" pal.accent " +Background" pal.surface, "Adv. Settings")
    OpenAdvSettingsBtn.SetFont("s9 bold underline")
    OpenAdvSettingsBtn.OnEvent("Click", (*) => GetAdvSettingsGui())

    if (IsYouTubePromptDue(USERPREFS)) {
        ytCard := MaterialCard(mg, 12, 578, 400, 60, "", pal)
        ytTitle := mg.AddText("x26 y588 w190 h18 c" pal.text " +Background" pal.surface, "OpenMacro on YouTube")
        ytTitle.SetFont("s10 bold")
        ytBody := mg.AddText("x26 y609 w190 h18 c" pal.subText " +Background" pal.surface, "Guides and updates for XTernal.")
        ytBody.SetFont("s8")
        ytLater := button(mg, "Later", 224, 594, {w: 80, h: 28, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
        ytSub := button(mg, "Subscribe", 312, 594, {w: 86, h: 28, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
        ytLater.OnEvent("Click", (*) => HideYtBanner(state))
        ytSub.OnEvent("Click", (*) => (HideYtBanner(state), SubscribeToYouTube(USERPREFS)))
        state.ytCtrls := [ytCard, ytTitle, ytBody, ytLater.bgCtrl, ytLater.ctrl, ytSub.bgCtrl, ytSub.ctrl]
        RecordYouTubePromptShown(USERPREFS)
    }
}

BindTuningField(editCtrl, row) {
    editCtrl.OnEvent("LoseFocus", (*) => ValidateAndSaveMain(row.key, editCtrl, row.min, row.max, row.isInt, row.dec))
}

HideYtBanner(state) {
    for ctrl in state.ytCtrls {
        try ctrl.Visible := false
        state.tabs.Untrack(ctrl)
    }
    state.ytCtrls.Length := 0
    ResizeMaterialGuiTab(state, state.tabs)
}

BuildAppraiseTab(mg, pal, MainTab) {
    global MAIN, HOTKEYS, AutoAppraise, AltarEnchantToggle, AppraiseStatusText

    MainTab.UseTab(2)
    MaterialCard(mg, 12, 50, 400, 134, "Appraise Settings", pal)

    AutoAppraise := MaterialSwitch(mg, 26, 80, MAIN["auto_appraise_enabled"], pal.surface, pal)
    mg.AddText("x72 y81 w260 h19 c" pal.text " +Background" pal.surface, "Master Switch (" HOTKEYS["start_macro"] " runs Appraise)").SetFont("s9")
    AddHelpBadge(mg, 378, 82, "Master Switch", "When on, starting the macro appraises instead of fishing.", pal)

    Border(mg, 26, 109, 372, 1, pal.outline)

    mg.AddText("x26 y122 w106 h19 c" pal.text " +Background" pal.surface, "Target Mutation").SetFont("s9")
    AddHelpBadge(mg, 136, 123, "Mutation", "Pick your desired mutation for Auto Appraise.", pal)

    mutationItems := ["Mythical", "Abyssal", "Glossy", "Electric", "Negative", "Amber", "Fossilized", "Silver", "Darkened", "Scorched", "Albino", "Lunar", "Mosaic", "Translucent", "Shiny", "Big", "Midas", "Hexed", "Frozen", "Sparkling"]
    savedMutation := Trim(MAIN["auto_appraise_mutation"])
    if (savedMutation != "" && !HasArrayValue(mutationItems, savedMutation))
        mutationItems.Push(savedMutation)

    addBtn := button(mg, "+", 226, 119, {w: 24, h: 22, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 10})
    AutoAppraiseMutation := mg.AddDDL("x256 y119 w140 h140", mutationItems)
    try ControlChooseString(savedMutation, AutoAppraiseMutation)
    catch
        AutoAppraiseMutation.Choose(1)

    AppraiseStatusText := mg.AddText("x26 y153 w370 h22 c" pal.accent " +Background" pal.surface, "Status: Ready.")
    AppraiseStatusText.SetFont("s9 bold")

    AutoAppraise.OnEvent("Click", SaveAutoAppraiseEnabled)
    AutoAppraiseMutation.OnEvent("Change", SaveAutoAppraiseMutation)
    addBtn.OnEvent("Click", (*) => OnAddMutationClicked(AutoAppraiseMutation))

    MaterialCard(mg, 12, 194, 400, 132, "How to Use", pal)
    guideLines := [
        "• Hold the fish you want appraised before starting.",
        "• Stand right next to the Appraiser NPC.",
        "• Press " HOTKEYS["start_macro"] " to start appraising, " HOTKEYS["stop_appraise"] " to stop.",
        "• Webhook alerts when your target mutation lands."
    ]
    for idx, line in guideLines
        mg.AddText("x26 y" (222 + (idx - 1) * 23) " w370 h19 c" pal.subText " +Background" pal.surface, line).SetFont("s9")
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

BuildSettingsTab(mg, pal, MainTab) {
    global SETTINGS, APPEARANCE, APPDATA_DIR

    MainTab.UseTab(4)
    MaterialCard(mg, 12, 50, 400, 136, "Hotkeys", pal)

    hkRows := [
        { key: "start_macro",   label: "Start Macro",     def: "F1", tip: "" },
        { key: "stop_appraise", label: "Stop Appraising", def: "F2", tip: "" },
        { key: "fix_roblox",    label: "Fix Roblox",      def: "F3", tip: "Re-attaches XTernal to Roblox and reloads offsets for your build." },
        { key: "reload",        label: "Reload Macro",    def: "F4", tip: "" }
    ]
    for idx, row in hkRows {
        ry := 78 + (idx - 1) * 25
        mg.AddText("x26 y" ry " w120 h19 c" pal.text " +Background" pal.surface, row.label).SetFont("s9")
        if (row.tip != "")
            AddHelpBadge(mg, 148, ry + 1, row.label, row.tip, pal)
        val := SETTINGS["hotkeys"].Has(row.key) ? SETTINGS["hotkeys"][row.key] : row.def
        hkCtrl := mg.AddHotkey("x294 y" (ry - 1) " w102 h21", val)
        BindHotkeyControl(hkCtrl, row.key)
    }

    MaterialCard(mg, 12, 194, 400, 406, "Appearance & Material UI", pal)
    builtInThemes := GetBuiltInThemes()
    themeNames := []
    for name, _ in builtInThemes
        themeNames.Push(name)
    themeNames.Push("Custom")

    mg.AddText("x26 y222 w130 h19 c" pal.text " +Background" pal.surface, "Theme Preset").SetFont("s9")
    ThemeDDL := mg.AddDDL("x236 y220 w160 h220", themeNames)
    lastTheme := SETTINGS.Has("last_theme") ? SETTINGS["last_theme"] : "Custom"
    try ControlChooseString(lastTheme != "" ? lastTheme : "Custom", ThemeDDL)
    catch
        ThemeDDL.Choose(themeNames.Length)

    mg.AddText("x26 y252 w130 h19 c" pal.text " +Background" pal.surface, "Corner Style").SetFont("s9")
    RadiusDDL := mg.AddDDL("x236 y250 w160 h120", ["Material (12px)", "Soft (6px)", "Sharp (0px)"])
    curRad := APPEARANCE.Has("ui_radius") ? (APPEARANCE["ui_radius"] + 0) : 12
    RadiusDDL.Choose(curRad >= 10 ? 1 : (curRad >= 4 ? 2 : 3))

    mg.AddText("x26 y282 w130 h19 c" pal.text " +Background" pal.surface, "Card Surface").SetFont("s9")
    CardStyleDDL := mg.AddDDL("x236 y280 w160 h120", ["Elevated", "Outlined", "Flat"])
    curStyle := APPEARANCE.Has("card_style") ? APPEARANCE["card_style"] : "Elevated"
    try ControlChooseString(curStyle, CardStyleDDL)
    catch
        CardStyleDDL.Choose(1)

    mg.AddText("x26 y312 w130 h19 c" pal.text " +Background" pal.surface, "Window Opacity").SetFont("s9")
    OpacityDDL := mg.AddDDL("x236 y310 w160 h140", ["100%", "95%", "90%", "85%", "80%", "75%"])
    curOpacity := APPEARANCE.Has("window_opacity") ? (APPEARANCE["window_opacity"] + 0) : 100
    try ControlChooseString(curOpacity "%", OpacityDDL)
    catch
        OpacityDDL.Choose(1)

    mg.AddText("x26 y343 w160 h19 c" pal.text " +Background" pal.surface, "Always on Top").SetFont("s9")
    curOnTop := APPEARANCE.Has("always_on_top") ? APPEARANCE["always_on_top"] : 1
    AlwaysOnTopSw := MaterialSwitch(mg, 360, 342, curOnTop, pal.surface, pal)

    Border(mg, 26, 372, 372, 1, pal.outline)

    colorSpecs := [
        { key: "accent_color", label: "Accent Color" },
        { key: "bg_color",     label: "Background" },
        { key: "text_color",   label: "Text Color" },
        { key: "border_color", label: "Outline / Border" }
    ]
    appearanceFields := []
    for idx, spec in colorSpecs {
        cy := 384 + (idx - 1) * 28
        hexVal := NormalizeHexColor(APPEARANCE[spec.key])
        mg.AddText("x26 y" cy " w150 h19 c" pal.text " +Background" pal.surface, spec.label).SetFont("s9")
        hexEdit := mg.AddEdit("x266 y" (cy - 1) " w82 h21 Limit6", hexVal)
        swHbm := CreateRoundedRectHBitmap(38, 21, Min(pal.radius, 6), hexVal, pal.outline, 1.0, pal.surface)
        swatch := mg.AddPicture("x356 y" (cy - 1) " w38 h21", "HBITMAP:*" swHbm)
        field := { key: spec.key, ctrl: hexEdit, swatch: swatch, label: spec.label }
        appearanceFields.Push(field)
        BindColorFieldEvents(mg, field, ThemeDDL, pal)
    }

    mg.AddText("x26 y498 w370 h18 c" pal.subText " +Background" pal.surface, "Click any swatch to pick a color. Press Apply to reload UI.").SetFont("s8")

    openDataBtn := button(mg, "Data Folder", 26, 522, {w: 96, h: 28, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    resetThemeBtn := button(mg, "Defaults", 206, 522, {w: 84, h: 28, variant: "outlined", bg: pal.surface, textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    applyThemeBtn := button(mg, "Apply", 298, 522, {w: 98, h: 28, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})

    mg.AddText("x26 y562 w370 h18 c" pal.subText " +Background" pal.surface, "App auto-update disabled (Roblox offsets auto-update).").SetFont("s8")

    ThemeDDL.OnEvent("Change", (*) => ApplyThemePreset(ThemeDDL, builtInThemes, appearanceFields, pal))
    OpacityDDL.OnEvent("Change", (ctrl, *) => ApplyLiveOpacity(mg, ctrl))
    AlwaysOnTopSw.OnEvent("Click", (ctrl, *) => ApplyLiveAlwaysOnTop(mg, ctrl))
    openDataBtn.OnEvent("Click", (*) => Run("explorer.exe `"" APPDATA_DIR "`""))
    resetThemeBtn.OnEvent("Click", (*) => ResetAppearanceToDefaults())
    applyThemeBtn.OnEvent("Click", (*) => ApplyAppearanceChanges(appearanceFields, RadiusDDL, CardStyleDDL, ThemeDDL))
}

BindHotkeyControl(ctrl, key) {
    ctrl.OnEvent("Change", (c, *) => UpdateHotkey(key, c))
}

BindColorFieldEvents(mg, field, ThemeDDL, pal) {
    field.swatch.OnEvent("Click", (*) => OnSwatchPicked(mg, field, ThemeDDL, pal))
    field.ctrl.OnEvent("Change", (*) => OnHexTyped(field, ThemeDDL, pal))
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
    swatch.Value := "HBITMAP:*" hbm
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
    SETTINGS["last_theme"] := "Default"
    SaveSettingsFile()
    ReloadMacro()
}

BuildChangelogTab(mg, pal, MainTab) {
    global FULL_VER

    MainTab.UseTab(5)
    MaterialCard(mg, 12, 50, 400, 384, "Version " FULL_VER "  |  Dec 2026", pal)

    changelog := [
        "Added Material Design 3 UI with dark inputs, hover highlights, and color picker.",
        "Added Corner Style, Card Surface, Window Opacity, Always on Top, and 6 new themes.",
        "Added pure-memory Black Fairy Macro (all skins, F1 integration, FPS-adaptive).",
        "Added Altar Enchant Master Switch (auto relic search, highest stack, auto-stop).",
        "Added Multi-Totem support (all hotbar totems, up to 2 totems, live world checks).",
        "Added Harpoon Auto-Pull (Standard & Crystal Crasher) and Spear Auto-Stab.",
        "Added Halibut Harpoon tracking, cast recovery, multi-Roblox support, and DPI clamp."
    ]

    y := 82
    mg.SetFont("s9 norm", "Segoe UI")
    for note in changelog {
        mg.AddText("x26 y" y " w12 h18 c" pal.accent " +Background" pal.surface, "•")
        lbl := mg.AddText("x42 y" y " w354 +0x80 c" pal.text " +Background" pal.surface, note)
        lbl.GetPos(, , , &height)
        y += height + 10
    }
    mg.SetFont()
}

BuildCreditsTab(mg, pal, MainTab) {
    MainTab.UseTab(6)
    MaterialCard(mg, 12, 50, 400, 102, "", pal)
    omLogoPath := A_ScriptDir (pal.isDark ? "\images\OpenMacro.png" : "\images\OpenMacroBlack.png")
    if FileExist(omLogoPath)
        mg.AddPicture("x26 y72 w44 h38 +Background" pal.surface, "HBITMAP:*" LoadHQBitmap(omLogoPath, 44, 38))
    mg.AddText("x82 y63 w310 h26 c" pal.text " +Background" pal.surface, "OpenMacro XTernal").SetFont("s14 bold")
    mg.AddText("x82 y91 w310 h19 +0x80 c" pal.accent " +Background" pal.surface, "Fork & Mods by feedyjk").SetFont("s9 bold")
    mg.AddText("x82 y112 w310 h19 c" pal.subText " +Background" pal.surface, "Original by Misery  |  Maintained by Shinkting").SetFont("s8")

    MaterialCard(mg, 12, 160, 400, 266, "License & Legal Notice", pal)
    legalNotice := "Copyright (c) 2026 (@anorexc)`n`n"
        . "Licensed under the GNU Affero General Public License, version 3.0 only (AGPL-3.0-only). See LICENSE and NOTICE in the project root.`n`n"
        . "This program comes with ABSOLUTELY NO WARRANTY. Redistribution or network use requires making the full corresponding source available under AGPL-3.0.`n`n"
        . "Third-party libraries under library/ keep their respective licenses."
    mg.AddText("x26 y190 w370 h188 c" pal.subText " +Background" pal.surface, legalNotice).SetFont("s8")

    licLink := mg.AddText("x26 y394 w140 h18 c" pal.accent " +Background" pal.surface, "View AGPL-3.0 License")
    webLink := mg.AddText("x190 y394 w95 h18 c" pal.accent " +Background" pal.surface, "openmacro.net")
    dcLink  := mg.AddText("x296 y394 w100 h18 Right c" pal.accent " +Background" pal.surface, "Discord Server")
    for link in [licLink, webLink, dcLink]
        link.SetFont("s9 underline")
    licLink.OnEvent("Click", (*) => Run(A_ScriptDir "\LICENSE"))
    webLink.OnEvent("Click", (*) => Run("https://openmacro.net"))
    dcLink.OnEvent("Click", (*) => Run("https://discord.gg/openmacro"))

    mg.AddText("x14 y438 w396 h18 Center c" pal.subText " +Background" pal.bg, "AGPL-3.0-only  |  100% Read-Only Memory").SetFont("s8")
}

BuildMoreFeaturesTab(mg, pal, MainTab) {
    global MAIN, HOTKEYS, AltarEnchantToggle, BlackFairyStatusText, AltarEnchantStatusText, HarpoonSpearStatusText
    global MainTotem1Ddl, MainTotem2Ddl, MainTotemModeDdl, MainTotemIntervalEdit, MainTotemEnableCb, MainTotemPublicCb, MainTotemSaveBtn, MainTotemStatusText

    MainTab.UseTab(3)

    MaterialCard(mg, 12, 50, 400, 90, "Black Fairy", pal)
    bfSw := MaterialSwitch(mg, 26, 78, IsBlackFairyEnabled(), pal.surface, pal)
    bfSw.OnEvent("Click", (ctrl, *) => SetBlackFairyEnabled(ctrl.Value))
    mg.AddText("x72 y79 w320 h19 c" pal.text " +Background" pal.surface, "Enable Black Fairy Macro (runs with " HOTKEYS["start_macro"] ")").SetFont("s9")
    BlackFairyStatusText := mg.AddText("x26 y104 w370 h19 c" pal.accent " +Background" pal.surface, "")
    BlackFairyStatusText.SetFont("s9 bold")
    UpdateBlackFairyStatusUi()
    mg.AddText("x26 y122 w370 h16 c" pal.subText " +Background" pal.surface, "Pure-memory skillcheck reader (works with all rod skins).").SetFont("s8")

    MaterialCard(mg, 12, 148, 400, 92, "Altar Enchant (Master Switch)", pal)
    AltarEnchantToggle := MaterialSwitch(mg, 26, 176, MAIN["altar_enchant_enabled"], pal.surface, pal)
    AltarEnchantToggle.OnEvent("Click", SaveAltarEnchantEnabled)
    mg.AddText("x72 y177 w260 h19 c" pal.text " +Background" pal.surface, "Master Switch (" HOTKEYS["start_macro"] " enchants at Altar)").SetFont("s9")
    AddHelpBadge(mg, 378, 178, "Altar Enchant Master Switch", "When on, pressing " HOTKEYS["start_macro"] " auto-equips Enchant Relics via ``, enchants at Keepers Altar, and stops at maximum power.", pal)
    AltarEnchantStatusText := mg.AddText("x26 y202 w370 h19 c" pal.accent " +Background" pal.surface, "Status: Ready.")
    AltarEnchantStatusText.SetFont("s9 bold")
    mg.AddText("x26 y221 w370 h18 +0x80 c" pal.subText " +Background" pal.surface, "Stand at Keepers Altar, press " HOTKEYS["start_macro"] " (auto-picks & stops full).").SetFont("s8")

    MaterialCard(mg, 12, 248, 400, 188, "Auto Totem (Multi-Totem)", pal)
    mg.AddText("x26 y277 w56 h19 c" pal.text " +Background" pal.surface, "Totem 1").SetFont("s9")
    MainTotem1Ddl := mg.AddDDL("x86 y274 w196 h180")
    scanBtn := button(mg, "Scan", 290, 274, {w: 106, h: 22, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    scanBtn.OnEvent("Click", (*) => RefreshMainTotemDdls(true))

    mg.AddText("x26 y305 w56 h19 c" pal.text " +Background" pal.surface, "Totem 2").SetFont("s9")
    MainTotem2Ddl := mg.AddDDL("x86 y302 w196 h180")
    AddHelpBadge(mg, 290, 305, "Multi-Totem", "Pick Totem 1 and optional Totem 2. On Expire checks live weather/cycle; Interval pops every N seconds.", pal)

    mg.AddText("x26 y333 w56 h19 c" pal.text " +Background" pal.surface, "Mode").SetFont("s9")
    MainTotemModeDdl := mg.AddDDL("x86 y330 w110 h100", ["On Expire", "Interval"])
    mg.AddText("x204 y333 w58 h19 c" pal.text " +Background" pal.surface, "Every (s)").SetFont("s9")
    MainTotemIntervalEdit := mg.AddEdit("x266 y330 w60 h21", MAIN["auto_totem_interval_sec"])

    MainTotemEnableCb := MaterialSwitch(mg, 26, 363, MAIN["auto_totem_enabled"], pal.surface, pal)
    mg.AddText("x68 y364 w46 h19 c" pal.text " +Background" pal.surface, "Enable").SetFont("s9")
    MainTotemPublicCb := MaterialSwitch(mg, 122, 363, MAIN["public_server_enabled"], pal.surface, pal)
    mg.AddText("x164 y364 w86 h19 c" pal.text " +Background" pal.surface, "Public Server").SetFont("s9")
    MainTotemSaveBtn := button(mg, "Save", 290, 360, {w: 106, h: 26, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    MainTotemSaveBtn.OnEvent("Click", SaveMainTotemSettings)
    MainTotem1Ddl.OnEvent("Change", AutoSaveMainTotemSelection)
    MainTotem2Ddl.OnEvent("Change", AutoSaveMainTotemSelection)
    MainTotemModeDdl.OnEvent("Change", AutoSaveMainTotemSelection)
    MainTotemEnableCb.OnEvent("Click", AutoSaveMainTotemSelection)
    MainTotemPublicCb.OnEvent("Click", AutoSaveMainTotemSelection)
    MainTotemStatusText := mg.AddText("x26 y393 w370 h18 +0x80 c" pal.accent " +Background" pal.surface, "")
    MainTotemStatusText.SetFont("s9 bold")
    mg.AddText("x26 y413 w370 h16 +0x80 c" pal.subText " +Background" pal.surface, "Supports all hotbar totems (Aurora auto-uses Sundial if Day).").SetFont("s8")
    RefreshMainTotemDdls(false)

    MaterialCard(mg, 12, 444, 400, 132, "Harpoon & Spear", pal)
    hpSw := MaterialSwitch(mg, 26, 473, IsHarpoonPullEnabled(), pal.surface, pal)
    hpSw.OnEvent("Click", (ctrl, *) => SetHarpoonPullEnabled(ctrl.Value))
    mg.AddText("x68 y474 w116 h19 c" pal.text " +Background" pal.surface, "Harpoon Auto-Pull").SetFont("s9")

    crySw := MaterialSwitch(mg, 196, 473, IsHarpoonCrystalMode(), pal.surface, pal)
    crySw.OnEvent("Click", (ctrl, *) => SetHarpoonCrystalMode(ctrl.Value))
    mg.AddText("x238 y474 w158 h19 c" pal.text " +Background" pal.surface, "Crystal Crasher (2x)").SetFont("s9")

    spSw := MaterialSwitch(mg, 26, 502, IsSpearStabEnabled(), pal.surface, pal)
    spSw.OnEvent("Click", (ctrl, *) => SetSpearStabEnabled(ctrl.Value))
    mg.AddText("x68 y503 w280 h19 c" pal.text " +Background" pal.surface, "Spear Auto-Stab (LMB / RMB)").SetFont("s9")

    HarpoonSpearStatusText := mg.AddText("x26 y531 w370 h19 c" pal.accent " +Background" pal.surface, "")
    HarpoonSpearStatusText.SetFont("s9 bold")
    UpdateHarpoonSpearStatusUi()
    mg.AddText("x26 y551 w370 h16 c" pal.subText " +Background" pal.surface, "Auto-clicks PULL! and spear LMB/RMB while Roblox is focused.").SetFont("s8")
}

SaveAutoAppraiseEnabled(ctrl, *) {
    global MAIN, AltarEnchantToggle
    enabled := ctrl.Value ? 1 : 0
    MAIN["auto_appraise_enabled"] := enabled
    if (enabled) {
        MAIN["altar_enchant_enabled"] := 0
        if (IsSet(AltarEnchantToggle) && AltarEnchantToggle)
            AltarEnchantToggle.Value := 0
    }
}

SaveAltarEnchantEnabled(ctrl, *) {
    global MAIN, AutoAppraise
    enabled := ctrl.Value ? 1 : 0
    MAIN["altar_enchant_enabled"] := enabled
    if (enabled) {
        MAIN["auto_appraise_enabled"] := 0
        if (IsSet(AutoAppraise) && AutoAppraise)
            AutoAppraise.Value := 0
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
    global RodEquipped
    if IsSet(RodEquipped) && RodEquipped
        RodEquipped.Text := GetRodDisplayText()
    UpdateMainTotemStatusUi()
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

ApplyAppearanceChanges(appearanceFields, radiusDDL, cardStyleDDL, themeDDL := "") {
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
    curRad := APPEARANCE.Has("ui_radius") ? (APPEARANCE["ui_radius"] + 0) : 12
    curStyle := APPEARANCE.Has("card_style") ? APPEARANCE["card_style"] : "Elevated"
    hasChanges := hasChanges || (newRadius != curRad) || (newCardStyle != curStyle)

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
    SETTINGS["appearance"]["ui_radius"] := newRadius
    SETTINGS["appearance"]["card_style"] := newCardStyle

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

UpdateMacroStatus(status := "", power := "", progress := "") {
    global StatusText, PowerText, ProgressText, CaughtText, LostText, SuccessRateText, Macro
    static lastStatus := "", lastPower := "", lastProgress := "", lastCaught := -1, lastLost := -1

    nextStatus := "Status: " (status = "" ? "---" : status)
    if (nextStatus != lastStatus && IsSet(StatusText) && StatusText) {
        StatusText.Value := nextStatus
        lastStatus := nextStatus
    }

    nextPower := "Power: " (power = "" ? "---" : power)
    if (nextPower != lastPower && IsSet(PowerText) && PowerText) {
        PowerText.Value := nextPower
        lastPower := nextPower
    }

    nextProgress := "Progress: " (progress = "" ? "---" : progress)
    if (nextProgress != lastProgress && IsSet(ProgressText) && ProgressText) {
        ProgressText.Value := nextProgress
        lastProgress := nextProgress
    }

    if IsSet(Macro) {
        caught := Macro.fishCaughtCount
        lost := Macro.fishLostCount
        if (caught != lastCaught || lost != lastLost) {
            lastCaught := caught
            lastLost := lost
            total := caught + lost
            successRate := total > 0 ? (caught / total) * 100.0 : 0.0

            if IsSet(CaughtText) && CaughtText
                CaughtText.Value := "Caught: " caught
            if IsSet(LostText) && LostText
                LostText.Value := "Lost: " lost
            if IsSet(SuccessRateText) && SuccessRateText
                SuccessRateText.Value := "Success Rate: " Format("{:.1f}", successRate) "%"
        }
    }
}

UpdateHotkey(name, ctrl) {
    global SETTINGS
    newKey := ctrl.Value
    oldKey := SETTINGS["hotkeys"][name]
    if (newKey = oldKey)
        return

    if (newKey != "") {
        actionNames := Map("start_macro", "Start Macro", "stop_appraise", "Stop Appraising", "fix_roblox", "Fix Roblox", "reload", "Reload")
        for actionName, assignedKey in SETTINGS["hotkeys"] {
            if (actionName != name && assignedKey = newKey) {
                ctrl.Value := oldKey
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
    SaveSettingsFile()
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
