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

global ADAPT_REF_BAR_WIDTH := 0.30
global ADAPT_FALLBACK_BAR_WIDTH := 0.30
global ADAPT_MIN_BAR_WIDTH := 0.04
global ADAPT_MAX_BAR_WIDTH := 0.90
global ADAPT_MIN_WIDTH_RATIO := 0.40
global ADAPT_MAX_WIDTH_RATIO := 1.65
global ADAPT_MIN_INV_WIDTH := 0.85
global ADAPT_MAX_INV_WIDTH := 1.85
global ADAPT_SHRUNK_BAR_THRESH := 0.80
global ADAPT_SHRUNK_JUMP_BRAKE := 9.2
global ADAPT_SHRUNK_SETTLED_BRAKE := 9.4
global ADAPT_SHRUNK_DEFAULT_BRAKE := 9.0
global ADAPT_WIDE_BAR_THRESH := 1.15
global ADAPT_WIDE_PRED_SCALE := 0.94
global ADAPT_WIDE_KV_SCALE := 0.94
global ADAPT_WIDE_BRAKE_MULT := 7.4
global ADAPT_DEFAULT_BRAKE_MULT := 8.0
global ADAPT_JUMP_BRAKE_MULT := 7.0
global ADAPT_NARROW_BRAKE_MULT := 8.4
global ADAPT_FAST_FISH_VEL := 0.025
global ADAPT_SETTLED_FISH_VEL := 0.004
global ADAPT_JUMP_PRED_SCALE := 0.85
global ADAPT_JUMP_KP_MULT := 1.18
global ADAPT_JUMP_KD_MULT := 1.20
global ADAPT_SETTLED_KV_MULT := 1.12
global ADAPT_ERR_DEADZONE := 0.005
global ADAPT_ERR_BAR_DEADZONE_RATIO := 0.12
global ADAPT_OVERSHOOT_RATE_HIGH := 4.5
global ADAPT_OVERSHOOT_RATE_SEVERE := 6.0
global ADAPT_DECAY_OVERSHOOT_RATE := 2.2
global ADAPT_DECAY_INBAR_PCT := 93.0
global ADAPT_FAIL_LAG_OVERSHOOT := 3.2

global ADAPT_WALL_MARGIN_RATIO := 0.85
global ADAPT_WALL_NEAR_RATIO := 0.60
global ADAPT_WALL_FISH_PAD := 0.015
global ADAPT_MIN_WALL_MARGIN := 0.015
global ADAPT_MAX_WALL_MARGIN := 0.28
global ADAPT_JUMP_ERR_RATIO := 0.65
global ADAPT_SETTLED_ERR_RATIO := 0.25
global ADAPT_NARROW_PRED_SLOPE := 0.35
global ADAPT_MIN_CATCH_TICKS := 10
global ADAPT_REF_DT_MS := 31.0
global ADAPT_MIN_DT_SCALE := 0.35
global ADAPT_MAX_DT_SCALE := 2.50
global ADAPT_MIN_CLOSE_THRESH := 0.005
global ADAPT_MAX_CLOSE_THRESH := 0.022
global ADAPT_GAIN_MIN := 0.80
global ADAPT_GAIN_MAX := 1.50
global ADAPT_DAMP_MIN := 0.75
global ADAPT_DAMP_MAX := 1.25
global ADAPT_LAG_ABS_ERR := 0.028
global ADAPT_LAG_RATIO := 0.25
global ADAPT_GAIN_STEP := 0.05
global ADAPT_DAMP_STEP := 0.05

global g_RodAdaptStates := Map()
global g_AdaptShownValues := Map()
global AdaptStatusText := ""

IsAutoAdaptEnabled() {
    global USERPREFS
    if (!USERPREFS.Has("auto_adapt_enabled"))
        return true
    return USERPREFS["auto_adapt_enabled"] ? true : false
}

SetAutoAdaptEnabled(enabled) {
    global USERPREFS, SETTINGS

    val := enabled ? 1 : 0
    USERPREFS["auto_adapt_enabled"] := val
    SETTINGS["user"]["auto_adapt_enabled"] := val
    SaveSettingsFile()
    SyncAdaptiveTuningFieldsUi("", true)
    UpdateAdaptStatusUi()
}

AdaptClamp(val, minVal, maxVal) {
    return Max(minVal, Min(maxVal, val))
}

