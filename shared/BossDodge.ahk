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

global BOSS_DODGE_PAD := 0.03
global BOSS_FALLBACK_BAR_HALF_W := 0.15
global BOSS_LASER_FALLBACK_HALF_W := 0.075
global BOSS_SCORCH_MIN_WIDTH := 0.08
global BOSS_SWORD_HALF_W := 0.045
global BOSS_BANG_HALF_W := 0.065
global BOSS_SUNRAY_MIN_HALF_W := 0.075
global BOSS_SPOTLIGHT_SCALE := 0.20
global BOSS_SPOTLIGHT_MIN_HALF_W := 0.075
global BOSS_ESCAPE_OVERSHOOT := 0.12
global BOSS_DODGE_TEXT_HALF_W := 0.065
global BOSS_SWORD_MIN_Y := -18.0
global BOSS_SWORD_MAX_Y := 1.5
global BOSS_FALLBACK_GRID_STEPS := 20
global BOSS_FALLBACK_FISH_TIEBREAK := 0.05
global g_BossDeepLogEnabled := false
global g_BossDeepLogBtn := 0
global g_LiveBossHazardTag := ""
global g_LiveBossHazardAt := 0

SetLiveBossHazardTag(tag) {
    global g_LiveBossHazardTag, g_LiveBossHazardAt
    g_LiveBossHazardTag := tag
    g_LiveBossHazardAt := A_TickCount
}

GetLiveBossHazardTag() {
    global g_LiveBossHazardTag, g_LiveBossHazardAt
    if (g_LiveBossHazardTag = "" || (A_TickCount - g_LiveBossHazardAt) > 850)
        return ""
    return g_LiveBossHazardTag
}

_FormatBossHazardTag(hazards) {
    if (!IsObject(hazards) || hazards.Length = 0)
        return "Dodging Hazard"
    h := hazards[1]
    raw := (h.Length >= 3) ? StrLower(h[3]) : ""
    if InStr(raw, "lase")
        return "Dodging Laser"
    if InStr(raw, "proj")
        return "Dodging Projectile"
    if InStr(raw, "whirl")
        return "Dodging Whirlpool"
    if InStr(raw, "sun")
        return "Dodging SunRay"
    if InStr(raw, "scorch") || InStr(raw, "spot")
        return "Dodging Scorch"
    if InStr(raw, "wave") || InStr(raw, "wyvern")
        return "Dodging Wave"
    if InStr(raw, "trap")
        return "Dodging Trap"
    return "Dodging Hazard"
}

IsBossDeepLogEnabled() {
    global g_BossDeepLogEnabled
    return g_BossDeepLogEnabled
}

SetBossDeepLogEnabled(enabled) {
    global g_BossDeepLogEnabled, g_BossDeepLogBtn, APPDATA_DIR
    g_BossDeepLogEnabled := enabled ? true : false
    if (IsObject(g_BossDeepLogBtn) && g_BossDeepLogBtn.HasOwnProp("ctrl"))
        try g_BossDeepLogBtn.ctrl.Value := g_BossDeepLogEnabled ? "Deep Log: ON" : "Deep Log: OFF"
    if (g_BossDeepLogEnabled) {
        try {
            dir := APPDATA_DIR "\rod-data"
            if !DirExist(dir)
                DirCreate(dir)
            FileAppend("`n=== DEEP LOG ARMED " FormatTime(, "yyyy-MM-dd HH:mm:ss") " ===`n", dir "\boss_deep_ui.log", "UTF-8")
        }
        SetTimer(PollBossDeepLogStandalone, 150)
    } else {
        SetTimer(PollBossDeepLogStandalone, 0)
    }
}

ToggleBossDeepLog(btn := "") {
    global g_BossDeepLogEnabled, g_BossDeepLogBtn
    if (IsObject(btn))
        g_BossDeepLogBtn := btn
    SetBossDeepLogEnabled(!g_BossDeepLogEnabled)
}

PollBossDeepLogStandalone() {
    global g_BossDeepLogEnabled
    if (!g_BossDeepLogEnabled || !IsMemoryReady())
        return
    try {
        ctx := GetReelBarContext()
        if (!ctx || !ctx.bar)
            return
        fx := ctx.fish ? ReadFramePosition(ctx.fish).X : ""
        bx := ctx.playerbar ? ReadFramePosition(ctx.playerbar).X : ""
        LogBossDeepUiSnapshot(ctx, fx, bx)
    }
}

