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

GetAdvSettingsGui() {
    global APPEARANCE, MAIN, SETTINGS, USERPREFS
    static hwnd := 0

    if (hwnd && WinExist("ahk_id " hwnd)) {
        WinActivate("ahk_id " hwnd)
        return
    }

    pal := GetMaterialPalette(APPEARANCE)
    onTop := APPEARANCE.Has("always_on_top") ? (APPEARANCE["always_on_top"] ? 1 : 0) : 1
    opacityPct := APPEARANCE.Has("window_opacity") ? APPEARANCE["window_opacity"] : 100

    advPos := ClampWindowPos(424, 446, 640, 100)
    GuiShowOpts := "w424 h446 x" advPos.x " y" advPos.y

    mg := Gui(onTop ? "+AlwaysOnTop" : "")
    mg.BackColor := "0x" pal.bg
    mg.Title := "Advanced Settings"
    mg.SetFont(, "Segoe UI")
    ApplyMaterialWindowChrome(mg, pal)

    button.DefaultTextColor := "0x" pal.text
    button.DefaultBg := "0x" pal.accent

    advFocusSink := InstallSafeFocusGuard(mg)
    MainTab := MaterialTabs(mg, 12, 8, 400, ["Macro", "Sov"], pal)

    MainTab.UseTab(1)
    MaterialCard(mg, 12, 50, 400, 204, "Casting", pal)

    mg.AddText("x26 y78 w130 h19 c" pal.text " +Background" pal.surface, "Cast Mode").SetFont("s9")
    AddHelpBadge(mg, 196, 79, "Cast Mode", "Perfect uses a high fixed threshold, Short uses a low threshold, and Custom uses your Cast Power Threshold.", pal)
    CastMode := mg.AddDDL("x284 y75 w112", ["Perfect", "Short", "Custom"])

    mg.AddText("x26 y105 w150 h19 c" pal.text " +Background" pal.surface, "Cast Power Threshold").SetFont("s9")
    AddHelpBadge(mg, 196, 106, "Cast Power Threshold", "Used only in Custom cast mode. Releases once cast bar reaches this percent.", pal)
    CastPowerThreshold := AddMaterialEdit(mg, 284, 102, 112, 21, "", "", pal, pal.surface)

    mg.AddText("x26 y132 w150 h19 c" pal.text " +Background" pal.surface, "Cast Timeout (s)").SetFont("s9")
    AddHelpBadge(mg, 196, 133, "Cast Timeout", "Minimum 5 seconds before giving up waiting for cast bar or bite.", pal)
    CastTimeout := AddMaterialEdit(mg, 284, 129, 112, 21, "", "", pal, pal.surface)

    mg.AddText("x26 y159 w150 h19 c" pal.text " +Background" pal.surface, "Cycle Start Delay").SetFont("s9")
    AddHelpBadge(mg, 196, 160, "Cycle Start Delay", "Extra wait at the start of each cycle before casting or popping totems.", pal)
    PreCastDelay := AddMaterialEdit(mg, 284, 156, 112, 21, "", "", pal, pal.surface)

    mg.AddText("x26 y186 w150 h19 c" pal.text " +Background" pal.surface, "Post-Cast Delay").SetFont("s9")
    AddHelpBadge(mg, 196, 187, "Post-Cast Delay", "Wait after cast release before starting the shake phase.", pal)
    PostCastDelay := AddMaterialEdit(mg, 284, 183, 112, 21, "", "", pal, pal.surface)

    Border(mg, 26, 212, 370, 1, pal.outline)
    CastOnTimeout := MaterialSwitch(mg, 26, 223, MAIN["cast_on_timeout"], pal.surface, pal)
    mg.AddText("x68 y224 w130 h19 c" pal.text " +Background" pal.surface, "Cast on Timeout").SetFont("s9")
    SaveCastBtn := button(mg, "Save", 296, 220, {w: 100, h: 25, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})

    MaterialCard(mg, 12, 262, 400, 144, "Fishing", pal)

    mg.AddText("x26 y290 w150 h19 c" pal.text " +Background" pal.surface, "Fishing Action Delay").SetFont("s9")
    AddHelpBadge(mg, 196, 291, "Fishing Action Delay", "Minimum time between hold and release state changes during the reel minigame.", pal)
    FishingActionDelay := AddMaterialEdit(mg, 284, 287, 112, 21, "", "", pal, pal.surface)

    mg.AddText("x26 y317 w150 h19 c" pal.text " +Background" pal.surface, "Completion Threshold").SetFont("s9")
    AddHelpBadge(mg, 196, 318, "Completion Threshold", "Progress percentage considered caught to exit the reel phase.", pal)
    CompletionThreshold := AddMaterialEdit(mg, 284, 314, 112, 21, "", "", pal, pal.surface)

    mg.AddText("x26 y344 w150 h19 c" pal.text " +Background" pal.surface, "Shake Interval").SetFont("s9")
    AddHelpBadge(mg, 196, 345, "Shake Interval", "Milliseconds between shake inputs while waiting for a bite.", pal)
    ShakeInterval := AddMaterialEdit(mg, 284, 341, 112, 21, "", "", pal, pal.surface)

    SaveFishBtn := button(mg, "Save", 296, 372, {w: 100, h: 25, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})

    MainTab.UseTab(2)
    MaterialCard(mg, 12, 50, 400, 198, "Sovereign Recharge", pal)
    mg.AddText("x26 y78 w110 h19 c" pal.text " +Background" pal.surface, "Relic").SetFont("s9")
    AddHelpBadge(mg, 240, 79, "Relic", "Relic used to refill Keeperbound rod power. Choose clean or mutated relics below.", pal)
    RechargeRelicDdl := mg.AddDDL("x268 y75 w128 h200", SOVEREIGN_RECHARGE_RELICS)

    mg.AddText("x26 y106 w150 h19 c" pal.text " +Background" pal.surface, "Recharge Below (%)").SetFont("s9")
    AddHelpBadge(mg, 240, 107, "Recharge Below", "Recharging begins between casts at or below this power percent.", pal)
    RechargeMin := AddMaterialEdit(mg, 268, 103, 128, 21, "", "", pal, pal.surface)

    mg.AddText("x26 y134 w150 h19 c" pal.text " +Background" pal.surface, "Recharge Up To (%)").SetFont("s9")
    AddHelpBadge(mg, 240, 135, "Recharge Up To", "Uses relics one at a time until power reaches this percentage.", pal)
    RechargeMax := AddMaterialEdit(mg, 268, 131, 128, 21, "", "", pal, pal.surface)

    mg.AddText("x26 y162 w175 h19 c" pal.text " +Background" pal.surface, "Use Mutated Relics").SetFont("s9")
    AddHelpBadge(mg, 240, 163, "Use Mutated Relics", "OFF = clean relics only (mutation:no). ON = random mutated relics (mutation:yes).", pal)
    RechargeMutated := MaterialSwitch(mg, 360, 161, IsSovereignRechargeUseMutated(), pal.surface, pal)

    Border(mg, 26, 190, 370, 1, pal.outline)
    RechargeEnabled := MaterialSwitch(mg, 26, 205, MAIN["sovereign_recharge_enabled"], pal.surface, pal)
    mg.AddText("x68 y206 w64 h19 c" pal.text " +Background" pal.surface, "Enable").SetFont("s9")
    SaveRechargeBtn := button(mg, "Save", 296, 202, {w: 100, h: 25, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    mg.AddText("x26 y256 w372 h18 c" pal.subText " +Background" pal.bg, "Requires the Enchant Anywhere gamepass.").SetFont("s8")

    MainTab.UseTab(0)

    ApplyCastMode(showPopup := false, *) {
        switch CastMode.Text {
            case "Perfect":
                CastPowerThreshold.Value := "96%"
                CastPowerThreshold.Enabled := false
                if (showPopup)
                    InfoPopup.Show("Perfect Cast Warning", "Fisch shifts your character slightly on high-power casts (>11%). Overnight Perfect mode may eventually step into water.")
            case "Short":
                CastPowerThreshold.Value := "10%"
                CastPowerThreshold.Enabled := false
            case "Custom":
                CastPowerThreshold.Value := MAIN["cast_power_custom"] "%"
                CastPowerThreshold.Enabled := true
        }
    }

    CastMode.OnEvent("Change", (*) => ApplyCastMode(true))

    LoadAdvFields() {
        switch MAIN["cast_mode"] {
            case "short":  CastMode.Choose(2)
            case "custom": CastMode.Choose(3)
            default:       CastMode.Choose(1)
        }
        ApplyCastMode()
        if (MAIN["cast_mode"] = "custom")
            CastPowerThreshold.Value := MAIN["cast_power_custom"] "%"

        CastTimeout.Value := MAIN["cast_timeout_ms"] / 1000
        PreCastDelay.Value := MAIN["pre_cast_delay_ms"]
        PostCastDelay.Value := MAIN["post_cast_delay_ms"]
        CastOnTimeout.Value := MAIN["cast_on_timeout"]

        FishingActionDelay.Value := MAIN["fishing_action_delay_ms"]
        CompletionThreshold.Value := Format("{:.1f}", MAIN["completion_threshold"]) "%"
        ShakeInterval.Value := MAIN["shake_interval_ms"]

        RechargeEnabled.Value := MAIN["sovereign_recharge_enabled"]
        RechargeRelicDdl.Choose(GetSovereignRechargeRelic())
        RechargeMutated.Value := IsSovereignRechargeUseMutated()
        RechargeMin.Value := GetSovereignRechargeMinPercent()
        RechargeMax.Value := GetSovereignRechargeMaxPercent()
    }

    PersistMainSettings() {
        SaveSettingsFile()
        if (SETTINGS["last_config"] != "" && FileExist(CONFIGS_DIR "\" SETTINGS["last_config"] ".json"))
            SaveConfig(SETTINGS["last_config"])
    }

    SaveRechargeSettings(*) {
        minPercent := Trim(RegExReplace(RechargeMin.Value, "%"))
        maxPercent := Trim(RegExReplace(RechargeMax.Value, "%"))
        if (!IsNumber(minPercent) || !IsNumber(maxPercent) || minPercent < 0 || maxPercent > 100 || minPercent >= maxPercent) {
            LoadAdvFields()
            MsgBox("Use numbers from 0 to 100, with Recharge Below lower than Recharge Up To.", "Invalid Value")
            return
        }

        for key, value in Map(
            "sovereign_recharge_enabled", RechargeEnabled.Value,
            "sovereign_recharge_relic", RechargeRelicDdl.Text,
            "sovereign_recharge_use_mutated", RechargeMutated.Value,
            "sovereign_recharge_min_percent", minPercent + 0,
            "sovereign_recharge_max_percent", maxPercent + 0)
        {
            MAIN[key] := value
            SETTINGS["main"][key] := value
        }
        global Macro
        if (IsSet(Macro) && IsObject(Macro))
            Macro.rechargeSearchTyped := false

        PersistMainSettings()
        SaveRechargeBtn.ctrl.Value := "Saved!"
        SetTimer(RevertRechargeBtn, -1500)
    }

    RevertRechargeBtn(*) {
        try SaveRechargeBtn.ctrl.Value := "Save"
    }

    SaveCastSettings(*) {
        modeMap := Map(1, "perfect", 2, "short", 3, "custom")
        MAIN["cast_mode"] := modeMap[CastMode.Value]
        SETTINGS["main"]["cast_mode"] := MAIN["cast_mode"]

        if (CastMode.Text = "Custom") {
            raw := RegExReplace(CastPowerThreshold.Value, "%")
            if (IsNumber(raw)) {
                v := Max(1.0, Min(100.0, raw + 0.0))
                MAIN["cast_power_custom"] := v
                SETTINGS["main"]["cast_power_custom"] := v
            }
        }

        raw := Trim(CastTimeout.Value)
        if (IsNumber(raw) && raw + 0 >= 0) {
            v := Max(GetMinCastTimeoutMs(), Round(raw * 1000))
            MAIN["cast_timeout_ms"] := v
            SETTINGS["main"]["cast_timeout_ms"] := v
        }

        for key, ctrl in Map("pre_cast_delay_ms", PreCastDelay, "post_cast_delay_ms", PostCastDelay) {
            raw := Trim(ctrl.Value)
            if (IsInteger(raw) && raw + 0 >= 0) {
                MAIN[key] := raw + 0
                SETTINGS["main"][key] := raw + 0
            }
        }

        MAIN["cast_on_timeout"] := CastOnTimeout.Value
        SETTINGS["main"]["cast_on_timeout"] := CastOnTimeout.Value

        PersistMainSettings()
        LoadAdvFields()
        SaveCastBtn.ctrl.Value := "Saved!"
        SetTimer(RevertCastBtn, -1500)
    }

    RevertCastBtn(*) {
        try SaveCastBtn.ctrl.Value := "Save"
    }

    SaveFishSettings(*) {
        for key, ctrl in Map("fishing_action_delay_ms", FishingActionDelay, "shake_interval_ms", ShakeInterval) {
            raw := Trim(ctrl.Value)
            if (IsInteger(raw) && raw + 0 >= 0) {
                MAIN[key] := raw + 0
                SETTINGS["main"][key] := raw + 0
            }
        }

        raw := Trim(RegExReplace(CompletionThreshold.Value, "%"))
        if (IsNumber(raw)) {
            v := Max(0.0, Min(100.0, raw + 0.0))
            MAIN["completion_threshold"] := v
            SETTINGS["main"]["completion_threshold"] := v
        }

        PersistMainSettings()
        LoadAdvFields()
        SaveFishBtn.ctrl.Value := "Saved!"
        SetTimer(RevertFishBtn, -1500)
    }

    RevertFishBtn(*) {
        try SaveFishBtn.ctrl.Value := "Save"
    }

    LoadAdvFields()

    SaveCastBtn.OnEvent("Click", SaveCastSettings)
    SaveFishBtn.OnEvent("Click", SaveFishSettings)
    SaveRechargeBtn.OnEvent("Click", SaveRechargeSettings)
    ApplyMaterialControlThemes(mg, pal)
    mg.Show(GuiShowOpts)
    ApplyGuiOpacity(mg, opacityPct, pal)
    MainTab.Choose(1)
    ClearGuiInputFocus(mg, advFocusSink, true)
    hwnd := mg.Hwnd
}