GetRodAdaptState(rodName := "") {
    global g_RodAdaptStates, ROD

    key := (rodName != "") ? rodName : (ROD != "" ? ROD : "Default")
    if (!g_RodAdaptStates.Has(key)) {
        g_RodAdaptStates[key] := {
            dampBias: 1.0,
            gainBias: 1.0,
            catches: 0,
            lastBarWidth: 0.0,
            lastShownBarW: 0.0
        }
    }
    return g_RodAdaptStates[key]
}

ReadLiveControllerBarWidth(controller, ctx) {
    global ADAPT_MIN_BAR_WIDTH, ADAPT_MAX_BAR_WIDTH, ADAPT_FALLBACK_BAR_WIDTH

    if (IsObject(ctx) && ctx.playerbar) {
        try {
            bSize := ctx.HasOwnProp("playerSize") ? ctx.playerSize : ReadFrameSize(ctx.playerbar)
            if (IsReasonableGuiScale(bSize.X) && bSize.X >= ADAPT_MIN_BAR_WIDTH && bSize.X <= ADAPT_MAX_BAR_WIDTH) {
                controller.adaptLastBarWidth := bSize.X
                return bSize.X
            }
        }
    }
    if (controller.HasOwnProp("adaptLastBarWidth") && controller.adaptLastBarWidth > 0)
        return controller.adaptLastBarWidth
    state := GetRodAdaptState()
    return (state.lastBarWidth > 0) ? state.lastBarWidth : ADAPT_FALLBACK_BAR_WIDTH
}

ComputeAdaptiveEdgeMargin(halfW, fishPos) {
    global ADAPT_WALL_MARGIN_RATIO, ADAPT_WALL_NEAR_RATIO, ADAPT_WALL_FISH_PAD, ADAPT_MIN_WALL_MARGIN, ADAPT_MAX_WALL_MARGIN

    margin := AdaptClamp(halfW * ADAPT_WALL_MARGIN_RATIO, ADAPT_MIN_WALL_MARGIN, ADAPT_MAX_WALL_MARGIN)
    nearLeftWall := (fishPos <= (halfW + ADAPT_WALL_FISH_PAD))
    nearRightWall := (fishPos >= (1.0 - halfW - ADAPT_WALL_FISH_PAD))
    if (nearLeftWall || nearRightWall)
        margin := AdaptClamp(halfW * ADAPT_WALL_NEAR_RATIO, ADAPT_MIN_WALL_MARGIN, ADAPT_MAX_WALL_MARGIN)
    return margin
}

AdaptPeekTickDtScale(controller) {
    global ADAPT_REF_DT_MS, ADAPT_MIN_DT_SCALE, ADAPT_MAX_DT_SCALE

    if (!IsObject(controller) || !controller.HasOwnProp("adaptLastTickAt") || controller.adaptLastTickAt <= 0)
        return 1.0
    dtMs := A_TickCount - controller.adaptLastTickAt
    return AdaptClamp(dtMs / ADAPT_REF_DT_MS, ADAPT_MIN_DT_SCALE, ADAPT_MAX_DT_SCALE)
}

AdaptNormalizeFishSpeed(controller, fishVel) {
    dtScale := AdaptPeekTickDtScale(controller)
    controller.adaptLastTickAt := A_TickCount
    return Abs(fishVel) / dtScale
}

BuildManualControlParams() {
    global MAIN, ADAPT_DEFAULT_BRAKE_MULT, ADAPT_REF_BAR_WIDTH
    return {
        edgeBoundary: MAIN["edge_boundary"] + 0.0,
        closeThreshold: MAIN["close_threshold"] + 0.0,
        predictionScale: MAIN["prediction_strength"] + 0.0,
        neutralDuty: MAIN["neutral_duty_cycle"] + 0.0,
        kP: MAIN["proportional_gain"] + 0.0,
        kD: MAIN["derivative_gain"] + 0.0,
        kV: MAIN["velocity_damping"] + 0.0,
        brakeMult: ADAPT_DEFAULT_BRAKE_MULT,
        barWidth: ADAPT_REF_BAR_WIDTH
    }
}