LogBossDeepUiSnapshot(ctx, fishX, barX) {
    global g_BossDeepLogEnabled, Macro, APPDATA_DIR, ROD, OFFSETS
    static lastReel := 0, reelStartAt := 0, lastAt := 0, lastState := Map(), lastTopGuis := Map()

    if (!g_BossDeepLogEnabled)
        return
    now := A_TickCount
    if (lastAt && (now - lastAt) < 100)
        return
    lastAt := now

    reel := IsCachedAddrValid(Macro.reelGuiAddr, "reel") ? Macro.reelGuiAddr : GetReelGui()
    if (!reel)
        return

    dir := APPDATA_DIR "\rod-data"
    path := dir "\boss_deep_ui.log"
    out := ""

    if (reel != lastReel) {
        lastReel := reel
        reelStartAt := now
        lastState := Map()
        lastTopGuis := Map()
        ps := ReadReelProgressSpeed(ctx)
        bw := (ctx && ctx.HasOwnProp("playerSize")) ? Round(ctx.playerSize.X, 3) : ""
        out .= "`n=== NEW REEL " FormatTime(, "yyyy-MM-dd HH:mm:ss") " rod='" ROD "' fish=" (fishX != "" ? Round(fishX, 3) : "") " bar=" (barX != "" ? Round(barX, 3) : "") " barW=" bw " ps=" ps " ===`n"
    }

    dt := now - reelStartAt
    prog := GetFishingCompletionPercent()

    ; Track ALL visible PlayerGui top-level children during the reel/boss fight.
    pg := FindPlayerGui()
    if (pg) {
        for top in ReadChildren(pg) {
            tNm := ReadInstanceName(top)
            tCls := ReadClassName(top)
            tVis := IsTopGuiVisible(top) ? 1 : 0
            tKey := tNm "|" top
            if (tVis && !lastTopGuis.Has(tKey)) {
                lastTopGuis[tKey] := 1
                out .= "[+" dt "ms p=" prog "] TOP_GUI " tNm " [" tCls "] vis=1 kids=" ReadChildren(top).Length "`n"
            }
        }
    }

    ; Walk reel deeply (depth 8, up to 3000 nodes) and log EVERY new/changed node.
    stack := [{ addr: reel, p: "reel", d: 0 }]
    visited := 0
    while (stack.Length && visited < 3000) {
        e := stack.Pop()
        n := e.addr
        visited += 1
        cls := ""
        try cls := ReadClassName(n)
        isGui := (cls != "" && cls != "ScreenGui" && cls != "Folder" && InStr(cls, "UI") != 1)
        vis := 1
        if (e.d > 0 && isGui) {
            try vis := ReadGuiObjectVisible(n) ? 1 : 0
        }
        px := "", py := "", sx := "", sy := "", abStr := "", rotStr := "", txt := "", img := ""
        if (isGui) {
            try {
                p := ReadFramePosition(n)
                px := IsReasonableGuiScale(p.X) ? Round(p.X, 3) : "?"
                py := IsReasonableGuiScale(p.Y) ? Round(p.Y, 3) : "?"
            }
            try {
                s := ReadFrameSize(n)
                sx := IsReasonableGuiScale(s.X) ? Round(s.X, 3) : "?"
                sy := IsReasonableGuiScale(s.Y) ? Round(s.Y, 3) : "?"
            }
            try {
                b := ReadGuiBounds(n)
                if (b)
                    abStr := " abs=(" Round(b.x) "," Round(b.y) "," Round(b.w) "x" Round(b.h) ")"
            }
            try {
                if (OFFSETS.Has("FrameRotation")) {
                    rot := ReadFrameRotation(n)
                    if (rot != "" && Abs(rot) > 0.01)
                        rotStr := " rot=" Round(rot, 1)
                }
            }
            try {
                if (cls = "TextLabel" || cls = "TextButton")
                    txt := Trim(RegExReplace(ReadGuiText(n), "<[^>]+>"))
            }
            try {
                if ((cls = "ImageLabel" || cls = "ImageButton") && OFFSETS.Has("Image"))
                    img := ReadPropertyString(n, ["Image"])
            }
        }

        qp := (IsNumber(px) ? Round(px * 40) : px) "," (IsNumber(py) ? Round(py * 40) : py)
        sig := cls "|" vis "|" txt "|" img "|" qp "|" sx "x" sy "|" abStr "|" rotStr
        key := e.p "|" n
        isCore := (e.p = "reel/bar/fish" || e.p = "reel/bar/playerbar" || e.p = "reel/bar/progress")
        if (!isCore && (!lastState.Has(key) || lastState[key] != sig)) {
            lastState[key] := sig
            out .= "[+" dt "ms p=" prog " f=" (fishX != "" ? Round(fishX, 2) : "") " b=" (barX != "" ? Round(barX, 2) : "") "] " e.p " [" cls "] v=" vis
                . (isGui ? " pos=(" px "," py ") sz=(" sx "," sy ")" abStr rotStr : "")
                . (txt != "" ? " txt='" txt "'" : "")
                . (img != "" ? " img='" img "'" : "") "`n"
        }

        if (e.d < 8) {
            try {
                for ch in ReadChildren(n)
                    stack.Push({ addr: ch, p: e.p "/" ReadInstanceName(ch), d: e.d + 1 })
            }
        }
    }

    if (out != "") {
        try {
            if !DirExist(dir)
                DirCreate(dir)
            FileAppend(out, path, "UTF-8")
        }
    }
}

IsBossDodgeEnabled() {
    return IsHuntBossQuirksEnabled()
}

SetBossDodgeEnabled(enabled) {
    SetHuntBossQuirksEnabled(enabled)
}

IsHuntBossQuirksEnabled() {
    global USERPREFS
    if (!USERPREFS.Has("hunt_boss_quirks_enabled"))
        return true
    return USERPREFS["hunt_boss_quirks_enabled"] ? true : false
}

SetHuntBossQuirksEnabled(enabled) {
    global USERPREFS, SETTINGS

    val := enabled ? 1 : 0
    USERPREFS["hunt_boss_quirks_enabled"] := val
    USERPREFS["boss_dodge_enabled"] := val
    SETTINGS["user"]["hunt_boss_quirks_enabled"] := val
    SETTINGS["user"]["boss_dodge_enabled"] := val
    SaveSettingsFile()
}

