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

global BOSS_DODGE_PAD := 0.015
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

ResolveBossHazardTarget(ctx, fishX, barPos := "") {
    global BOSS_FALLBACK_BAR_HALF_W

    if (!IsBossDodgeEnabled() || fishX = "" || !IsObject(ctx) || !ctx.bar)
        return fishX

    try {
        hazards := CollectActiveBossHazards(ctx)
        if (hazards.Length = 0)
            return fishX

        barHalfW := BOSS_FALLBACK_BAR_HALF_W
        if (ctx.playerbar) {
            pSize := ctx.playerSize
            if (IsReasonableGuiScale(pSize.X) && pSize.X > 0.02 && pSize.X < 0.90)
                barHalfW := pSize.X / 2.0
        }
        return PickSafeBossTargetX(hazards, fishX, barHalfW, barPos)
    } catch {
        return fishX
    }
}

CollectActiveBossHazards(ctx) {
    global Macro, g_TerminusAuto

    hazards := []
    CollectBarAndLaserHazards(ctx, hazards)

    reelGui := IsCachedAddrValid(Macro.reelGuiAddr, "reel") ? Macro.reelGuiAddr : GetReelGui()
    if (reelGui)
        CollectScreenSpaceHazards(reelGui, ctx.bar, hazards)
    if (reelGui && g_TerminusAuto.lateStage = 24 && IsTerminusAutoSpamEnabled())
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
            if (IsReasonableGuiScale(p.X) && IsReasonableGuiScale(s.X) && p.X > 0.02 && p.X < 0.98 && s.X > 0.02 && s.X < 0.25)
                hazards.Push([p.X - Max(0.06, s.X / 2.0), p.X + Max(0.06, s.X / 2.0)])
            continue
        }
        if (IsStandardBarChildName(nm) || !ReadGuiObjectVisible(ch))
            continue
        CollectNamedBarHazard(ch, nm, hazards)
    }
}

LogBlackFairyHazard(src, nm, lo, hi) {
    global ROD, APPDATA_DIR
    static seen := Map()
    if (!InStr(ROD, "Black Fairy"))
        return
    key := src "|" nm
    if (seen.Has(key))
        return
    seen[key] := 1
    try {
        dir := APPDATA_DIR "\rod-data"
        if !DirExist(dir)
            DirCreate(dir)
        FileAppend(FormatTime(, "yyyy-MM-dd HH:mm:ss") " " src " name=" nm " range=[" Round(lo, 3) "," Round(hi, 3) "]`n", dir "\bf_dodge.log", "UTF-8")
    }
}

CollectContainerWarnings(container, hazards) {
    global BOSS_LASER_FALLBACK_HALF_W

    cname := ReadInstanceName(container)
    for ch in ReadChildren(container) {
        nm := ReadInstanceName(ch)
        if ((nm != "warning" && nm != "wyvern" && nm != "whirlpool") || !ReadGuiObjectVisible(ch))
            continue
        p := ReadFramePosition(ch)
        if (!IsReasonableGuiScale(p.X))
            continue
        s := ReadFrameSize(ch)
        hw := (IsReasonableGuiScale(s.X) && s.X > 0.01 && s.X < 0.80) ? (s.X / 2.0) : BOSS_LASER_FALLBACK_HALF_W
        hazards.Push([p.X - hw, p.X + hw])
        LogBlackFairyHazard("container:" cname, nm, p.X - hw, p.X + hw)
    }
}