ComputeAdaptiveBrakeMult(widthRatio, isJumping, isSettled) {
    global ADAPT_WIDE_BAR_THRESH, ADAPT_WIDE_BRAKE_MULT, ADAPT_DEFAULT_BRAKE_MULT
    global ADAPT_JUMP_BRAKE_MULT, ADAPT_NARROW_BRAKE_MULT
    global ADAPT_SHRUNK_BAR_THRESH, ADAPT_SHRUNK_JUMP_BRAKE, ADAPT_SHRUNK_SETTLED_BRAKE, ADAPT_SHRUNK_DEFAULT_BRAKE

    if (widthRatio < ADAPT_SHRUNK_BAR_THRESH)
        return isJumping ? ADAPT_SHRUNK_JUMP_BRAKE : (isSettled ? ADAPT_SHRUNK_SETTLED_BRAKE : ADAPT_SHRUNK_DEFAULT_BRAKE)
    if (isJumping)
        return ADAPT_JUMP_BRAKE_MULT
    if (widthRatio >= ADAPT_WIDE_BAR_THRESH)
        return ADAPT_WIDE_BRAKE_MULT
    if (isSettled && widthRatio < 1.0)
        return ADAPT_NARROW_BRAKE_MULT
    return ADAPT_DEFAULT_BRAKE_MULT
}

ComputeAdaptiveParams(controller, ctx, fishPos, barPos, fishVel, metricErr := "", skipMetrics := false) {
    global MAIN, ADAPT_REF_BAR_WIDTH, ADAPT_MIN_WIDTH_RATIO, ADAPT_MAX_WIDTH_RATIO
    global ADAPT_MIN_INV_WIDTH, ADAPT_MAX_INV_WIDTH, ADAPT_FAST_FISH_VEL, ADAPT_SETTLED_FISH_VEL
    global ADAPT_JUMP_PRED_SCALE, ADAPT_JUMP_KP_MULT, ADAPT_JUMP_KD_MULT, ADAPT_SETTLED_KV_MULT
    global ADAPT_JUMP_ERR_RATIO, ADAPT_SETTLED_ERR_RATIO, ADAPT_NARROW_PRED_SLOPE, ADAPT_SHRUNK_BAR_THRESH
    global ADAPT_MIN_CLOSE_THRESH, ADAPT_MAX_CLOSE_THRESH, ADAPT_WIDE_BAR_THRESH
    global ADAPT_WIDE_PRED_SCALE, ADAPT_WIDE_KV_SCALE

    if (!IsAutoAdaptEnabled())
        return BuildManualControlParams()

    barWidth := ReadLiveControllerBarWidth(controller, ctx)
    halfW := barWidth / 2.0
    widthRatio := AdaptClamp(barWidth / ADAPT_REF_BAR_WIDTH, ADAPT_MIN_WIDTH_RATIO, ADAPT_MAX_WIDTH_RATIO)
    invWidth := AdaptClamp(ADAPT_REF_BAR_WIDTH / barWidth, ADAPT_MIN_INV_WIDTH, ADAPT_MAX_INV_WIDTH)
    state := GetRodAdaptState()
    state.lastBarWidth := barWidth

    absErr := Abs(fishPos - barPos)
    normFishVel := AdaptNormalizeFishSpeed(controller, fishVel)
    isJumping := (normFishVel >= ADAPT_FAST_FISH_VEL || absErr > (halfW * ADAPT_JUMP_ERR_RATIO))
    isSettled := (!isJumping && normFishVel < ADAPT_SETTLED_FISH_VEL && absErr < (halfW * ADAPT_SETTLED_ERR_RATIO))

    widePredMult := (widthRatio >= ADAPT_WIDE_BAR_THRESH) ? ADAPT_WIDE_PRED_SCALE : 1.0
    wideKvMult := (widthRatio >= ADAPT_WIDE_BAR_THRESH) ? ADAPT_WIDE_KV_SCALE : 1.0
    narrowPredBoost := (widthRatio < 1.0) ? (1.0 + (1.0 - widthRatio) * ADAPT_NARROW_PRED_SLOPE) : 1.0
    jumpPredMult := isJumping ? ((widthRatio < ADAPT_SHRUNK_BAR_THRESH) ? 1.0 : ADAPT_JUMP_PRED_SCALE) : 1.0
    predScale := (MAIN["prediction_strength"] + 0.0) * state.dampBias * widePredMult * narrowPredBoost * jumpPredMult
    kP := (MAIN["proportional_gain"] + 0.0) * invWidth * state.gainBias * (isJumping ? ADAPT_JUMP_KP_MULT : 1.0)
    kD := (MAIN["derivative_gain"] + 0.0) * (isJumping ? ADAPT_JUMP_KD_MULT : 1.0)
    settledKvMult := (isSettled && widthRatio < 1.0) ? ADAPT_SETTLED_KV_MULT : 1.0
    kV := (MAIN["velocity_damping"] + 0.0) * state.dampBias * wideKvMult * settledKvMult

    adaptErr := (metricErr != "") ? metricErr : (fishPos - barPos)
    AdaptRecordControllerTick(controller, adaptErr, halfW, normFishVel, skipMetrics)
    edgeOut := ComputeAdaptiveEdgeMargin(halfW, fishPos)
    params := {
        edgeBoundary: edgeOut,
        closeThreshold: AdaptClamp((MAIN["close_threshold"] + 0.0) * widthRatio, ADAPT_MIN_CLOSE_THRESH, ADAPT_MAX_CLOSE_THRESH),
        predictionScale: predScale,
        neutralDuty: MAIN["neutral_duty_cycle"] + 0.0,
        kP: kP,
        kD: kD,
        kV: kV,
        brakeMult: ComputeAdaptiveBrakeMult(widthRatio, isJumping, isSettled),
        barWidth: barWidth
    }
    if (controller.adaptTicks = 1 || Abs(barWidth - state.lastShownBarW) >= 0.01) {
        state.lastShownBarW := barWidth
        steady := BuildRodSteadyParams(state)
        SyncAdaptiveTuningFieldsUi(steady)
        UpdateAdaptStatusUi(barWidth, edgeOut, steady.kP)
    }
    return params
}