ResolveBossHazardTarget(ctx, fishX, barPos := "", goal := "") {
    global BOSS_FALLBACK_BAR_HALF_W, Macro, g_TerminusAuto
    static lastBar := 0, lastScanAt := 0, cachedHazards := []
    static stage25Track := { previous: Map(), current: Map(), bar: 0, dodge: 0 }

    if (!IsBossDodgeEnabled() || fishX = "" || !IsObject(ctx) || !ctx.bar)
        return fishX
    isStage19 := (IsSet(Macro) && Macro && Macro.phase = "TERMINUS" && IsSet(g_TerminusAuto) && g_TerminusAuto.stageIdx = 19)
    isStage22 := (IsObject(goal) && goal.stage = 22)
    isStage25 := (IsSet(Macro) && Macro && Macro.phase = "TERMINUS" && IsSet(g_TerminusAuto) && g_TerminusAuto.stageIdx = 25)
    prog := GetFishingCompletionPercent()
    if (prog != "" && (prog + 0.0) <= 8.0 && !isStage19 && !isStage22 && !isStage25)
        return fishX

    try {
        now := A_TickCount
        track := isStage22 ? goal.track : (isStage25 ? stage25Track : 0)
        if (!track && ctx.bar = lastBar && (now - lastScanAt) < 50) {
            hazards := cachedHazards
        } else if (track) {
            ; Moving attacks need a new position every control tick.
            if (track.bar != ctx.bar)
                track.bar := ctx.bar, track.previous := Map(), track.dodge := 0
            track.current := Map()
            hazards := CollectActiveBossHazards(ctx, track)
            track.previous := track.current
        } else {
            hazards := CollectActiveBossHazards(ctx)
            lastBar := ctx.bar
            lastScanAt := now
            cachedHazards := hazards
        }
        if (!isStage22 && hazards.Length = 0)
            return fishX

        barHalfW := BOSS_FALLBACK_BAR_HALF_W
        if (ctx.playerbar) {
            pSize := ctx.playerSize
            if (IsReasonableGuiScale(pSize.X) && pSize.X > 0.02 && pSize.X < 0.90)
                barHalfW := pSize.X / 2.0
        }
        if (isStage22) {
            lampTarget := ResolveLampreyDodge(hazards, fishX, barHalfW, barPos, goal, now)
            if (Abs(lampTarget - fishX) > 0.015)
                SetLiveBossHazardTag("Dodging Lamprey")
            return lampTarget
        }
        target := PickSafeBossTargetX(hazards, fishX, barHalfW, barPos, goal)
        if (Abs(target - fishX) > 0.015)
            SetLiveBossHazardTag(_FormatBossHazardTag(hazards))
        if ((isStage19 || isStage25) && IsTerminusAutoSpamEnabled()) {
            static lastS25Log := 0
            if (now - lastS25Log >= 100) {
                lastS25Log := now
                hzDesc := ""
                for h in hazards {
                    tag := (h.Length >= 3) ? SubStr(h[3], 1, 4) : "Hz"
                    etaStr := (h.Length >= 6) ? ("@" Round(h[6])) : ""
                    hzDesc .= (hzDesc != "" ? ";" : "") tag "[" Round(h[1], 2) "," Round(h[2], 2) etaStr "]"
                }
                stTag := isStage19 ? " s19 " : " s25 "
                AppendTerminusDeepLog("t=" (now - Macro.fishingStartedAt) stTag "bar=" (barPos != "" ? Round(barPos, 3) : "?")
                    " fish=" Round(fishX, 3) " target=" Round(target, 3) " barW=" Round(barHalfW * 2.0, 3)
                    " prog=" Round(prog != "" ? prog + 0.0 : 0.0, 1) " hz=" hzDesc, true)
            }
        }
        return target
    } catch {
        return fishX
    }
}

CollectActiveBossHazards(ctx, track := 0) {
    global Macro, g_TerminusAuto

    hazards := []
    CollectBarAndLaserHazards(ctx, hazards)

    reelGui := IsCachedAddrValid(Macro.reelGuiAddr, "reel") ? Macro.reelGuiAddr : GetReelGui()
    if (reelGui)
        CollectScreenSpaceHazards(reelGui, ctx.bar, hazards, track)
    if (reelGui && (IsTerminusModeRuntimeEnabled() || (g_TerminusAuto.lateStage = 24 && IsTerminusAutoSpamEnabled())))
        CollectSkolopendraWarnings(reelGui, hazards)
    return hazards
}

CollectSkolopendraWarnings(reelGui, hazards) {
    darkReel := FindChildByName(reelGui, "darkreel")
    if (!darkReel || !IsScreenGuiOrVisibleObject(darkReel))
        return
    ; These warnings cover half the screen, anchored at opposite edges.
    for child in ReadChildren(darkReel) {
        name := ReadInstanceName(child)
        if ((name = "warnleft" || name = "warnright") && ReadGuiObjectVisible(child))
            hazards.Push(name = "warnleft" ? [0.0, 0.5] : [0.5, 1.0])
    }
}

ShouldDodgeCharybdisWhirlpool(ctx) {
    global ROD
    static WHIRLPOOL_DODGE_DANGER := 0.45
    static WHIRLPOOL_DODGE_MIN_PROG := 25.0

    if (IsChasmStalkerRodText(ROD))
        return false
    st := TickCharybdisState(ctx)
    if (!st || st.fill = "")
        return true
    prog := GetFishingCompletionPercent()
    if (prog != "" && (prog + 0.0) < WHIRLPOOL_DODGE_MIN_PROG)
        return false
    return (st.fill >= WHIRLPOOL_DODGE_DANGER) || st.warn
}

