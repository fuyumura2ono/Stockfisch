#Requires AutoHotkey v2.0
#Warn All, Off
OnError((err, mode) => (FileAppend(err.Message "`n", "*"), ExitApp(1)))

fishSrc := FileRead(A_ScriptDir "\..\shared\Fish.ahk", "UTF-8")
stateStart := InStr(fishSrc, "CreateOppressorState() {")
readStart := InStr(fishSrc, "ReadOppressorObservation(ctx, cache := 0) {")
evalStart := InStr(fishSrc, "EvaluateOppressorParry(st, obs, fishX, barX, barW, now) {")
oppEnd := InStr(fishSrc, "class OppressorController extends FishingController {")
if (!stateStart || !readStart || !evalStart || !oppEnd) {
    FileAppend("FAIL: could not locate Oppressor functions in shared/Fish.ahk`n", "*")
    ExitApp(1)
}
oppLogic := SubStr(fishSrc, stateStart, readStart - stateStart) . "`n" . SubStr(fishSrc, evalStart, oppEnd - evalStart)

memSrc := FileRead(A_ScriptDir "\..\shared\Memory.ahk", "UTF-8")
rodStart := InStr(memSrc, "GetKnownRodNames() {")
if (!rodStart) {
    FileAppend("FAIL: could not locate rod helpers in shared/Memory.ahk`n", "*")
    ExitApp(1)
}
rodLogic := SubStr(memSrc, rodStart)

