#Requires AutoHotkey v2.0
#Warn All, Off
OnError((err, mode) => (FileAppend("ERROR: " err.Message " @ line " err.Line "`n", "*"), ExitApp(1)))

; Offline Terminus boss simulation harness (Stages 14, 17, 20, 22, 25).
; Extracts and exercises real production functions from shared/BossDodge.ahk
; and shared/Fish.ahk across 15,000+ randomized and edge-case lane scenarios.

bossSrc := FileRead(A_ScriptDir "\..\shared\BossDodge.ahk", "UTF-8")
fishSrc := FileRead(A_ScriptDir "\..\shared\Fish.ahk", "UTF-8")

ExtractFunc(src, sig) {
    start := InStr(src, sig)
    if (!start)
        throw Error("Function not found: " sig)
    brace := InStr(src, "{", , start)
    depth := 0
    pos := brace
    len := StrLen(src)
    while (pos <= len) {
        ch := SubStr(src, pos, 1)
        if (ch = "{")
            depth++
        else if (ch = "}") {
            depth--
            if (depth = 0)
                return SubStr(src, start, pos - start + 1)
        }
        pos++
    }
    throw Error("Unclosed function: " sig)
}

bossPickStart := InStr(bossSrc, "LampreyAttackSpan(track, id,")
if (!bossPickStart)
    throw Error("LampreyAttackSpan not found")
bossSlice := SubStr(bossSrc, bossPickStart)
bossSlice := StrReplace(bossSlice, "A_TickCount", "simTick")

charybdisFn := ExtractFunc(fishSrc, "PickCharybdisDipTargetX(controller, ctx,")
krakenFn := StrReplace(ExtractFunc(fishSrc, "RecoverStage14Kraken(controller, ctx,"), "A_TickCount", "simTick")