CollectBarAndLaserHazards(ctx, hazards) {
    for node in ReelChildren(ctx, "bar") {
        ch := node.addr, nm := node.name
        if (nm = "laserContainer" || nm = "wyvernContainer") {
            CollectContainerWarnings(ch, hazards)
            continue
        }
        if (nm = "whirlpoolContainer") {
            if (ShouldDodgeCharybdisWhirlpool(ctx))
                CollectContainerWarnings(ch, hazards)
            continue
        }
        if (nm = "Frame" && IsTerminusModeRuntimeEnabled() && ReadGuiObjectVisible(ch)) {
            p := ReadFramePosition(ch), s := ReadFrameSize(ch)
            if (IsReasonableGuiScale(p.X) && IsReasonableGuiScale(s.X) && p.X > 0.02 && p.X < 0.98 && s.X > 0.003 && s.X < 0.25)
                hazards.Push([p.X - Max(0.085, s.X / 2.0 + 0.028), p.X + Max(0.085, s.X / 2.0 + 0.028), "Frame"])
            continue
        }
        if (IsStandardBarChildName(nm) || !ReadGuiObjectVisible(ch))
            continue
        CollectNamedBarHazard(ch, nm, hazards)
    }
}

CollectContainerWarnings(container, hazards) {
    global BOSS_LASER_FALLBACK_HALF_W, ROD
    static seenWarnings := Map(), friendlyWarnings := Map(), warningLatch := Map()

    children := ReadChildren(container)
    if (children.Length = 0)
        return

    now := A_TickCount
    isMasterline := InStr(ROD, "Masterline") ? true : false
    if (seenWarnings.Count > 64 || warningLatch.Count > 64) {
        seenWarnings := Map()
        friendlyWarnings := Map()
        warningLatch := Map()
    }

    cb := ReadGuiBounds(container)
    for ch in children {
        nm := ReadInstanceName(ch)
        if (nm != "warning" && nm != "wyvern" && nm != "whirlpool")
            continue
        isVis := ReadGuiObjectVisible(ch)
        if (!isVis) {
            ; Stage 23/25 laserContainer/warning blinks vis=0 for ~700ms mid-telegraph.
            ; Keep it latched for 950ms while the warning instance still exists so the
            ; bar never walks back into a blinking laser before it fires.
            if (nm = "warning" && !friendlyWarnings.Has(ch) && warningLatch.Has(ch) && (now - warningLatch[ch].at) <= 950)
                hazards.Push([warningLatch[ch].x1, warningLatch[ch].x2, "Laser"])
            continue
        }
        if (isMasterline && nm = "warning") {
            ; Masterline Rod's Heaven's Ray boost spawns laserContainer/warning with
            ; laser ALREADY visible on tick 1 (no red telegraph phase like boss lasers).
            if (!seenWarnings.Has(ch)) {
                seenWarnings[ch] := 1
                laserNode := FindChildByName(ch, "laser")
                if (laserNode && ReadGuiObjectVisible(laserNode))
                    friendlyWarnings[ch] := 1
            }
            if (friendlyWarnings.Has(ch))
                continue
        }
        tag := (nm = "warning") ? "Laser" : nm
        ; Prefer rendered pixel bounds so AnchorPoint (0 vs 0.5) never offsets the hazard edge.
        b := cb ? ReadGuiBounds(ch) : 0
        if (b && cb && cb.w > 10 && b.w > 1) {
            x1 := (b.x - cb.x) / cb.w
            x2 := (b.x + b.w - cb.x) / cb.w
            if (x2 > -0.05 && x1 < 1.05 && (x2 - x1) < 0.85) {
                if (nm = "warning")
                    warningLatch[ch] := { at: now, x1: x1, x2: x2 }
                hazards.Push([x1, x2, tag])
                continue
            }
        }
        p := ReadFramePosition(ch)
        if (!IsReasonableGuiScale(p.X))
            continue
        s := ReadFrameSize(ch)
        hw := (IsReasonableGuiScale(s.X) && s.X > 0.01 && s.X < 0.80) ? (s.X / 2.0) : BOSS_LASER_FALLBACK_HALF_W
        x1 := p.X - hw, x2 := p.X + hw
        if (nm = "warning")
            warningLatch[ch] := { at: now, x1: x1, x2: x2 }
        hazards.Push([x1, x2, tag])
    }
}

CollectNamedBarHazard(ch, nm, hazards) {
    global BOSS_SCORCH_MIN_WIDTH, BOSS_SWORD_HALF_W, BOSS_SWORD_MIN_Y, BOSS_SWORD_MAX_Y, ROD

    if (nm = "ScorchMark") {
        prog := GetFishingCompletionPercent()
        if (prog != "" && (prog + 0.0) <= 12.0)
            return
        p := ReadFramePosition(ch), s := ReadFrameSize(ch)
        if (IsReasonableGuiScale(p.X) && IsReasonableGuiScale(s.X) && s.X >= BOSS_SCORCH_MIN_WIDTH)
            hazards.Push([p.X - (s.X / 2.0), p.X + (s.X / 2.0), "ScorchMark"])
    } else if (nm = "SwordDrop") {
        if (InStr(ROD, "Black Fairy"))
            return
        p := ReadFramePosition(ch)
        yScale := ReadFrameScaleY(ch)
        if (yScale != "" && IsReasonableGuiScale(p.X) && yScale >= BOSS_SWORD_MIN_Y && yScale <= BOSS_SWORD_MAX_Y)
            hazards.Push([p.X - BOSS_SWORD_HALF_W, p.X + BOSS_SWORD_HALF_W])
    } else if (nm = "warn") {
        p := ReadFramePosition(ch), s := ReadFrameSize(ch)
        if (IsReasonableGuiScale(p.X) && IsReasonableGuiScale(s.X) && p.X > 0.0 && p.X < 1.0 && s.X > 0.005 && s.X < 0.45) {
            hw := Max(0.08, s.X / 2.0)
            hazards.Push([p.X - hw, p.X + hw])
        }
    } else if (InStr(nm, "ZeusOrb") = 1 || nm = "warning" || InStr(nm, "Vortex") || InStr(nm, "Whirlpool")) {
        if (InStr(nm, "Whirlpool") && IsChasmStalkerRodText(ROD))
            return
        p := ReadFramePosition(ch), s := ReadFrameSize(ch)
        if (IsReasonableGuiScale(p.X) && IsReasonableGuiScale(s.X) && p.X > 0.0 && p.X < 1.0 && s.X > 0.01 && s.X < 0.45)
            hazards.Push([p.X - (s.X / 2.0), p.X + (s.X / 2.0)])
    } else {
        CollectBangLabelHazard(ch, hazards)
    }
}

