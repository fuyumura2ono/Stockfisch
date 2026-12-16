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
    global APPEARANCE, MAIN, SETTINGS, WEBHOOK, USERPREFS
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

    MainTab := MaterialTabs(mg, 12, 8, 400, ["Macro", "Totem", "Webhook", "Sov", "Hunt", "Enchant"], pal)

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

    MaterialCard(mg, 12, 262, 400, 172, "Fishing", pal)

    mg.AddText("x26 y290 w150 h19 c" pal.text " +Background" pal.surface, "Fishing Action Delay").SetFont("s9")
    AddHelpBadge(mg, 196, 291, "Fishing Action Delay", "Minimum time between hold and release state changes during the reel minigame.", pal)
    FishingActionDelay := AddMaterialEdit(mg, 284, 287, 112, 21, "", "", pal, pal.surface)

    mg.AddText("x26 y317 w150 h19 c" pal.text " +Background" pal.surface, "Completion Threshold").SetFont("s9")
    AddHelpBadge(mg, 196, 318, "Completion Threshold", "Progress percentage considered caught to exit the reel phase.", pal)
    CompletionThreshold := AddMaterialEdit(mg, 284, 314, 112, 21, "", "", pal, pal.surface)

    mg.AddText("x26 y344 w150 h19 c" pal.text " +Background" pal.surface, "Shake Interval").SetFont("s9")
    AddHelpBadge(mg, 196, 345, "Shake Interval", "Milliseconds between shake inputs while waiting for a bite.", pal)
    ShakeInterval := AddMaterialEdit(mg, 284, 341, 112, 21, "", "", pal, pal.surface)

    mg.AddText("x26 y371 w150 h19 c" pal.text " +Background" pal.surface, "Lullaby Mode").SetFont("s9")
    LullabyMode := mg.AddDDL("x284 y369 w112 h100", ["Prismatic/Serenity", "Quickening", "Strenghtening", "Resistant", "Fortuitous"])
    SaveFishBtn := button(mg, "Save", 296, 400, {w: 100, h: 25, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})

    MainTab.UseTab(2)
    MaterialCard(mg, 12, 50, 400, 170, "Auto Totem Settings", pal)

    mg.AddText("x26 y78 w90 h19 c" pal.text " +Background" pal.surface, "Primary Totem").SetFont("s9")
    TotemDdlCheckBtn := button(mg, "Scan", 216, 75, {w: 58, h: 22, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    TotemDdlCheckBtn.OnEvent("Click", (*) => RefreshTotemDdl("", true))
    TotemDdl := mg.AddDropDownList("x284 y75 w112 h140")

    mg.AddText("x26 y106 w90 h19 c" pal.text " +Background" pal.surface, "Use Mode").SetFont("s9")
    AddHelpBadge(mg, 216, 107, "Use Mode", "On Expire checks live weather/cycle; Interval pops every N seconds between catches.", pal)
    UseModeDdl := mg.AddDDL("x284 y104 w112 h100", ["On Expire", "Interval"])
    UseModeDdl.Choose(1)

    mg.AddText("x26 y134 w110 h19 c" pal.text " +Background" pal.surface, "Interval (sec)").SetFont("s9")
    AddHelpBadge(mg, 216, 135, "Interval (sec)", "Cooldown between totem pops in Interval mode.", pal)
    TotemInterval := AddMaterialEdit(mg, 284, 131, 112, 21, "15", "", pal, pal.surface)

    Border(mg, 26, 162, 370, 1, pal.outline)
    AutoTotemEnabled := MaterialSwitch(mg, 26, 177, MAIN["auto_totem_enabled"], pal.surface, pal)
    mg.AddText("x68 y178 w52 h19 c" pal.text " +Background" pal.surface, "Enable").SetFont("s9")
    PublicServerEnabled := MaterialSwitch(mg, 130, 177, MAIN["public_server_enabled"], pal.surface, pal)
    mg.AddText("x172 y178 w96 h19 c" pal.text " +Background" pal.surface, "Public Server").SetFont("s9")
    SaveTotemBtn := button(mg, "Save", 296, 174, {w: 100, h: 25, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    mg.AddText("x26 y228 w372 h18 c" pal.subText " +Background" pal.bg, "Supports all hotbar totems (Totem 1 + 2 also editable in More tab).").SetFont("s8")

    MainTab.UseTab(3)
    MaterialCard(mg, 12, 50, 400, 92, "Webhook Endpoint", pal)
    WebhookUrlEdit := AddMaterialEdit(mg, 26, 75, 272, 22, "", "", pal, pal.surface)
    TestWebhookBtn := button(mg, "Test", 308, 75, {w: 88, h: 23, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})

    WebhookEnabled := MaterialSwitch(mg, 26, 108, WEBHOOK["webhook_enabled"], pal.surface, pal)
    mg.AddText("x68 y109 w50 h19 c" pal.text " +Background" pal.surface, "Enable").SetFont("s9")
    mg.AddText("x130 y109 w88 h19 c" pal.text " +Background" pal.surface, "Interval (min)").SetFont("s9")
    WebhookInterval := AddMaterialEdit(mg, 222, 106, 76, 22, "", "", pal, pal.surface)
    SaveWebhookBtn := button(mg, "Save", 308, 106, {w: 88, h: 23, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})

    MaterialCard(mg, 12, 150, 400, 148, "Summary Fields", pal)
    SummaryFishCb         := MaterialSwitch(mg, 26, 178, WEBHOOK["webhook_summary_fish"], pal.surface, pal)
    mg.AddText("x68 y179 w130 h19 c" pal.text " +Background" pal.surface, "Fish Caught/Lost").SetFont("s9")
    SummarySuccessRateCb  := MaterialSwitch(mg, 26, 206, WEBHOOK["webhook_summary_success_rate"], pal.surface, pal)
    mg.AddText("x68 y207 w130 h19 c" pal.text " +Background" pal.surface, "Success Rate").SetFont("s9")
    SummaryRodCb          := MaterialSwitch(mg, 26, 234, WEBHOOK["webhook_summary_rod"], pal.surface, pal)
    mg.AddText("x68 y235 w130 h19 c" pal.text " +Background" pal.surface, "Rod").SetFont("s9")
    SummaryConfigCb       := MaterialSwitch(mg, 26, 262, WEBHOOK["webhook_summary_config"], pal.surface, pal)
    mg.AddText("x68 y263 w130 h19 c" pal.text " +Background" pal.surface, "Active Config").SetFont("s9")

    SummaryTotemStateCb   := MaterialSwitch(mg, 214, 178, WEBHOOK["webhook_summary_totem_state"], pal.surface, pal)
    mg.AddText("x256 y179 w136 h19 c" pal.text " +Background" pal.surface, "Auto Totem State").SetFont("s9")
    SummaryTotemPopsCb    := MaterialSwitch(mg, 214, 206, WEBHOOK["webhook_summary_totem_pops"], pal.surface, pal)
    mg.AddText("x256 y207 w136 h19 c" pal.text " +Background" pal.surface, "Totems Popped").SetFont("s9")
    SummarySessionTimeCb  := MaterialSwitch(mg, 214, 234, WEBHOOK["webhook_summary_session_time"], pal.surface, pal)
    mg.AddText("x256 y235 w136 h19 c" pal.text " +Background" pal.surface, "Session Runtime").SetFont("s9")
    SummaryCastTimeoutsCb := MaterialSwitch(mg, 214, 262, WEBHOOK["webhook_summary_cast_timeouts"], pal.surface, pal)
    mg.AddText("x256 y263 w136 h19 c" pal.text " +Background" pal.surface, "Cast Timeouts").SetFont("s9")

    MaterialCard(mg, 12, 306, 400, 128, "Alerts", pal)
    AlertTotemFailedCb := MaterialSwitch(mg, 26, 334, WEBHOOK["webhook_alert_totem_failed"], pal.surface, pal)
    mg.AddText("x68 y335 w136 h19 c" pal.text " +Background" pal.surface, "Totem Failed").SetFont("s9")

    AlertAppraiseGoalCb := MaterialSwitch(mg, 214, 334, WEBHOOK["webhook_alert_appraise_goal"], pal.surface, pal)
    mg.AddText("x256 y335 w140 h19 c" pal.text " +Background" pal.surface, "Appraise Goal").SetFont("s9")

    AlertQuestDoneCb := MaterialSwitch(mg, 26, 362, WEBHOOK["webhook_alert_quest_done"], pal.surface, pal)
    mg.AddText("x68 y363 w200 h19 c" pal.text " +Background" pal.surface, "Quest Completed").SetFont("s9")

    mg.AddText("x26 y393 w74 h18 c" pal.subText " +Background" pal.surface, "Fish Alert").SetFont("s9")
    AlertFishNamesEdit := AddMaterialEdit(mg, 102, 390, 294, 21, "", "", pal, pal.surface)
    mg.AddText("x26 y414 w370 h15 +0x80 c" pal.subText " +Background" pal.surface, "Comma-separated fish names (e.g. Megalodon, Scylla, Bloop Fish).").SetFont("s8")

    MainTab.UseTab(4)
    MaterialCard(mg, 12, 50, 400, 170, "Sovereign Recharge", pal)
    mg.AddText("x26 y78 w110 h19 c" pal.text " +Background" pal.surface, "Relic").SetFont("s9")
    AddHelpBadge(mg, 240, 79, "Relic", "Relic used to refill Keeperbound rod power. Only non-mutated relics are used.", pal)
    RechargeRelicDdl := mg.AddDDL("x268 y75 w128 h200", SOVEREIGN_RECHARGE_RELICS)

    mg.AddText("x26 y106 w150 h19 c" pal.text " +Background" pal.surface, "Recharge Below (%)").SetFont("s9")
    AddHelpBadge(mg, 240, 107, "Recharge Below", "Recharging begins between casts at or below this power percent.", pal)
    RechargeMin := AddMaterialEdit(mg, 268, 103, 128, 21, "", "", pal, pal.surface)

    mg.AddText("x26 y134 w150 h19 c" pal.text " +Background" pal.surface, "Recharge Up To (%)").SetFont("s9")
    AddHelpBadge(mg, 240, 135, "Recharge Up To", "Uses relics one at a time until power reaches this percentage.", pal)
    RechargeMax := AddMaterialEdit(mg, 268, 131, 128, 21, "", "", pal, pal.surface)

    Border(mg, 26, 162, 370, 1, pal.outline)
    RechargeEnabled := MaterialSwitch(mg, 26, 177, MAIN["sovereign_recharge_enabled"], pal.surface, pal)
    mg.AddText("x68 y178 w64 h19 c" pal.text " +Background" pal.surface, "Enable").SetFont("s9")
    SaveRechargeBtn := button(mg, "Save", 296, 174, {w: 100, h: 25, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    mg.AddText("x26 y228 w372 h18 c" pal.subText " +Background" pal.bg, "Requires the Enchant Anywhere gamepass.").SetFont("s8")

    MainTab.UseTab(5)
    MaterialCard(mg, 12, 50, 400, 198, "Hunt Detect (Swift)", pal)
    mg.AddText("x26 y82 w370 h96 c" pal.text " +Background" pal.surface, "Never miss a rare spawn. Swift watches and pings your Discord when hunts begin (Kraken, Megalodon, Leviathan, Sovereign Surge, and more).").SetFont("s9")
    mg.AddText("x26 y184 w370 h18 c" pal.subText " +Background" pal.surface, "Not available in free XTernal.").SetFont("s8")
    HuntDetectPitch := mg.AddText("x26 y212 w370 h20 c" pal.accent " +Background" pal.surface, "Unlock Hunt Detect with Swift ->")
    HuntDetectPitch.SetFont("s9 bold underline")
    HuntDetectPitch.OnEvent("Click", (*) => Run("https://openmacro.net/products"))

    MainTab.UseTab(6)
    MaterialCard(mg, 12, 50, 400, 198, "Auto Enchant (Swift)", pal)
    mg.AddText("x26 y82 w370 h96 c" pal.text " +Background" pal.surface, "Roll any target enchant automatically with Swift, or use the free Altar Enchant Master Switch in the More tab to fill Keeperbound power.").SetFont("s9")
    mg.AddText("x26 y184 w370 h18 c" pal.subText " +Background" pal.surface, "Full enchant-rolling catalog is Swift-only.").SetFont("s8")
    EnchantPitch := mg.AddText("x26 y212 w370 h20 c" pal.accent " +Background" pal.surface, "Unlock Auto Enchant with Swift ->")
    EnchantPitch.SetFont("s9 bold underline")
    EnchantPitch.OnEvent("Click", (*) => Run("https://openmacro.net/products"))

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

    ApplyUseMode(*) {
        TotemInterval.Enabled := (UseModeDdl.Value = 2)
    }

    UseModeDdl.OnEvent("Change", ApplyUseMode)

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
        try ControlChooseString(USERPREFS["lullaby_mode"], LullabyMode)
        catch
            LullabyMode.Choose(1)

        AutoTotemEnabled.Value := MAIN["auto_totem_enabled"]
        PublicServerEnabled.Value := MAIN["public_server_enabled"]
        UseModeDdl.Choose(MAIN["auto_totem_mode"] = "interval" ? 2 : 1)
        TotemInterval.Value := MAIN["auto_totem_interval_sec"]
        ApplyUseMode()

        RechargeEnabled.Value := MAIN["sovereign_recharge_enabled"]
        RechargeRelicDdl.Choose(GetSovereignRechargeRelic())
        RechargeMin.Value := GetSovereignRechargeMinPercent()
        RechargeMax.Value := GetSovereignRechargeMaxPercent()

        WebhookUrlEdit.Value := WEBHOOK["webhook_url"]
        WebhookEnabled.Value := WEBHOOK["webhook_enabled"]
        WebhookInterval.Value := WEBHOOK["webhook_summary_interval_min"]

        SummaryFishCb.Value := WEBHOOK["webhook_summary_fish"]
        SummarySuccessRateCb.Value := WEBHOOK["webhook_summary_success_rate"]
        SummaryRodCb.Value := WEBHOOK["webhook_summary_rod"]
        SummaryConfigCb.Value := WEBHOOK["webhook_summary_config"]
        SummaryTotemStateCb.Value := WEBHOOK["webhook_summary_totem_state"]
        SummaryTotemPopsCb.Value := WEBHOOK["webhook_summary_totem_pops"]
        SummarySessionTimeCb.Value := WEBHOOK["webhook_summary_session_time"]
        SummaryCastTimeoutsCb.Value := WEBHOOK["webhook_summary_cast_timeouts"]
        AlertTotemFailedCb.Value := WEBHOOK["webhook_alert_totem_failed"]
        AlertAppraiseGoalCb.Value := WEBHOOK["webhook_alert_appraise_goal"]
        AlertQuestDoneCb.Value := WEBHOOK["webhook_alert_quest_done"]
        AlertFishNamesEdit.Value := WEBHOOK["webhook_alert_fish_names"]
    }

    RefreshTotemDdl(preferredName := "", interactive := false) {
        currentName := preferredName != "" ? preferredName : TotemDdl.Text
        if (currentName = "No Totems found" || currentName = "")
            currentName := GetPrimaryAutoTotemName()

        if (interactive)
            EnsureRobloxReady(true, true)

        totems := GetAvailableAutoTotemList(false)
        try TotemDdl.Delete()
        TotemDdl.Add(totems)

        if (currentName != "") {
            try ControlChooseString(currentName, TotemDdl)
            catch
                TotemDdl.Choose(1)
        } else {
            TotemDdl.Choose(1)
        }
    }

    SaveTotemSettings(*) {
        rawInterval := Trim(TotemInterval.Value)
        previousInterval := MAIN["auto_totem_interval_sec"]

        if !RegExMatch(rawInterval, "^\d+$") || (rawInterval + 0) < 1 {
            TotemInterval.Value := previousInterval
            MsgBox("Interval must be a whole number greater than 0.", "Invalid Value")
            return
        }

        selectedTotem := (TotemDdl.Text = "" || TotemDdl.Text = "No Totems found") ? "Aurora Totem" : TotemDdl.Text
        selectedMode := (UseModeDdl.Value = 2) ? "interval" : "expire"
        intervalSec := rawInterval + 0

        for key, val in Map(
            "auto_totem_enabled", AutoTotemEnabled.Value,
            "public_server_enabled", PublicServerEnabled.Value,
            "auto_totem_name", selectedTotem,
            "auto_totem_mode", selectedMode,
            "auto_totem_interval_sec", intervalSec
        ) {
            MAIN[key] := val
            SETTINGS["main"][key] := val
        }

        PersistMainSettings()
        RefreshTotemDdl(selectedTotem)
        SyncMainTotemUi()
        SaveTotemBtn.ctrl.Value := "Saved!"
        SetTimer(RevertTotemBtn, -1500)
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
            "sovereign_recharge_min_percent", minPercent + 0,
            "sovereign_recharge_max_percent", maxPercent + 0)
        {
            MAIN[key] := value
            SETTINGS["main"][key] := value
        }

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

        USERPREFS["lullaby_mode"] := LullabyMode.Text
        SETTINGS["user"]["lullaby_mode"] := LullabyMode.Text

        PersistMainSettings()
        LoadAdvFields()
        SaveFishBtn.ctrl.Value := "Saved!"
        SetTimer(RevertFishBtn, -1500)
    }

    RevertFishBtn(*) {
        try SaveFishBtn.ctrl.Value := "Save"
    }

    RevertTotemBtn(*) {
        try SaveTotemBtn.ctrl.Value := "Save"
    }

    SendTestWebhook(*) {
        url := Trim(WebhookUrlEdit.Value)
        if (url = "") {
            MsgBox("Enter a webhook URL first.", "Webhook")
            return
        }
        try {
            payload := '{"flags":32768,"components":[{"type":17,"accent_color":5763719,"components":[{"type":10,"content":"## StockFisch Webhook Test\nYour webhook is configured correctly."}]}]}'
            wr := ComObject("WinHttp.WinHttpRequest.5.1")
            wr.Open("POST", url "?with_components=true", false)
            wr.SetRequestHeader("Content-Type", "application/json")
            wr.Send(payload)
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

    LoadAdvFields()
    RefreshTotemDdl(MAIN["auto_totem_name"])

    SaveCastBtn.OnEvent("Click", SaveCastSettings)
    SaveFishBtn.OnEvent("Click", SaveFishSettings)
    SaveTotemBtn.OnEvent("Click", SaveTotemSettings)
    SaveRechargeBtn.OnEvent("Click", SaveRechargeSettings)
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
    AlertFishNamesEdit.OnEvent("LoseFocus", (*) => PersistWebhookFlag("webhook_alert_fish_names", Trim(AlertFishNamesEdit.Value)))

    ApplyMaterialControlThemes(mg, pal)
    mg.Show(GuiShowOpts)
    ApplyGuiOpacity(mg, opacityPct, pal)
    MainTab.Choose(1)
    hwnd := mg.Hwnd
}