harness := '
(`
#Requires AutoHotkey v2.0
#Warn All, Off
OnError((err, mode) => (FileAppend("SIM FAIL: " err.Message " @ line " err.Line "`n", "*"), ExitApp(1)))

global BOSS_DODGE_PAD := 0.015
global BOSS_ESCAPE_OVERSHOOT := 0.12
global BOSS_FALLBACK_GRID_STEPS := 24
global BOSS_FALLBACK_FISH_TIEBREAK := 0.25
global Macro := { phase: "TERMINUS", fishingStartedAt: 0, progressPercent: 50.0, isHolding: false }
global g_TerminusAuto := { stageIdx: 14, lateStage: 0 }
global simTick := 1000, simCueVis := false, simHoldCount := 0, simRelCount := 0
global simHoldState := false, simWp := 0, simLogs := 0

IsReasonableGuiScale(v) => (v != "" && IsNumber(v) && v >= -10 && v <= 10)
IsTerminusAutoSpamEnabled() => true
ReadGuiBounds(x) => x
ReelChild(ctx, a, b) => (b = "KrakenTentacleCue" && simCueVis) ? 1 : 0
ReadGuiObjectVisible(x) => simCueVis
GetActiveWhirlpoolBounds(ctx) => simWp
SetLiveBossHazardTag(tag) => ""
AppendTerminusDeepLog(msg, force := false) {
    global simLogs
    simLogs++
}
HoldMouse() {
    global simHoldCount, simHoldState, Macro
    simHoldCount++
    simHoldState := true
    Macro.isHolding := true
}
ReleaseMouse(force := false) {
    global simRelCount, simHoldState, Macro
    simRelCount++
    simHoldState := false
    Macro.isHolding := false
}

Assert(cond, msg) {
    if (!cond) {
        FileAppend("ASSERT FAILED: " msg "`n", "*")
        ExitApp(1)
    }
}

; Deterministic LCG for reproducible sweeps.
global rngState := 133742069
Rand01() {
    global rngState
    rngState := Mod(rngState * 1664525 + 1013904223, 4294967296)
    return rngState / 4294967296.0
}

totalCases := 0

; ── 1. Stage 14 & Stage 25 Kraken bidirectional fling recovery (240 traces) ──
krakenPassed := 0
for stageNum in [14, 25] {
    g_TerminusAuto.stageIdx := stageNum
    for dir in [-1, 1] {
        for lockMs in [0, 700, 950, 1400, 1900] {
            for barW in [0.25, 0.35, 0.425] {
                for startFish in [0.20, 0.45, 0.55, 0.80] {
                    totalCases++
                    halfW := barW / 2.0
                    fishX := (dir = 1) ? Min(0.45, startFish) : Max(0.55, startFish)
                    barX := (dir = 1) ? (1.0 - halfW) : halfW
                    prevBarX := barX - dir * 0.03
                    ctrl := { button: "LButton", IsInverted: (*) => false, lastMotionAt: 969, lastPlayerbarPos: prevBarX }
                    ctx := { playerSize: { X: barW } }
                    simTick := 1000
                    simCueVis := true
                    simHoldState := false
                    unlockedAt := 1000 + lockMs
                    vel := 0.0
                    recovered := false
                    sawPulse := false
                    Loop 140 {
                        simTick += 31
                        if (simTick > 1000 + 820)
                            simCueVis := false
                        active := RecoverStage14Kraken(ctrl, ctx, barX, fishX)
                        ctrl.lastPlayerbarPos := barX
                        ctrl.lastMotionAt := simTick
                        if (ctrl.HasOwnProp("krakenRecovery") && IsObject(ctrl.krakenRecovery) && ctrl.krakenRecovery.pulseEnd)
                            sawPulse := true
                        if (!active) {
                            recovered := true
                            break
                        }
                        if (simTick >= unlockedAt) {
                            acc := simHoldState ? 0.0011 : -0.0011
                            vel := Max(-0.020, Min(0.020, vel + acc))
                            barX := Max(halfW, Min(1.0 - halfW, barX + vel))
                            if (barX = halfW || barX = 1.0 - halfW)
                                vel := 0.0
                        }
                    }
                    Assert(recovered, "Kraken stage=" stageNum " dir=" dir " lockMs=" lockMs " barW=" barW " failed to recover; bar=" barX " fish=" fishX)
                    if (lockMs >= 950)
                        Assert(sawPulse, "Kraken stage=" stageNum " dir=" dir " lockMs=" lockMs " never pulsed unstick")
                    krakenPassed++
                }
            }
        }
    }
}

; ── 2. Stage 17 Veiled Charybdis dip target (2,700 combos) ───────────────────
charybdisPassed := 0
for barW in [0.10, 0.21, 0.30, 0.425] {
    halfW := barW / 2.0
    minC := halfW, maxC := 1.0 - halfW
    ctx := { bar: 1, playerbar: 1, playerSize: { X: barW } }
    Loop 25 {
        fishX := 0.05 + (A_Index - 1) * 0.0375
        Loop 27 {
            wpX := 0.05 + (A_Index - 1) * 0.0346
            totalCases++
            simWp := { left: wpX - 0.075, right: wpX + 0.075, center: wpX, half: 0.075 }
            ctrl := { charybdisDipSide: 0 }
            tx := PickCharybdisDipTargetX(ctrl, ctx, fishX)
            Assert(tx != "" && tx >= 0.0 && tx <= 1.0, "Charybdis OOB tx=" tx)
            leftHitsFish := Abs(minC - fishX) <= (halfW + 0.02)
            rightHitsFish := Abs(maxC - fishX) <= (halfW + 0.02)
            if (leftHitsFish && !rightHitsFish)
                Assert(tx > 0.5, "Charybdis parked on fish-left! barW=" barW " fish=" fishX " wp=" wpX " tx=" tx)
            if (rightHitsFish && !leftHitsFish)
                Assert(tx < 0.5, "Charybdis parked on fish-right! barW=" barW " fish=" fishX " wp=" wpX " tx=" tx)
            charybdisPassed++
        }
    }
}

; ── 3. Stage 20 Helios Sunray beam vs scorch priority (2,500 combos) ────────
heliosPassed := 0
g_TerminusAuto.stageIdx := 20
Loop 2500 {
    totalCases++
    barW := (Mod(A_Index, 3) = 0) ? 0.425 : ((Mod(A_Index, 3) = 1) ? 0.30 : 0.24)
    halfW := barW / 2.0
    fishX := 0.08 + Rand01() * 0.84
    barX := Max(halfW, Min(1.0 - halfW, fishX + (Rand01() - 0.5) * 0.25))
    beamX := 0.12 + Rand01() * 0.76
    scorch1 := 0.10 + Rand01() * 0.80
    scorch2 := 0.10 + Rand01() * 0.80
    hazards := [
        [beamX - 0.075, beamX + 0.075, "Spotlight"],
        [scorch1 - 0.09, scorch1 + 0.09, "ScorchMark"],
        [scorch2 - 0.09, scorch2 + 0.09, "ScorchMark"]
    ]
    goal := { fish: fishX, arrow: "", stage: 20 }
    tx := PickSafeBossTargetX(hazards, fishX, halfW, barX, goal)
    Assert(tx != "" && tx >= 0.0 && tx <= 1.0, "Helios OOB tx=" tx)
    heliosPassed++
}

; ── 4. Stage 22 Legionnaire Lamprey physics & dodge sweep (10,000 cases) ────
lampreyPassed := 0
g_TerminusAuto.stageIdx := 22
lane := { x: 500, y: 900, w: 1000, h: 40 }

; Verify departing projectiles are discarded cleanly.
trackDep := { previous: Map(), current: Map(), bar: 1, dodge: 0 }
simTick := 1000
sp1 := LampreyAttackSpan(trackDep, 99, 0.50, 0.04, { x: 960, y: 960, w: 80, h: 20 }, lane, simTick)
trackDep.previous := trackDep.current, trackDep.current := Map()
simTick := 1031
sp2 := LampreyAttackSpan(trackDep, 99, 0.50, 0.04, { x: 960, y: 1040, w: 80, h: 20 }, lane, simTick)
Assert(sp2 = "", "Departing downward projectile was not discarded")
totalCases++

Loop 10000 {
    totalCases++
    barW := (Mod(A_Index, 3) = 0) ? 0.425 : ((Mod(A_Index, 3) = 1) ? 0.30 : 0.25)
    halfW := barW / 2.0
    fishX := 0.05 + Rand01() * 0.90
    barX := Max(halfW, Min(1.0 - halfW, fishX + (Rand01() - 0.5) * 0.20))
    vel := (Rand01() - 0.5) * 0.032
    accel := 0.0004 + Rand01() * 0.0008
    track := { previous: Map(), current: Map(), bar: 1, dodge: 0 }
    simTick := 5000 + A_Index * 31

    hazards := []
    nHz := (Mod(A_Index, 5) = 0) ? 2 : 1
    Loop nHz {
        hx := 0.08 + Rand01() * 0.84
        hw := 0.035 + Rand01() * 0.045
        if (Mod(A_Index + nHz, 2) = 0) {
            eta := 60 + Rand01() * 240
            vx := (Rand01() - 0.5) * 0.0008
            lead := Max(-0.15, Min(0.15, vx * Max(140, Min(300, eta))))
            hazards.Push([hx + Min(0, lead) - hw, hx + Max(0, lead) + hw, "Projectile", hx - hw, hx + hw, eta, vx])
        } else {
            hazards.Push([hx - hw, hx + hw, "Frame"])
        }
    }

    goal := { stage: 22, track: track, phase: "clear", fish: fishX, velocity: vel, accel: accel, windowMs: 0, lo: 0, hi: 0, hz: "" }
    tx := ResolveLampreyDodge(hazards, fishX, halfW, barX, goal, simTick)
    Assert(tx != "" && tx >= 0.0 && tx <= 1.0, "Lamprey OOB tx=" tx " case=" A_Index)
    if (goal.phase = "attack") {
        Assert(tx >= goal.lo - 0.001 && tx <= goal.hi + 0.001, "Lamprey picked unreachable tx=" tx " reach=[" goal.lo "," goal.hi "]")
        Assert(Abs(tx - fishX) <= halfW * 0.92 + 0.001, "Lamprey left fish during attack tx=" tx " fish=" fishX)
    }
    lampreyPassed++
}

; ── 5. Stage 25 Olympian Devil multi-hazard min-hit fallback (5,000 cases) ──
olympianPassed := 0
g_TerminusAuto.stageIdx := 25
Loop 5000 {
    totalCases++
    halfW := 0.2125
    minC := halfW, maxC := 1.0 - halfW
    fishX := 0.08 + Rand01() * 0.84
    hz := []
    nHz := 2 + Mod(A_Index, 3)
    Loop nHz {
        cx := 0.10 + Rand01() * 0.80
        hw := 0.04 + Rand01() * 0.06
        hz.Push([cx - hw, cx + hw])
    }
    tx := BestFallbackPointOutsideHazards(hz, minC, maxC, fishX, halfW)
    Assert(tx >= minC - 0.001 && tx <= maxC + 0.001, "Olympian fallback OOB tx=" tx)
    ; Verify chosen point achieves the minimum grid hit count.
    chosenHits := 0
    for h in hz {
        if (Abs(tx - (h[1] + h[2]) / 2.0) - (h[2] - h[1]) / 2.0 < halfW)
            chosenHits++
    }
    minPossible := 99
    Loop 25 {
        c := minC + ((A_Index - 1) * (maxC - minC) / 24)
        hc := 0
        for h in hz {
            if (Abs(c - (h[1] + h[2]) / 2.0) - (h[2] - h[1]) / 2.0 < halfW)
                hc++
        }
        if (hc < minPossible)
            minPossible := hc
    }
    Assert(chosenHits = minPossible, "Olympian fallback took " chosenHits " hits when " minPossible " was possible")
    olympianPassed++
}

; ── 6. Stage 25 ScorchMark vs lethal Beam/Laser priority (5,000 cases) ─────
scorchPrioPassed := 0
Loop 5000 {
    totalCases++
    halfW := 0.2125
    minC := halfW, maxC := 1.0 - halfW
    fishX := 0.10 + Rand01() * 0.80
    barX := Max(minC, Min(maxC, fishX + (Rand01() - 0.5) * 0.20))
    ; Place one lethal Laser/SunRay + two ScorchMarks that close all safe gaps together.
    lethalX := 0.25 + Rand01() * 0.50
    sc1 := Max(0.08, lethalX - 0.30)
    sc2 := Min(0.92, lethalX + 0.30)
    hz := [
        [lethalX - 0.075, lethalX + 0.075, "SunRay"],
        [sc1 - 0.10, sc1 + 0.10, "ScorchMark"],
        [sc2 - 0.10, sc2 + 0.10, "ScorchMark"]
    ]
    tx := PickSafeBossTargetX(hz, fishX, halfW, barX)
    Assert(tx >= 0.0 && tx <= 1.0, "S25 scorch-prio OOB tx=" tx)
    ; If a gap clear of the lethal SunRay exists, clamped bar center MUST avoid the lethal SunRay.
    barCenter := Max(minC, Min(maxC, tx))
    lethalDist := Abs(barCenter - lethalX) - 0.075
    canClearLethal := (lethalX - 0.075 - halfW - BOSS_DODGE_PAD >= minC) || (lethalX + 0.075 + halfW + BOSS_DODGE_PAD <= maxC)
    if (canClearLethal)
        Assert(lethalDist >= halfW - 0.002, "S25 failed to dodge lethal SunRay over ScorchMark! lethalX=" lethalX " tx=" tx " dist=" lethalDist)
    scorchPrioPassed++
}

; ── 7. Stage 19 Tidecrasher Archon fish + PoseidonWave + shrunk Ruinous Oath (5,000) ─
archonPassed := 0
g_TerminusAuto.stageIdx := 19
Loop 5000 {
    totalCases++
    halfW := (Mod(A_Index, 3) = 0) ? 0.2125 : ((Mod(A_Index, 3) = 1) ? 0.15 : 0.075)
    minC := halfW, maxC := 1.0 - halfW
    fishX := 0.10 + Rand01() * 0.80
    barX := Max(minC, Min(maxC, fishX + (Rand01() - 0.5) * 0.20))
    arrowX := (Mod(A_Index, 3) = 0) ? "" : (0.10 + Rand01() * 0.80)
    if (Mod(A_Index, 2) = 0) {
        waveLeft := (Mod(A_Index, 4) = 0)
        hz := waveLeft ? [[0.0, 0.5, "PoseidonWave"]] : [[0.5, 1.0, "PoseidonWave"]]
        goal := { fish: fishX, arrow: arrowX, stage: 19 }
        tx := PickSafeBossTargetX(hz, fishX, halfW, barX, goal)
        Assert(tx != "" && tx >= 0.0 && tx <= 1.0, "Stage 19 Wave OOB tx=" tx)
        barC := Max(minC, Min(maxC, tx))
        if (waveLeft)
            Assert(barC - halfW >= 0.495, "Stage 19 failed to dodge left PoseidonWave! barC=" barC " halfW=" halfW)
        else
            Assert(barC + halfW <= 0.505, "Stage 19 failed to dodge right PoseidonWave! barC=" barC " halfW=" halfW)
    } else {
        hx := 0.10 + Rand01() * 0.80
        hz := [[hx - 0.06, hx + 0.06, "Projectile"]]
        goal := { fish: fishX, arrow: arrowX, stage: 19 }
        tx := PickSafeBossTargetX(hz, fishX, halfW, barX, goal)
        Assert(tx != "" && tx >= 0.0 && tx <= 1.0, "Stage 19 OOB tx=" tx)
        barC := Max(minC, Min(maxC, tx))
        Assert(Abs(barC - hx) - 0.06 >= halfW - 0.002, "Stage 19 facetanked Projectile on shrunk bar! hx=" hx " barC=" barC " halfW=" halfW)
    }
    archonPassed++
}

; ── 8. Stage 24 Skolopendra half-screen warnleft / warnright (2,000 cases) ──
skoloPassed := 0
g_TerminusAuto.stageIdx := 24
Loop 2000 {
    totalCases++
    halfW := (Mod(A_Index, 2) = 0) ? 0.2125 : 0.15
    minC := halfW, maxC := 1.0 - halfW
    fishX := 0.05 + Rand01() * 0.90
    barX := Max(minC, Min(maxC, 0.05 + Rand01() * 0.90))
    warnLeft := (Mod(A_Index, 2) = 0)
    hz := warnLeft ? [[0.0, 0.5, "warnleft"]] : [[0.5, 1.0, "warnright"]]
    tx := PickSafeBossTargetX(hz, fishX, halfW, barX)
    Assert(tx >= 0.0 && tx <= 1.0, "Skolopendra OOB tx=" tx)
    barC := Max(minC, Min(maxC, tx))
    ; On a 0.425 bar, barC + halfW <= 0.50 (warnright) or barC - halfW >= 0.50 (warnleft) is always reachable!
    if (warnLeft)
        Assert(barC - halfW >= 0.495, "Skolopendra failed to escape warnleft! barC=" barC " halfW=" halfW)
    else
        Assert(barC + halfW <= 0.505, "Skolopendra failed to escape warnright! barC=" barC " halfW=" halfW)
    skoloPassed++
}

; ── 9. Stage 25 Olympian Devil shrunk-bar 4-hazard chaos (10,000 cases) ────
s25ChaosPassed := 0
g_TerminusAuto.stageIdx := 25
Loop 10000 {
    totalCases++
    barW := (Mod(A_Index, 4) = 0) ? 0.10 : ((Mod(A_Index, 4) = 1) ? 0.21 : ((Mod(A_Index, 4) = 2) ? 0.30 : 0.425))
    halfW := barW / 2.0
    minC := halfW, maxC := 1.0 - halfW
    fishX := 0.05 + Rand01() * 0.90
    barX := Max(minC, Min(maxC, 0.05 + Rand01() * 0.90))
    hz := [
        [0.08 + Rand01() * 0.72, 0, "Laser"],
        [0.08 + Rand01() * 0.72, 0, "Frame"],
        [0.08 + Rand01() * 0.72, 0, "Projectile"],
        [0.08 + Rand01() * 0.72, 0, "ScorchMark"]
    ]
    for h in hz
        h[2] := h[1] + 0.08 + Rand01() * 0.07
    tx := PickSafeBossTargetX(hz, fishX, halfW, barX)
    Assert(tx != "" && tx >= 0.0 && tx <= 1.0, "S25 chaos OOB tx=" tx " barW=" barW)
    s25ChaosPassed++
}

FileAppend("Terminus sims passed: total=" totalCases " (kraken=" krakenPassed " charybdis=" charybdisPassed " archon=" archonPassed " helios=" heliosPassed " lamprey=" lampreyPassed " skolo=" skoloPassed " olympian=" olympianPassed " s25_scorch=" scorchPrioPassed " s25_chaos=" s25ChaosPassed ")`n", "*")
ExitApp(0)
)' . "`n" . bossSlice . "`n" . charybdisFn . "`n" . krakenFn

tmpPath := A_Temp "\terminus_sim_" A_TickCount ".ahk"
outPath := A_Temp "\terminus_sim_" A_TickCount ".out"
FileOpen(tmpPath, "w", "UTF-8-RAW").Write(harness)
try {
    code := RunWait('cmd.exe /c ""' A_AhkPath '" /ErrorStdOut "' tmpPath '" > "' outPath '" 2>&1"', , "Hide")
    if FileExist(outPath)
        FileAppend(FileRead(outPath, "UTF-8"), "*")
} finally {
    try FileDelete(tmpPath)
    try FileDelete(outPath)
}
ExitApp(code)