ResetAdaptiveControllerStats(controller) {
    if (!IsObject(controller))
        return
    controller.adaptCommitted := false
    controller.adaptTicks := 0
    controller.adaptInBarTicks := 0
    controller.adaptOvershoots := 0
    controller.adaptSumAbsErr := 0.0
    controller.adaptLastSign := 0
    controller.adaptMaxFishVel := 0.0
}

EnsureAdaptiveControllerStats(controller) {
    if (!controller.HasOwnProp("adaptTicks")
        || !controller.HasOwnProp("adaptInBarTicks")
        || !controller.HasOwnProp("adaptOvershoots")
        || !controller.HasOwnProp("adaptSumAbsErr")
        || !controller.HasOwnProp("adaptLastSign")
        || !controller.HasOwnProp("adaptMaxFishVel")) {
        ResetAdaptiveControllerStats(controller)
    }
}

AdaptRecordControllerTick(controller, err, halfW, absFishVel, skipOvershoot := false) {
    global ADAPT_ERR_DEADZONE, ADAPT_ERR_BAR_DEADZONE_RATIO

    EnsureAdaptiveControllerStats(controller)

    absErr := Abs(err)
    controller.adaptTicks += 1
    controller.adaptSumAbsErr += absErr
    if (absErr <= halfW)
        controller.adaptInBarTicks += 1
    if (absFishVel > controller.adaptMaxFishVel)
        controller.adaptMaxFishVel := absFishVel

    deadzone := Max(ADAPT_ERR_DEADZONE, halfW * ADAPT_ERR_BAR_DEADZONE_RATIO)
    sign := (err > deadzone) ? 1 : ((err < -deadzone) ? -1 : 0)
    if (!skipOvershoot && sign != 0 && controller.adaptLastSign != 0 && sign != controller.adaptLastSign)
        controller.adaptOvershoots += 1
    if (sign != 0)
        controller.adaptLastSign := sign
}