harness := '
(
#Requires AutoHotkey v2.0
#Warn All, Off
OnError((err, mode) => (FileAppend("ERR: " err.Message " @ line " err.Line Chr(10), "*"), ExitApp(1)))

IsReasonableGuiScale(v) => (v != "" && IsNumber(v) && v >= -2.0 && v <= 3.0)

global g_FailCount := 0
Assert(cond, msg) {
    global g_FailCount
    if (!cond) {
        g_FailCount++
        FileAppend("FAIL: " msg Chr(10), "*")
    }
}

; Deterministic LCG for reproducible Monte Carlo sims
global g_Seed := 133742
Rand01() {
    global g_Seed
    g_Seed := Mod(g_Seed * 1103515245 + 12345, 2147483648)
    return g_Seed / 2147483648.0
}
RandRange(lo, hi) => lo + (hi - lo) * Rand01()

; 1. Rod name detection
Assert(IsOppressorRodText("Oppressor"), "Oppressor plain name match")
Assert(IsOppressorRodText("Oppressor Rod"), "Oppressor Rod match")
Assert(ExtractPureRodName("Oppressor") = "Oppressor", "ExtractPureRodName finds Oppressor")
Assert(!IsOppressorRodText("Black Fairy"), "Non-Oppressor does not match")

; 2. Real capture 1 replay (Hit 1: spawn -> hover -> dive onto Marker at 0.8532)
st := CreateOppressorState()
barCY := 898.5, projH := 269.0
framesHit1 := [
    [2422, 78.5, 0.1800],
    [2500, 199.5, 0.1800],
    [2656, 244.5, 0.1800],
    [2812, 237.5, 0.1670],
    [3125, 213.5, 0.1155],
    [3437, 206.5, 0.0807],
    [3594, 282.5, 0.0701],
    [3750, 483.5, 0.0628],
    [3828, 652.5, 0.0611],
    [3906, 853.5, 0.0601]
]
parryTicks := []
committedAt := 0
for _, f in framesHit1 {
    t := f[1], cy := f[2], mw := f[3]
    obs := { projAddr: 100, projCY: cy, projH: projH, barCY: barCY,
             markerAddr: 200, markerX: 0.8532, markerW: mw,
             landingAddr: 0, landingX: "", hasMiss: false }
    barX := (t >= 3400) ? 0.78 : 0.35
    res := EvaluateOppressorParry(st, obs, 0.25, barX, 0.40, t)
    if (res.mode = "OPPRESSOR" && committedAt = 0)
        committedAt := t
    if (res.shouldParry)
        parryTicks.Push(t)
}
Assert(committedAt = 3125, "Hit 1 commits once markerW <= 0.135 (got " committedAt ")")
Assert(parryTicks.Length = 1, "Hit 1 parries exactly once (got " parryTicks.Length ")")
Assert(parryTicks.Length >= 1 && parryTicks[1] >= 3750 && parryTicks[1] <= 3906, "Hit 1 parries in dive window")

; 3. Bounce phase replay (same Projectile launches UP from barCY, LandingShadow at 0.1429)
bounceParries := []
bounceFrames := [
    [4656, 869.5], [4687, 819.5], [4718, 770.5], [4781, 701.5], [4843, 618.5],
    [4920, 460.0], [5000, 380.0], [5080, 420.0], [5160, 520.0], [5220, 660.0], [5280, 820.0]
]
bounceCommitted := false
for _, f in bounceFrames {
    t := f[1], cy := f[2]
    obs := { projAddr: 100, projCY: cy, projH: projH, barCY: barCY,
             markerAddr: 0, markerX: "", markerW: "",
             landingAddr: 300, landingX: 0.1429, hasMiss: false }
    barX := (t >= 5050) ? 0.20 : 0.70
    res := EvaluateOppressorParry(st, obs, 0.85, barX, 0.40, t)
    if (t = 4656 && res.mode = "OPPRESSOR" && res.targetX <= 0.30)
        bounceCommitted := true
    if (res.shouldParry)
        bounceParries.Push(t)
}
Assert(bounceCommitted, "Bounce commits immediately toward LandingShadow at 0.1429")
Assert(bounceParries.Length = 1, "Bounce parries exactly once")
Assert(bounceParries.Length >= 1 && bounceParries[1] = 5220, "Bounce fires on descent after apex")

; 4. Does NOT fire if bar does not cover targetX
st2 := CreateOppressorState()
EvaluateOppressorParry(st2, { projAddr: 101, projCY: 200.0, projH: 269.0, barCY: 898.5, markerAddr: 201, markerX: 0.85, markerW: 0.08, landingAddr: 0, landingX: "", hasMiss: false }, 0.20, 0.20, 0.30, 1000)
EvaluateOppressorParry(st2, { projAddr: 101, projCY: 450.0, projH: 269.0, barCY: 898.5, markerAddr: 201, markerX: 0.85, markerW: 0.065, landingAddr: 0, landingX: "", hasMiss: false }, 0.20, 0.20, 0.30, 1080)
resFar := EvaluateOppressorParry(st2, { projAddr: 101, projCY: 680.0, projH: 269.0, barCY: 898.5, markerAddr: 201, markerX: 0.85, markerW: 0.060, landingAddr: 0, landingX: "", hasMiss: false }, 0.20, 0.20, 0.30, 1150)
Assert(!resFar.shouldParry, "Does not waste parry when bar is far from targetX")

; 5. MissText clears tracking cleanly
resMiss := EvaluateOppressorParry(st2, { projAddr: 101, projCY: 898.5, projH: 269.0, barCY: 898.5, markerAddr: 0, markerX: "", markerW: "", landingAddr: 0, landingX: "", hasMiss: true }, 0.20, 0.20, 0.30, 1250)
Assert(resMiss.mode = "NORM" && !resMiss.shouldParry && st2.targetAddr = 0, "MissText resets tracking cleanly")

; 6. Brief marker-vanish grace before impact still parries
st3 := CreateOppressorState()
EvaluateOppressorParry(st3, { projAddr: 102, projCY: 200.0, projH: 269.0, barCY: 898.5, markerAddr: 202, markerX: 0.60, markerW: 0.08, landingAddr: 0, landingX: "", hasMiss: false }, 0.60, 0.60, 0.30, 2000)
EvaluateOppressorParry(st3, { projAddr: 102, projCY: 450.0, projH: 269.0, barCY: 898.5, markerAddr: 202, markerX: 0.60, markerW: 0.065, landingAddr: 0, landingX: "", hasMiss: false }, 0.60, 0.60, 0.30, 2080)
resGrace := EvaluateOppressorParry(st3, { projAddr: 102, projCY: 680.0, projH: 269.0, barCY: 898.5, markerAddr: 0, markerX: "", markerW: "", landingAddr: 0, landingX: "", hasMiss: false }, 0.60, 0.60, 0.30, 2140)
Assert(resGrace.shouldParry && resGrace.mode = "OPPRESSOR", "Grace window still parries if Marker disappears early")

; 7. 5,000-trial closed-loop Monte Carlo simulation (Hit 1 + Bounce + multi-res + bar physics)
simTrials := 5000
hit1Ok := 0, bounceOk := 0, falseFires := 0, doubleFires := 0, missedReach := 0
resScales := [0.667, 1.0, 1.333] ; 720p, 1080p, 1440p

Loop simTrials {
    idx := A_Index
    sc := resScales[Mod(idx - 1, 3) + 1]
    bCY := 898.5 * sc
    pH := 269.0 * sc
    barW := RandRange(0.16, 0.46)
    halfW := barW / 2.0
    fishX := RandRange(0.08, 0.92)
    barX := Max(halfW, Min(1.0 - halfW, fishX))
    barV := 0.0
    m1X := RandRange(0.04, 0.96)
    b2X := RandRange(0.04, 0.96)
    hoverMs := RandRange(900.0, 1200.0)
    diveMs := RandRange(340.0, 520.0)
    bounceMs := RandRange(720.0, 1050.0)
    bouncePeakRelY := RandRange(0.95, 2.30)

    simSt := CreateOppressorState()
    dt := 16
    ; --- Hit 1 simulation ---
    t := 0, h1Parries := 0, h1Good := false
    totalH1 := hoverMs + diveMs
    while (t <= totalH1 + 32) {
        if (t <= hoverMs) {
            frac := t / hoverMs
            cy := (78.5 + 160.0 * Sin(Min(1.0, frac * 3.0) * 1.57) - 35.0 * frac) * sc
            mw := 0.180 - 0.105 * frac
        } else {
            u := Min(1.0, (t - hoverMs) / diveMs)
            startCY := 203.5 * sc
            cy := startCY + (bCY - startCY) * (u * u)
            mw := 0.075 - 0.015 * u
        }
        obs := { projAddr: 1000 + idx, projCY: cy, projH: pH, barCY: bCY,
                 markerAddr: 2000 + idx, markerX: m1X, markerW: mw,
                 landingAddr: 0, landingX: "", hasMiss: false }
        res := EvaluateOppressorParry(simSt, obs, fishX, barX, barW, 10000 + t)
        ; Simple damped bar physics toward res.targetX
        err := res.targetX - barX
        acc := Max(-0.0022, Min(0.0022, err * 0.018 - barV * 0.09))
        barV := Max(-0.0022, Min(0.0022, barV + acc * dt))
        barX := Max(halfW, Min(1.0 - halfW, barX + barV * dt))
        if (res.shouldParry) {
            h1Parries++
            rel := (bCY - cy) / pH
            if (t < hoverMs || rel > 1.55 || rel < -0.35 || Abs(barX - m1X) > halfW + 0.04)
                falseFires++
            else
                h1Good := true
        }
        t += dt
    }
    if (h1Parries > 1)
        doubleFires++
    if (h1Good)
        hit1Ok++
    else
        missedReach++

    ; --- Bounce simulation (after 80ms hitstop) ---
    t := 0, bParries := 0, bGood := false
    tBase := 10000 + Round(totalH1) + 120
    while (t <= bounceMs + 32) {
        u := Min(1.0, t / bounceMs)
        ; Parabolic arc: u=0 at barCY, u=0.5 at apex (barCY - peakRelY*pH), u=1.0 at barCY
        arc := 4.0 * u * (1.0 - u)
        cy := bCY - arc * bouncePeakRelY * pH
        obs := { projAddr: 1000 + idx, projCY: cy, projH: pH, barCY: bCY,
                 markerAddr: 0, markerX: "", markerW: "",
                 landingAddr: 3000 + idx, landingX: b2X, hasMiss: false }
        res := EvaluateOppressorParry(simSt, obs, fishX, barX, barW, tBase + t)
        err := res.targetX - barX
        acc := Max(-0.0022, Min(0.0022, err * 0.018 - barV * 0.09))
        barV := Max(-0.0022, Min(0.0022, barV + acc * dt))
        barX := Max(halfW, Min(1.0 - halfW, barX + barV * dt))
        if (res.shouldParry) {
            bParries++
            rel := (bCY - cy) / pH
            if (u < 0.5 || rel > 1.55 || rel < -0.35 || Abs(barX - b2X) > halfW + 0.04)
                falseFires++
            else
                bGood := true
        }
        t += dt
    }
    if (bParries > 1)
        doubleFires++
    if (bGood)
        bounceOk++
}

Assert(falseFires = 0, "Zero false/early/ascent parry fires across 5000 sims (got " falseFires ")")
Assert(doubleFires = 0, "Zero double parry fires across 5000 sims (got " doubleFires ")")
Assert(hit1Ok >= 4980, "Hit 1 success rate >= 99.6% across 5000 sims (got " hit1Ok "/5000)")
Assert(bounceOk >= 4950, "Bounce success rate >= 99.0% across 5000 sims (got " bounceOk "/5000)")

if (g_FailCount > 0) {
    FileAppend("OPPRESSOR TESTS FAILED: " g_FailCount " (h1=" hit1Ok " b=" bounceOk " false=" falseFires " dbl=" doubleFires ")" Chr(10), "*")
    ExitApp(1)
}
FileAppend("Oppressor sims passed: trials=" simTrials " hit1=" hit1Ok "/" simTrials " bounce=" bounceOk "/" simTrials " false=" falseFires " dbl=" doubleFires Chr(10), "*")
ExitApp(0)
)' . "`n" . rodLogic . "`n" . oppLogic

tmpPath := A_Temp "\oppressor_test_" A_TickCount ".ahk"
FileOpen(tmpPath, "w", "UTF-8-RAW").Write(harness)
try {
    code := RunWait('"' A_AhkPath '" /ErrorStdOut "' tmpPath '"')
} finally {
    try FileDelete(tmpPath)
}
if (code != 0)
    ExitApp(code)
FileAppend("Oppressor replay + 5000 sims passed`n", "*")
ExitApp(0)