CollectBangLabelHazard(ch, hazards) {
    global BOSS_BANG_HALF_W

    if (ReadClassName(ch) != "TextLabel")
        return
    if (Trim(ReadGuiText(ch)) != "!")
        return
    p := ReadFramePosition(ch)
    if (IsReasonableGuiScale(p.X) && p.X >= 0.0 && p.X <= 1.0)
        hazards.Push([p.X - BOSS_BANG_HALF_W, p.X + BOSS_BANG_HALF_W])
}

CollectScreenSpaceHazards(reelGui, barInst, hazards, track := 0) {
    global BOSS_SUNRAY_MIN_HALF_W, BOSS_SPOTLIGHT_SCALE, BOSS_SPOTLIGHT_MIN_HALF_W
    static PROJ_MIN_W := 0.005
    static PROJ_MAX_W := 0.20
    static PROJ_MIN_HALF_W := 0.055
    static PROJ_MAX_HALF_W := 0.085
    static PROJ_WIDTH_SCALE := 0.35

    barPos := "", barSz := "", barB := 0
    for ch in ReadChildren(reelGui) {
        nm := ReadInstanceName(ch)
        isProj := (nm = "ImageLabel" && IsTerminusModeRuntimeEnabled())
        isWave := (nm = "WaveWarning" || nm = "PoseidonWave")
        if (!isProj && !isWave && nm != "SunRay" && nm != "Spotlight" && !InStr(nm, "Vortex") && !InStr(nm, "Whirlpool"))
            continue
        if (!ReadGuiObjectVisible(ch))
            continue
        if (!barB)
            barB := ReadGuiBounds(barInst)
        if (!barB || barB.w <= 10) {
            if (!IsObject(barPos)) {
                barPos := ReadFramePosition(barInst)
                barSz := ReadFrameSize(barInst)
                if (!IsReasonableGuiScale(barPos.X) || !IsReasonableGuiScale(barSz.X) || barSz.X <= 0.05)
                    return
            }
            p := ReadFramePosition(ch), s := ReadFrameSize(ch)
            if (!IsReasonableGuiScale(p.X) || !IsReasonableGuiScale(s.X))
                continue
            bx := 0.5 + ((p.X - barPos.X) / barSz.X)
            rawHw := (s.X / barSz.X) / 2.0
        } else {
            cb := ReadGuiBounds(ch)
            if (!cb || cb.w <= 1)
                continue
            bx := ((cb.x + cb.w * 0.5) - barB.x) / barB.w
            rawHw := (cb.w / barB.w) / 2.0
        }
        if (nm = "SunRay")
            hw := Min(0.18, Max(BOSS_SUNRAY_MIN_HALF_W, rawHw))
        else if (isWave)
            hw := Min(0.28, Max(0.08, rawHw))
        else if (nm = "Spotlight")
            hw := Min(0.18, Max(BOSS_SPOTLIGHT_MIN_HALF_W, rawHw * 2.0 * BOSS_SPOTLIGHT_SCALE))
        else if (isProj) {
            if (rawHw <= 0.0025 || rawHw >= 0.25)
                continue
            ; Ignore wide screen-covering overlays (e.g. Photic Terrosunder sandstorm),
            ; while still dodging narrow tall projectiles (e.g. Stage 19 falling Trident).
            if (barB && barB.h > 5 && IsSet(cb) && cb && cb.w > barB.w * 0.5 && cb.h > barB.h * 3.0)
                continue
            hw := Min(PROJ_MAX_HALF_W, Max(PROJ_MIN_HALF_W, rawHw * 2.0 * PROJ_WIDTH_SCALE))
            if (track && barB && barB.w > 10 && barB.h > 0 && IsSet(cb) && cb) {
                span := LampreyAttackSpan(track, ch, bx, hw, cb, barB, A_TickCount)
                if (IsObject(span))
                    hazards.Push(span)
                continue
            }
            if (bx < -0.05 || bx > 1.05 || IsDistantLampreyProjectile(ch, barInst))
                continue
        } else if (InStr(nm, "Vortex") || InStr(nm, "Whirlpool")) {
            global ROD
            if (InStr(nm, "Whirlpool") && IsChasmStalkerRodText(ROD))
                continue
            if (bx < -0.2 || bx > 1.2)
                continue
            hw := Max(0.03, rawHw)
        } else
            continue
        hazards.Push([bx - hw, bx + hw, isProj ? "Projectile" : nm])
    }
}