AdaptOnCatchEnd(controller, isCaught) {
    global ADAPT_MIN_CATCH_TICKS, ADAPT_GAIN_MIN, ADAPT_GAIN_MAX, ADAPT_DAMP_MIN, ADAPT_DAMP_MAX
    global ADAPT_LAG_ABS_ERR, ADAPT_LAG_RATIO, ADAPT_GAIN_STEP, ADAPT_DAMP_STEP
    global ADAPT_OVERSHOOT_RATE_HIGH, ADAPT_OVERSHOOT_RATE_SEVERE
    global ADAPT_DECAY_OVERSHOOT_RATE, ADAPT_DECAY_INBAR_PCT, ADAPT_FAIL_LAG_OVERSHOOT

    if (!IsAutoAdaptEnabled() || !IsObject(controller) || (controller.HasOwnProp("adaptCommitted") && controller.adaptCommitted))
        return
    if (!controller.HasOwnProp("adaptTicks") || controller.adaptTicks < ADAPT_MIN_CATCH_TICKS)
        return
    controller.adaptCommitted := true

    state := GetRodAdaptState()
    n := controller.adaptTicks
    inBarPct := (controller.adaptInBarTicks / n) * 100.0
    avgAbsErr := controller.adaptSumAbsErr / n
    halfW := Max(0.05, state.lastBarWidth / 2.0)
    overshootRate := (controller.adaptOvershoots * 100.0) / n

    ; Only increase damping on genuine oscillation; boost responsiveness on laggy fails.
    oscillating := (overshootRate >= ADAPT_OVERSHOOT_RATE_HIGH) || (inBarPct < 88.0 && overshootRate >= 3.0) || (!isCaught && overshootRate >= ADAPT_FAIL_LAG_OVERSHOOT)
    if (oscillating) {
        state.dampBias := AdaptClamp(state.dampBias + ADAPT_DAMP_STEP, ADAPT_DAMP_MIN, ADAPT_DAMP_MAX)
        if (overshootRate >= ADAPT_OVERSHOOT_RATE_SEVERE || (inBarPct < 86.0 && overshootRate >= 3.5))
            state.gainBias := AdaptClamp(state.gainBias - (ADAPT_GAIN_STEP * 0.5), ADAPT_GAIN_MIN, ADAPT_GAIN_MAX)
    } else if (!isCaught || (overshootRate <= 1.5 && (avgAbsErr > ADAPT_LAG_ABS_ERR || avgAbsErr > (halfW * ADAPT_LAG_RATIO)))) {
        state.gainBias := AdaptClamp(state.gainBias + ADAPT_GAIN_STEP, ADAPT_GAIN_MIN, ADAPT_GAIN_MAX)
        state.dampBias := AdaptClamp(state.dampBias - (ADAPT_DAMP_STEP * 0.5), ADAPT_DAMP_MIN, ADAPT_DAMP_MAX)
    } else if (overshootRate <= ADAPT_DECAY_OVERSHOOT_RATE && inBarPct >= ADAPT_DECAY_INBAR_PCT) {
        state.dampBias := AdaptClamp((state.dampBias * 0.94) + 0.06, ADAPT_DAMP_MIN, ADAPT_DAMP_MAX)
    }

    state.catches += 1
    SyncAdaptiveTuningFieldsUi(BuildRodSteadyParams(state), true)
    UpdateAdaptStatusUi()
}

BuildRodSteadyParams(state) {
    global MAIN, ADAPT_REF_BAR_WIDTH, ADAPT_MIN_WIDTH_RATIO, ADAPT_MAX_WIDTH_RATIO
    global ADAPT_MIN_INV_WIDTH, ADAPT_MAX_INV_WIDTH, ADAPT_WIDE_BAR_THRESH
    global ADAPT_WIDE_PRED_SCALE, ADAPT_WIDE_KV_SCALE, ADAPT_NARROW_PRED_SLOPE
    global ADAPT_MIN_CLOSE_THRESH, ADAPT_MAX_CLOSE_THRESH
    global ADAPT_WALL_MARGIN_RATIO, ADAPT_MIN_WALL_MARGIN, ADAPT_MAX_WALL_MARGIN

    w := state.lastBarWidth
    if (w <= 0)
        return BuildManualControlParams()
    halfW := w / 2.0
    widthRatio := AdaptClamp(w / ADAPT_REF_BAR_WIDTH, ADAPT_MIN_WIDTH_RATIO, ADAPT_MAX_WIDTH_RATIO)
    invW := AdaptClamp(ADAPT_REF_BAR_WIDTH / w, ADAPT_MIN_INV_WIDTH, ADAPT_MAX_INV_WIDTH)
    widePred := (widthRatio >= ADAPT_WIDE_BAR_THRESH) ? ADAPT_WIDE_PRED_SCALE : 1.0
    wideKv := (widthRatio >= ADAPT_WIDE_BAR_THRESH) ? ADAPT_WIDE_KV_SCALE : 1.0
    narrowPred := (widthRatio < 1.0) ? (1.0 + (1.0 - widthRatio) * ADAPT_NARROW_PRED_SLOPE) : 1.0
    return {
        edgeBoundary: AdaptClamp(halfW * ADAPT_WALL_MARGIN_RATIO, ADAPT_MIN_WALL_MARGIN, ADAPT_MAX_WALL_MARGIN),
        closeThreshold: AdaptClamp((MAIN["close_threshold"] + 0.0) * widthRatio, ADAPT_MIN_CLOSE_THRESH, ADAPT_MAX_CLOSE_THRESH),
        predictionScale: (MAIN["prediction_strength"] + 0.0) * state.dampBias * widePred * narrowPred,
        kP: (MAIN["proportional_gain"] + 0.0) * invW * state.gainBias,
        kD: MAIN["derivative_gain"] + 0.0,
        kV: (MAIN["velocity_damping"] + 0.0) * state.dampBias * wideKv
    }
}

