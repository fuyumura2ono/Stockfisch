#Requires AutoHotkey v2.0
#Warn All, Off
OnError((err, mode) => (FileAppend(err.Message "`n", "*"), ExitApp(1)))

fishSrc := FileRead(A_ScriptDir "\..\shared\Fish.ahk", "UTF-8")
stateStart := InStr(fishSrc, "CreateDredState() {")
readStart := InStr(fishSrc, "ReadDredGlitchedFishPos(ctx, cache := 0) {")
evalStart := InStr(fishSrc, "EvaluateDredTarget(st, f1, f2, barX, barW) {")
dredEnd := InStr(fishSrc, "class DredController extends FishingController {")
if (!stateStart || !readStart || !evalStart || !dredEnd) {
    FileAppend("FAIL: could not locate D.R.E.D. functions in shared/Fish.ahk`n", "*")
    ExitApp(1)
}
dredLogic := SubStr(fishSrc, stateStart, readStart - stateStart) . "`n" . SubStr(fishSrc, evalStart, dredEnd - evalStart)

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

global g_Seed := 424242
Rand01() {
    global g_Seed
    g_Seed := Mod(g_Seed * 1103515245 + 12345, 2147483648)
    return g_Seed / 2147483648.0
}
RandRange(lo, hi) => lo + (hi - lo) * Rand01()

; 1. Rod name detection (including enchanted prefixes!)
Assert(IsDredRodText("D.R.E.D."), "D.R.E.D. exact match")
Assert(IsDredRodText("Scavenger Tryhard D.R.E.D."), "Enchanted D.R.E.D. match")
Assert(ExtractPureRodName("Scavenger Tryhard D.R.E.D.") = "D.R.E.D.", "ExtractPureRodName finds D.R.E.D.")
Assert(!IsDredRodText("Oppressor"), "Oppressor does not match D.R.E.D.")

; 2. Real capture replay (f1=0.398, f2=0.631, barW=0.42 -> midpoint 0.5145 covers both!)
st := CreateDredState()
r := EvaluateDredTarget(st, 0.398, 0.631, 0.500, 0.420)
Assert(r.mode = "DRED_BOTH", "Fits both fish in DRED_BOTH mode")
Assert(Abs(r.pos - 0.5145) < 0.001, "Centers at midpoint 0.5145 (got " r.pos ")")
Assert(Abs(r.pos - 0.398) < 0.21 && Abs(r.pos - 0.631) < 0.21, "Midpoint covers both fish")

; 3. Wide split (barW=0.22, f1=0.18, f2=0.82 -> cannot fit both, stays on closer fish without parking in empty gap)
st2 := CreateDredState()
r2 := EvaluateDredTarget(st2, 0.18, 0.82, 0.25, 0.22)
Assert(r2.mode = "DRED_SOLO", "Splits into DRED_SOLO when sep > barW")
Assert(Abs(r2.pos - 0.18) <= 0.11, "Chosen fish f1 stays inside bar (pos=" r2.pos ")")
Assert(r2.pos > 0.18, "Biases slightly toward f2 to recapture faster")

; 4. Hysteresis prevents ping-ponging when bar is midway between split fish
r2b := EvaluateDredTarget(st2, 0.18, 0.82, 0.52, 0.22)
Assert(st2.soloFish = 1, "Hysteresis keeps fish 1 when distances are within 0.06")
r2c := EvaluateDredTarget(st2, 0.18, 0.82, 0.65, 0.22)
Assert(st2.soloFish = 2 && Abs(r2c.pos - 0.82) <= 0.11, "Switches cleanly to fish 2 when clearly closer")

; 5. 5,000-trial randomized dual-fish simulation
simTrials := 5000
bothPossible := 0, bothCovered := 0, soloCases := 0, soloCovered := 0, outOfBounds := 0
Loop simTrials {
    barW := RandRange(0.14, 0.46)
    halfW := barW * 0.5
    f1 := RandRange(0.03, 0.97)
    f2 := RandRange(0.03, 0.97)
    barX := RandRange(halfW, 1.0 - halfW)
    s := CreateDredState()
    res := EvaluateDredTarget(s, f1, f2, barX, barW)
    if (res.pos < halfW - 0.0001 || res.pos > 1.0 - halfW + 0.0001)
        outOfBounds++
    sep := Abs(f1 - f2)
    ; Check whether both fit within a clamped bar
    maxReachLeft := Max(halfW, Min(1.0 - halfW, (f1 + f2) * 0.5))
    physBoth := (Abs(maxReachLeft - f1) <= halfW - 0.02 && Abs(maxReachLeft - f2) <= halfW - 0.02)
    if (physBoth) {
        bothPossible++
        if (Abs(res.pos - f1) <= halfW && Abs(res.pos - f2) <= halfW)
            bothCovered++
    } else {
        soloCases++
        if (Abs(res.pos - f1) <= halfW || Abs(res.pos - f2) <= halfW)
            soloCovered++
    }
}

Assert(outOfBounds = 0, "Zero out-of-bounds targets across 5000 sims")
Assert(bothCovered = bothPossible, "100% dual-fish coverage whenever physically feasible (" bothCovered "/" bothPossible ")")
Assert(soloCovered = soloCases, "100% single-fish coverage when split too wide (" soloCovered "/" soloCases ")")

if (g_FailCount > 0) {
    FileAppend("DRED TESTS FAILED: " g_FailCount Chr(10), "*")
    ExitApp(1)
}
FileAppend("D.R.E.D. sims passed: trials=" simTrials " dual=" bothCovered "/" bothPossible " solo=" soloCovered "/" soloCases Chr(10), "*")
ExitApp(0)
)' . "`n" . rodLogic . "`n" . dredLogic

tmpPath := A_Temp "\dred_test_" A_TickCount ".ahk"
FileOpen(tmpPath, "w", "UTF-8-RAW").Write(harness)
try {
    code := RunWait('"' A_AhkPath '" /ErrorStdOut "' tmpPath '"')
} finally {
    try FileDelete(tmpPath)
}
if (code != 0)
    ExitApp(code)
FileAppend("D.R.E.D. replay + 5000 sims passed`n", "*")
ExitApp(0)