; Track each visible projectile separately in coordinates relative to the
; reel. Predict only across consecutive frames, never across a respawn.
LampreyAttackSpan(track, id, x, hw, image, lane, now) {
    top := (image.y - lane.y) / lane.h
    bottom := top + image.h / lane.h
    y := (top + bottom) / 2
    track.current[id] := {x: x, y: y, at: now}
    vx := 0.0, vy := 0.0
    if (track.previous.Has(id)) {
        old := track.previous[id]
        dt := now - old.at
        if (dt >= 8 && dt <= 125 && Abs(x-old.x) < 0.30 && Abs(y-old.y) < 5) {
            vx := (x-old.x) / dt
            vy := (y-old.y) / dt
        }
    }
    ; Allow up to 300 ms to start steering before a vertical impact.
    ; Discard departing sprites once their trailing edge clears the lane.
    eta := 0
    if (bottom < 0 || top > 1) {
        gap := bottom < 0 ? -bottom : top-1
        approach := bottom < 0 ? vy : -vy
        if (approach < -0.0005)
            return ""
        if (approach > 0.0005)
            eta := gap / approach
        else if (gap > 1)
            return ""
        if (eta > 300 && gap > 1)
            return ""
    }
    ; Cover the near future as well as the current footprint, so a moving
    ; sword cannot immediately sweep back over the selected bar edge.
    lead := Max(-0.15, Min(0.15, vx * Max(140, Min(300, eta))))
    left := x + Min(0, lead) - hw
    right := x + Max(0, lead) + hw
    if (right < 0 || left > 1)
        return ""
    return [left, right, "Projectile", x-hw, x+hw, eta, vx]
}

IsDistantLampreyProjectile(projectile, bar) {
    global g_TerminusAuto, Macro
    stage := g_TerminusAuto.lateStage
    ; Olympian Devil combines Lamprey projectiles with the other Olympus hazards.
    if (!(Macro.phase = "TERMINUS" && (g_TerminusAuto.stageIdx = 22 || g_TerminusAuto.stageIdx = 25))
        && ((stage != 22 && stage != 25) || !IsTerminusAutoSpamEnabled()))
        return false
    image := ReadGuiBounds(projectile)
    lane := ReadGuiBounds(bar)
    if (!image || !lane)
        return false
    ; Allow one bar height of approach on either side of the reel.
    return image.y + image.h < lane.y - lane.h || image.y > lane.y + 2 * lane.h
}

IsStandardBarChildName(nm) {
    static std := Map(
        "fish", 1, "playerbar", 1, "progress", 1, "modal", 1, "mobile", 1, "pc", 1,
        "progressspeed", 1, "trueprogressspeed", 1, "licon", 1, "ricon", 1,
        "Bg", 1, "BgNew", 1, "Inner", 1, "Shine", 1, "AttackContainer", 1,
        "laserContainer", 1, "skillcheck", 1, "stroke", 1, "1", 1, "2", 1,
        "wispDark", 1, "wispLight", 1, "warningContainer", 1, "harpoonContainer", 1, "critContainer", 1,
        "wyvernContainer", 1, "SpecialContainer", 1, "ChronosFlash", 1, "danger", 1,
        "Burst", 1, "Curl", 1, "flare", 1, "Ring", 1, "Mist", 1, "Frame", 1,
        "glowDark", 1, "glowLight", 1, "Slash", 1, "Default Slash", 1
    )
    return std.Has(nm)
}

