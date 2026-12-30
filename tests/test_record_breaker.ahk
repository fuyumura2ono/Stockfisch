#Requires AutoHotkey v2.0
#Warn All, Off
OnError((err, mode) => (FileAppend(err.Message "`n", "*"), ExitApp(1)))

fishSrc := FileRead(A_ScriptDir "\..\shared\Fish.ahk", "UTF-8")
wrapStart := InStr(fishSrc, "WrapDeg360(deg) {")
readStart := InStr(fishSrc, "ReadRecordBreakerObservation(cache := 0) {")
evalStart := InStr(fishSrc, "EvaluateRecordBreakerCheck(st, obs, now) {")
rbEnd := InStr(fishSrc, "class RecordBreakerController extends FishingController {")
if (!wrapStart || !readStart || !evalStart || !rbEnd) {
    FileAppend("FAIL: could not locate Record Breaker functions in shared/Fish.ahk`n", "*")
    ExitApp(1)
}
rbLogic := SubStr(fishSrc, wrapStart, readStart - wrapStart) . "`n" . SubStr(fishSrc, evalStart, rbEnd - evalStart)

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

global g_FailCount := 0
Assert(cond, msg) {
    global g_FailCount
    if (!cond) {
        g_FailCount++
        FileAppend("FAIL: " msg Chr(10), "*")
    }
}

global g_Seed := 90210
Rand01() {
    global g_Seed
    g_Seed := Mod(g_Seed * 1103515245 + 12345, 2147483648)
    return g_Seed / 2147483648.0
}
RandRange(lo, hi) => lo + (hi - lo) * Rand01()

; 1. Rod name detection
Assert(IsRecordBreakerRodText("Record Breaker"), "Record Breaker exact match")
Assert(IsRecordBreakerRodText("Record Breaker Rod"), "Record Breaker Rod match")
Assert(ExtractPureRodName("Record Breaker") = "Record Breaker", "ExtractPureRodName finds Record Breaker")
Assert(!IsRecordBreakerRodText("Oppressor"), "Oppressor does not match Record Breaker")

; 2. Real capture replay (Reel #1: targetRot = 137.47, 362 deg/s)
st := CreateRecordBreakerState()
realFrames := [
    [3687, 0.000, 6.50], [3781, 0.290, 43.12], [3797, 0.300, 48.15], [3812, 0.300, 54.99],
    [3828, 0.308, 59.66], [3900, 0.280, 84.00], [3960, 0.280, 105.00], [4000, 0.280, 118.00],
    [4030, 0.280, 128.00], [4046, 0.280, 133.20], [4062, 0.280, 138.52], [4078, 0.280, 144.29]
]
fires := []
for _, f in realFrames {
    res := EvaluateRecordBreakerCheck(st, { discVis: true, discSx: f[2], notchRot: f[3], targetRot: 137.47, hasFeedback: false }, f[1])
    if (res.shouldPress)
        fires.Push([f[1], f[3]])
}
Assert(fires.Length = 1, "Real capture fires exactly once on lap 1 (got " fires.Length ")")
Assert(fires.Length = 1 && Abs(WrapDeg180(fires[1][2] - 137.47)) <= 6.5, "Real capture hits dead-center CRIT zone (rot=" (fires.Length ? fires[1][2] : 0) ")")

; 3. Hide disc resets for next check cleanly
resOff := EvaluateRecordBreakerCheck(st, { discVis: false, discSx: 0.0, notchRot: 0.0, targetRot: 0.0, hasFeedback: false }, 4200)
Assert(!resOff.active && !st.firedThisShow, "Disc hide resets firedThisShow cleanly")

; 4. 5,000-trial Monte Carlo simulation across 0..360 wraparound, CW/CCW, pop-in near 0 deg, varying speeds & jitter
simTrials := 5000
critOk := 0, hitOk := 0, missed := 0, doubleFires := 0
Loop simTrials {
    dir := (Mod(A_Index, 5) = 0) ? -1.0 : 1.0 ; 80% CW, 20% CCW
    speed := RandRange(240.0, 500.0) ; deg/s
    targetRot := RandRange(0.0, 360.0)
    startRot := RandRange(0.0, 12.0)
    inputDelayMs := RandRange(6.0, 14.0)

    s := CreateRecordBreakerState()
    t := 0.0, nFires := 0, bestErr := 999.0
    while (t <= 2450.0) {
        dt := RandRange(8.0, 18.0)
        t += dt
        sx := (t < 90.0) ? (0.28 * (t / 90.0)) : 0.28
        rot := WrapDeg360(startRot + dir * (speed / 1000.0) * t)
        res := EvaluateRecordBreakerCheck(s, { discVis: true, discSx: sx, notchRot: rot, targetRot: targetRot, hasFeedback: false }, 10000 + Round(t))
        if (res.shouldPress) {
            nFires++
            ; Evaluate actual angle when input lands in Roblox after inputDelayMs
            landRot := WrapDeg360(rot + dir * (speed / 1000.0) * inputDelayMs)
            angErr := Abs(WrapDeg180(landRot - targetRot))
            if (angErr < bestErr)
                bestErr := angErr
        }
    }
    if (nFires > 1)
        doubleFires++
    if (nFires = 0)
        missed++
    else if (bestErr <= 8.0)
        critOk++
    else if (bestErr <= 18.0)
        hitOk++
    else
        missed++
}

Assert(doubleFires = 0, "Zero double fires across 5000 sims (got " doubleFires ")")
Assert(missed = 0, "Zero misses across 5000 sims (got " missed ")")
Assert(critOk >= 4950, "CRIT precision (<= 8 deg) >= 99% across 5000 sims (got " critOk "/5000, hit=" hitOk ")")

if (g_FailCount > 0) {
    FileAppend("RECORD BREAKER TESTS FAILED: " g_FailCount " (crit=" critOk " hit=" hitOk " miss=" missed " dbl=" doubleFires ")" Chr(10), "*")
    ExitApp(1)
}
FileAppend("Record Breaker sims passed: trials=" simTrials " crit=" critOk "/" simTrials " hit=" hitOk " miss=" missed " dbl=" doubleFires Chr(10), "*")
ExitApp(0)
)' . "`n" . rodLogic . "`n" . rbLogic

tmpPath := A_Temp "\rb_test_" A_TickCount ".ahk"
FileOpen(tmpPath, "w", "UTF-8-RAW").Write(harness)
try {
    code := RunWait('"' A_AhkPath '" /ErrorStdOut "' tmpPath '"')
} finally {
    try FileDelete(tmpPath)
}
if (code != 0)
    ExitApp(code)
FileAppend("Record Breaker replay + 5000 sims passed`n", "*")
ExitApp(0)