CollectNamedBarHazard(ch, nm, hazards) {
    global BOSS_SCORCH_MIN_WIDTH, BOSS_SWORD_HALF_W, BOSS_SWORD_MIN_Y, BOSS_SWORD_MAX_Y

    if (nm = "ScorchMark") {
        p := ReadFramePosition(ch), s := ReadFrameSize(ch)
        if (IsReasonableGuiScale(p.X) && IsReasonableGuiScale(s.X) && s.X >= BOSS_SCORCH_MIN_WIDTH) {
            hazards.Push([p.X - (s.X / 2.0), p.X + (s.X / 2.0)])
            LogBlackFairyHazard("bar", nm, p.X - (s.X / 2.0), p.X + (s.X / 2.0))
        }
    } else if (nm = "SwordDrop") {
        p := ReadFramePosition(ch)
        yScale := ReadFrameScaleY(ch)
        if (yScale != "" && IsReasonableGuiScale(p.X) && yScale >= BOSS_SWORD_MIN_Y && yScale <= BOSS_SWORD_MAX_Y) {
            hazards.Push([p.X - BOSS_SWORD_HALF_W, p.X + BOSS_SWORD_HALF_W])
            LogBlackFairyHazard("bar", nm, p.X - BOSS_SWORD_HALF_W, p.X + BOSS_SWORD_HALF_W)
        }
    } else if (InStr(nm, "ZeusOrb") = 1 || nm = "warning" || InStr(nm, "Vortex") || InStr(nm, "Whirlpool")) {
        global ROD
        if (InStr(nm, "Whirlpool") && IsChasmStalkerRodText(ROD))
            return
        p := ReadFramePosition(ch), s := ReadFrameSize(ch)
        if (IsReasonableGuiScale(p.X) && IsReasonableGuiScale(s.X) && p.X > 0.0 && p.X < 1.0 && s.X > 0.01 && s.X < 0.45) {
            hazards.Push([p.X - (s.X / 2.0), p.X + (s.X / 2.0)])
            LogBlackFairyHazard("bar", nm, p.X - (s.X / 2.0), p.X + (s.X / 2.0))
        }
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
    if (IsReasonableGuiScale(p.X) && p.X >= 0.0 && p.X <= 1.0) {
        hazards.Push([p.X - BOSS_BANG_HALF_W, p.X + BOSS_BANG_HALF_W])
        LogBlackFairyHazard("bang", ReadInstanceName(ch), p.X - BOSS_BANG_HALF_W, p.X + BOSS_BANG_HALF_W)
    }
}

CollectScreenSpaceHazards(reelGui, barInst, hazards) {
    global BOSS_SUNRAY_MIN_HALF_W, BOSS_SPOTLIGHT_SCALE, BOSS_SPOTLIGHT_MIN_HALF_W
    static PROJ_MIN_W := 0.005
    static PROJ_MAX_W := 0.20
    static PROJ_MIN_HALF_W := 0.055
    static PROJ_MAX_HALF_W := 0.085
    static PROJ_WIDTH_SCALE := 0.35

    barPos := "", barSz := ""
    for ch in ReadChildren(reelGui) {
        nm := ReadInstanceName(ch)
        isProj := (nm = "ImageLabel" && IsTerminusModeRuntimeEnabled())
        if (!isProj && nm != "SunRay" && nm != "Spotlight" && !InStr(nm, "Vortex") && !InStr(nm, "Whirlpool"))
            continue
        if (!ReadGuiObjectVisible(ch))
            continue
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
        if (nm = "SunRay")
            hw := Max(BOSS_SUNRAY_MIN_HALF_W, (s.X / barSz.X) / 2.0)
        else if (nm = "Spotlight")
            hw := Max(BOSS_SPOTLIGHT_MIN_HALF_W, (s.X / barSz.X) * BOSS_SPOTLIGHT_SCALE)
        else if (isProj) {
            if (s.X <= PROJ_MIN_W || s.X >= PROJ_MAX_W || bx < -0.05 || bx > 1.05)
                continue
            if (IsDistantLampreyProjectile(ch, barInst))
                continue
            hw := Min(PROJ_MAX_HALF_W, Max(PROJ_MIN_HALF_W, (s.X / barSz.X) * PROJ_WIDTH_SCALE))
        } else if (InStr(nm, "Vortex") || InStr(nm, "Whirlpool")) {
            global ROD
            if (InStr(nm, "Whirlpool") && IsChasmStalkerRodText(ROD))
                continue
            hw := Max(0.03, (s.X / barSz.X) / 2.0)
        } else
            continue
        hazards.Push([bx - hw, bx + hw])
    }
}

IsDistantLampreyProjectile(projectile, bar) {
    global g_TerminusAuto
    stage := g_TerminusAuto.lateStage
    ; Olympian Devil combines Lamprey projectiles with the other Olympus hazards.
    if ((stage != 22 && stage != 25) || !IsTerminusAutoSpamEnabled())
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

PickSafeBossTargetX(hazards, fishX, barHalfW, barPos := "") {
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

    if (safeIntervals.Length = 0)
        return BestFallbackPointOutsideHazards(hazards, minC, maxC, clampedFish)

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

BestFallbackPointOutsideHazards(hazards, minC, maxC, fishX) {
    global BOSS_FALLBACK_GRID_STEPS, BOSS_FALLBACK_FISH_TIEBREAK

    bestX := fishX
    bestScore := -999.0
    step := (maxC - minC) / BOSS_FALLBACK_GRID_STEPS
    Loop (BOSS_FALLBACK_GRID_STEPS + 1) {
        c := minC + ((A_Index - 1) * step)
        minClearance := 999.0
        for h in hazards {
            center := (h[1] + h[2]) / 2.0
            dist := Abs(c - center) - ((h[2] - h[1]) / 2.0)
            if (dist < minClearance)
                minClearance := dist
        }
        score := minClearance - (Abs(c - fishX) * BOSS_FALLBACK_FISH_TIEBREAK)
        if (score > bestScore) {
            bestScore := score
            bestX := c
        }
    }
    return bestX
}