PickSafeBossTargetX(hazards, fishX, barHalfW, barPos := "", goal := "") {
    global BOSS_DODGE_PAD

    minC := Min(0.45, barHalfW)
    maxC := Max(0.55, 1.0 - minC)
    pad := barHalfW + BOSS_DODGE_PAD

    forbidden := []
    clampedFish := Max(minC, Min(maxC, fishX))
    for h in hazards
        forbidden.Push([h[1] - pad, h[2] + pad])

    safeIntervals := [[minC, maxC]]
    for f in forbidden
        safeIntervals := SubtractForbiddenInterval(safeIntervals, f[1], f[2])

    if (IsObject(goal) && goal.stage = 22)
        return PickStage22Dodge(hazards, safeIntervals, goal, minC, barPos)

    ; On stages 19 & 20, preserve the catch (including Ruinous Oath's Perfect Catch)
    ; when a safe spot covers the fish: first with full pad, then with a tight pad
    ; around lethal attacks. If a lethal hazard sits directly on the fish (e.g.
    ; PoseidonWave or SunRay on a shrunk 0.15 bar), fall through to full escape
    ; instead of facetanking the hazard on fishX.
    if (IsObject(goal)) {
        target := PickTerminusCatchTarget(safeIntervals, goal, fishX, barHalfW, barPos, true)
        if (target != "")
            return target
        ; Keep enough clearance for PWM bar sway (0.022 on Stage 19 Tridents, 0.012 on Stage 20).
        tightPad := barHalfW + (goal.stage = 19 ? 0.022 : 0.012)
        tightSafe := [[minC, maxC]]
        for h in hazards {
            if (h.Length >= 3 && h[3] = "ScorchMark")
                continue
            tightSafe := SubtractForbiddenInterval(tightSafe, h[1] - tightPad, h[2] + tightPad)
        }
        target := PickTerminusCatchTarget(tightSafe, goal, fishX, barHalfW, barPos, true)
        if (target != "")
            return target
        ; If no clean gap exists even with tight padding (e.g. 0.50+ wide bar vs center beam),
        ; stay on the fish instead of fleeing to a wall that still gets clipped.
        if (safeIntervals.Length = 0 && tightSafe.Length = 0)
            return fishX
    }

    if (safeIntervals.Length = 0) {
        ; If ScorchMarks closed every safe gap alongside live beams/lasers/projectiles,
        ; drop ScorchMarks first so we always dodge lethal attacks over scorch ticks.
        hasScorch := false, hasLethal := false
        for h in hazards {
            if (h.Length >= 3 && h[3] = "ScorchMark")
                hasScorch := true
            else
                hasLethal := true
        }
        if (hasScorch && hasLethal) {
            lethalSafe := [[minC, maxC]]
            for h in hazards {
                if (h.Length >= 3 && h[3] = "ScorchMark")
                    continue
                lethalSafe := SubtractForbiddenInterval(lethalSafe, h[1] - pad, h[2] + pad)
            }
            if (lethalSafe.Length > 0)
                safeIntervals := lethalSafe
        }
    }

    if (safeIntervals.Length = 0)
        return BestFallbackPointOutsideHazards(hazards, minC, maxC, clampedFish, barHalfW, barPos)

    if (barPos != "" && IsReasonableGuiScale(barPos)) {
        refBar := Max(minC, Min(maxC, barPos))
        seg := FindSegmentContaining(safeIntervals, refBar)
        if (!IsObject(seg))
            return PickEscapePointInIntervals(safeIntervals, refBar)
        if ((fishX >= seg[1] && fishX <= seg[2]) || (seg[1] = minC && fishX < seg[1]) || (seg[2] = maxC && fishX > seg[2]))
            return fishX
        return Max(seg[1], Min(seg[2], clampedFish))
    }
    return ClosestPointInIntervals(safeIntervals, clampedFish)
}

; Bridge brief breaks in a volley. Resume fish tracking before allowing
; another arrow to influence the target.
ResolveLampreyDodge(hazards, fishX, halfW, barPos, goal, now) {
    static COMMIT_MS := 550, GAP_HOLD_MS := 180, CLEAR_MS := 550
    track := goal.track
    prev := track.HasOwnProp("dodge") ? track.dodge : 0
    goal.phase := "clear"
    if (!hazards.Length) {
        if (prev && prev.committed && now - prev.seen < GAP_HOLD_MS
            && Abs(prev.x - fishX) <= halfW * 0.92 && barPos != "") {
            LampreyReach(hazards, barPos, halfW, goal)
            if (prev.x >= goal.lo && prev.x <= goal.hi) {
                goal.phase := "hold"
                return prev.x
            }
        }
        if (prev && now - prev.seen < CLEAR_MS)
            goal.phase := "recover"
        else
            track.dodge := 0
        return fishX
    }
    goal.phase := "attack"
    goal.commit := prev && prev.committed && now - prev.since < COMMIT_MS && now - prev.seen < CLEAR_MS
    goal.fish := fishX
    hzDesc := ""
    for h in hazards {
        tag := (h.Length >= 3) ? SubStr(h[3], 1, 4) : "Hz"
        etaStr := (h.Length >= 6) ? ("@" Round(h[6])) : ""
        hzDesc .= (hzDesc != "" ? ";" : "") tag "[" Round(h[1], 2) "," Round(h[2], 2) etaStr "]"
    }
    goal.hz := hzDesc
    target := PickSafeBossTargetX(hazards, fishX, halfW, barPos, goal)
    since := (goal.commit && goal.kept) ? prev.since : now
    track.dodge := {x: target, since: since, seen: now, committed: goal.phase = "attack"}
    return target
}

; Bounds on displacement at impact with one control tick of input delay.
; Integrate toward either speed limit, including time lost reversing direction.
LampreyTravel(v, accel, steps) {
    static SPEED_LIMIT := 0.020
    ramp := Min(steps, (SPEED_LIMIT - v) / accel)
    return v * ramp + 0.5 * accel * ramp * ramp + SPEED_LIMIT * (steps - ramp)
}

LampreyReach(hazards, ref, halfW, goal) {
    ; A stationary warning carries no impact timestamp. Use a short planning
    ; horizon in that case, and shorten it for a measured incoming attack.
    window := 400
    for h in hazards {
        if (h.Length < 7)
            continue
        if (h[6] > 0) {
            window := Min(window, h[6])
        } else if (h[7] > 0 && h[5] < ref-halfW) {
            window := Min(window, (ref-halfW-h[5]) / h[7])
        } else if (h[7] < 0 && h[4] > ref+halfW) {
            window := Min(window, (h[4]-ref-halfW) / -h[7])
        }
    }
    v := Max(-0.020, Min(0.020, goal.velocity))
    a := Max(0.00014, Min(0.0014, goal.accel))
    ticks := window / 31.0
    coast := ref + v * Min(1.0, ticks)
    steps := Max(0.0, ticks - 1.0)
    goal.windowMs := window
    goal.lo := Max(halfW, Min(1-halfW, coast - LampreyTravel(-v, a, steps)))
    goal.hi := Max(halfW, Min(1-halfW, coast + LampreyTravel( v, a, steps)))
}

; Keep a small margin around the fish. Stay in the same safe gap when
; already clear, and score feasible destinations by fish offset and travel.
LampreyGapTarget(gaps, goal, ref, halfW) {
    margin := halfW * 0.92
    lo := Max(goal.lo, goal.fish - margin)
    hi := Min(goal.hi, goal.fish + margin)
    current := FindSegmentContaining(gaps, ref)
    best := "", cost := 100.0
    for gap in (IsObject(current) ? [current] : gaps) {
        left := Max(gap[1], lo), right := Min(gap[2], hi)
        if (left > right)
            continue
        candidate := Max(left, Min(right, goal.fish))
        score := Abs(candidate-goal.fish) + 0.25 * Abs(candidate-ref)
        ; Preserve a safe dodge direction, but slide toward the fish within
        ; that gap. Never keep a destination that has become unreachable.
        keep := goal.commit && goal.track.dodge.x >= left && goal.track.dodge.x <= right
        if (keep)
            score -= 0.04
        if (score < cost) {
            best := candidate, cost := score
            goal.kept := keep
        }
    }
    return best
}

PickStage22Dodge(hazards, gaps, goal, halfW, barPos) {
    goal.kept := false
    if (barPos = "" || !IsReasonableGuiScale(barPos)) {
        goal.phase := "track"
        return goal.fish
    }
    ref := Max(halfW, Min(1-halfW, barPos))
    LampreyReach(hazards, ref, halfW, goal)
    target := LampreyGapTarget(gaps, goal, ref, halfW)
    if (target != "")
        return target

    ; Relax the extra safety pad before giving up. Avoid the entire projected
    ; sweep, then prioritize projectiles over other warnings if necessary.
    unpadded := [[halfW, 1-halfW]], projectileGaps := [[halfW, 1-halfW]]
    hasProjectile := false, hasOther := false
    for h in hazards {
        unpadded := SubtractForbiddenInterval(unpadded, h[1]-halfW, h[2]+halfW)
        if (h.Length >= 3 && h[3] = "Projectile") {
            hasProjectile := true
            projectileGaps := SubtractForbiddenInterval(projectileGaps, h[1]-halfW, h[2]+halfW)
        } else {
            hasOther := true
        }
    }
    target := LampreyGapTarget(unpadded, goal, ref, halfW)
    if (target = "" && hasProjectile && hasOther)
        target := LampreyGapTarget(projectileGaps, goal, ref, halfW)
    if (target != "")
        return target

    ; No feasible escape that covers the fish. Keep tracking it, suppress
    ; arrows and recheck on the next tick without arming a dodge hold.
    goal.phase := "track"
    return goal.fish
}

; Only move to a nearby safe spot that preserves the catch.
PickTerminusCatchTarget(intervals, goal, preferred, halfW, barPos, requireGap := false) {
    if (!intervals.Length || barPos = "" || !IsReasonableGuiScale(barPos))
        return requireGap ? "" : preferred
    reach := halfW - Min(0.030, halfW * 0.30)
    lo := Max(halfW, goal.fish - reach)
    hi := Min(1 - halfW, goal.fish + reach)
    if (goal.arrow != "") {
        radius := halfW - Min(0.035, halfW * 0.15)
        if (goal.arrow + radius >= lo && goal.arrow - radius <= hi) {
            lo := Max(lo, goal.arrow - radius)
            hi := Min(hi, goal.arrow + radius)
        }
    }
    current := FindSegmentContaining(intervals, barPos)
    if (IsObject(current) && preferred >= current[1] && preferred <= current[2])
        return preferred
    candidates := []
    for seg in (IsObject(current) ? [current] : intervals) {
        left := Max(lo, seg[1], barPos - halfW)
        right := Min(hi, seg[2], barPos + halfW)
        if (left <= right)
            candidates.Push([left, right])
    }
    if (!candidates.Length && requireGap)
        return ""
    return ClosestPointInIntervals(candidates, preferred)
}

FindSegmentContaining(intervals, pos) {
    static EPS := 0.0001
    for seg in intervals {
        if (pos >= (seg[1] - EPS) && pos <= (seg[2] + EPS))
            return seg
    }
    return ""
}

SubtractForbiddenInterval(intervals, fL, fR) {
    out := []
    for seg in intervals {
        a := seg[1], b := seg[2]
        if (fR <= a || fL >= b) {
            out.Push([a, b])
            continue
        }
        if (fL > a)
            out.Push([a, fL])
        if (fR < b)
            out.Push([fR, b])
    }
    return out
}

ClosestPointInIntervals(intervals, targetX) {
    bestX := targetX
    bestDist := 999.0
    for seg in intervals {
        cand := Max(seg[1], Min(seg[2], targetX))
        d := Abs(cand - targetX)
        if (d < bestDist) {
            bestDist := d
            bestX := cand
        }
    }
    return bestX
}

PickEscapePointInIntervals(intervals, refBar) {
    global BOSS_ESCAPE_OVERSHOOT

    bestSeg := ""
    bestCand := refBar
    bestDist := 999.0
    for seg in intervals {
        cand := Max(seg[1], Min(seg[2], refBar))
        d := Abs(cand - refBar)
        if (d < bestDist) {
            bestDist := d
            bestCand := cand
            bestSeg := seg
        }
    }
    if (!IsObject(bestSeg))
        return bestCand
    if (bestCand > refBar)
        return Min(bestSeg[2], bestCand + BOSS_ESCAPE_OVERSHOOT)
    if (bestCand < refBar)
        return Max(bestSeg[1], bestCand - BOSS_ESCAPE_OVERSHOOT)
    return bestCand
}

BestFallbackPointOutsideHazards(hazards, minC, maxC, fishX, barHalfW := 0.15, barPos := "") {
    global BOSS_FALLBACK_GRID_STEPS, BOSS_FALLBACK_FISH_TIEBREAK

    hasBar := (barPos != "" && IsReasonableGuiScale(barPos))
    bestX := fishX
    bestScore := -999.0
    step := (maxC - minC) / BOSS_FALLBACK_GRID_STEPS
    Loop (BOSS_FALLBACK_GRID_STEPS + 1) {
        c := minC + ((A_Index - 1) * step)
        minClearance := 999.0
        hitCount := 0
        for h in hazards {
            center := (h[1] + h[2]) / 2.0
            dist := Abs(c - center) - ((h[2] - h[1]) / 2.0)
            if (dist < minClearance)
                minClearance := dist
            if (dist < barHalfW)
                hitCount += (h.Length >= 3 && h[3] = "ScorchMark") ? 0.25 : 1.0
        }
        barPen := hasBar ? (Abs(c - barPos) * 0.20) : 0.0
        score := -(hitCount * 1.0) + minClearance - (Abs(c - fishX) * BOSS_FALLBACK_FISH_TIEBREAK) - barPen
        if (score > bestScore) {
            bestScore := score
            bestX := c
        }
    }
    return bestX
}