IsAdaptiveShownValue(key, rawText) {
    global g_AdaptShownValues
    return IsAutoAdaptEnabled() && g_AdaptShownValues.Has(key) && (g_AdaptShownValues[key] = rawText)
}

SyncAdaptiveTuningFieldsUi(ap := "", force := false) {
    global TuningEditMap, MAIN, g_AdaptShownValues

    if !(IsSet(TuningEditMap) && TuningEditMap is Map)
        return

    if (!IsAutoAdaptEnabled()) {
        RestoreManualTuningFieldsUi()
        return
    }

    if (!IsObject(ap)) {
        st := GetRodAdaptState()
        if (st.lastBarWidth <= 0) {
            RestoreManualTuningFieldsUi()
            return
        }
        ap := BuildRodSteadyParams(st)
    }

    vals := Map(
        "prediction_strength", ap.predictionScale,
        "close_threshold", ap.closeThreshold,
        "velocity_damping", Round(ap.kV),
        "proportional_gain", ap.kP,
        "derivative_gain", ap.kD,
        "edge_boundary", ap.edgeBoundary
    )
    ApplyDisplayedTuningMap(vals)
}

RestoreManualTuningFieldsUi() {
    global TuningEditMap, MAIN, g_AdaptShownValues

    g_AdaptShownValues := Map()
    for key, entry in TuningEditMap {
        if (!MAIN.Has(key))
            continue
        str := Format(entry.fmt, MAIN[key])
        try {
            if (!entry.ctrl.Focused && entry.ctrl.Value != str)
                entry.ctrl.Value := str
        }
    }
}

ApplyDisplayedTuningMap(vals) {
    global TuningEditMap, g_AdaptShownValues

    for key, val in vals {
        if (!TuningEditMap.Has(key))
            continue
        entry := TuningEditMap[key]
        str := Format(entry.fmt, entry.isInt ? Round(val) : val)
        g_AdaptShownValues[key] := str
        try {
            if (!entry.ctrl.Focused && entry.ctrl.Value != str)
                entry.ctrl.Value := str
        }
    }
}

UpdateAdaptStatusUi(barW := 0, edge := 0, kP := 0) {
    global AdaptStatusText, MAIN, ADAPT_REF_BAR_WIDTH, ADAPT_MIN_INV_WIDTH, ADAPT_MAX_INV_WIDTH
    global ADAPT_WALL_MARGIN_RATIO, ADAPT_MIN_WALL_MARGIN, ADAPT_MAX_WALL_MARGIN
    static lastTxt := ""

    if !(IsSet(AdaptStatusText) && AdaptStatusText)
        return
    if (!IsAutoAdaptEnabled()) {
        txt := "Adapt: Off (using manual values above)"
    } else {
        st := GetRodAdaptState()
        w := (barW > 0) ? barW : st.lastBarWidth
        if (w <= 0) {
            txt := "Adapt: Active (waiting for reel...)"
        } else {
            invW := AdaptClamp(ADAPT_REF_BAR_WIDTH / w, ADAPT_MIN_INV_WIDTH, ADAPT_MAX_INV_WIDTH)
            p := (kP > 0) ? kP : ((MAIN["proportional_gain"] + 0.0) * invW * st.gainBias)
            txt := Format("Adapt: bar {:.2f} | kP {:.2f} ({:.2f}x) | damp {:.2f}x [{}]", w, p, st.gainBias, st.dampBias, st.catches)
        }
    }
    if (txt != lastTxt) {
        AdaptStatusText.Value := txt
        lastTxt := txt
    }
}
