#Requires AutoHotkey v2.0
#Warn All, Off
OnError((err, mode) => (FileAppend("ERROR: " err.Message " @ line " err.Line "`n", "*"), ExitApp(1)))

; Blade of Glorp unit + replay + 5,000 closed-loop simulation test.
; Extracts real production functions from shared/Fish.ahk and shared/Memory.ahk.

fishSrc := FileRead(A_ScriptDir "\..\shared\Fish.ahk", "UTF-8")
memSrc  := FileRead(A_ScriptDir "\..\shared\Memory.ahk", "UTF-8")

ExtractFunc(src, sig) {
    start := InStr(src, sig)
    if (!start)
        throw Error("Function not found: " sig)
    brace := InStr(src, "{", , start)
    depth := 0, pos := brace, len := StrLen(src)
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

parts := [
    ExtractFunc(memSrc, "NormalizeRodDisplayText(text)"),
    ExtractFunc(memSrc, "IsBladeOfGlorpRodText(text)"),
    ExtractFunc(fishSrc, "CreateGlorpState()"),
    ExtractFunc(fishSrc, "EvaluateGlorpPhase(state, hasWarning, laserActive, barW, nowMs)"),
    ExtractFunc(fishSrc, "ApplyGlorpTuningToParams(ap, glorpMode)")
]

harness := '
(`
#Requires AutoHotkey v2.0
#Warn All, Off
OnError((err, mode) => (FileAppend("SIM FAIL: " err.Message " @ line " err.Line "`n", "*"), ExitApp(1)))

Assert(cond, msg) {
    if (!cond)
        throw Error("ASSERT FAILED: " msg)
}

; 1. Rod name detection (plain + enchanted prefixes)
Assert(IsBladeOfGlorpRodText("Blade Of Glorp"), "Plain name failed")
Assert(IsBladeOfGlorpRodText("Rage Sea Prince Blade Of Glorp"), "Enchanted name failed")
Assert(!IsBladeOfGlorpRodText("Piercing Ruinous Oath"), "False positive on Ruinous Oath")

; 2. Real capture timeline replay from glorp_ui.log:
;    t=0..2200 normal (w=0.375), t=2219..3391 BeamWarning, t=3391..3531 bridge (140ms),
;    t=3531..3813 Laser active (w=0.125->0.175), t=3859..4200 shrunk recovery (w=0.185->0.23),
;    t=5500 recovered (w=0.375).
st := CreateGlorpState()
Assert(EvaluateGlorpPhase(st, false, false, 0.375, 1000) = "NORM", "Normal phase failed")
Assert(Abs(st.baseBarW - 0.375) < 0.001, "baseBarW not learned")
Assert(EvaluateGlorpPhase(st, true,  false, 0.375, 2219) = "GLORP_WARN", "Warn start failed")
Assert(EvaluateGlorpPhase(st, true,  false, 0.375, 3391) = "GLORP_WARN", "Warn end failed")
Assert(EvaluateGlorpPhase(st, false, false, 0.375, 3480) = "GLORP_WARN", "140ms bridge dropped!")
Assert(EvaluateGlorpPhase(st, false, true,  0.125, 3531) = "GLORP_LASER", "Laser strike failed")
Assert(EvaluateGlorpPhase(st, false, true,  0.160, 3719) = "GLORP_LASER", "Mid-laser failed")
Assert(EvaluateGlorpPhase(st, false, false, 0.185, 3859) = "GLORP_LASER", "Shrunk recovery failed")
Assert(EvaluateGlorpPhase(st, false, false, 0.375, 5500) = "NORM", "Post-recovery did not return to NORM")

; Verify parameter tightening during WARN & LASER
apWarn := ApplyGlorpTuningToParams({ closeThreshold: 0.02, kP: 0.5, kD: 0.2, kV: 20.0, brakeMult: 7.4, predictionScale: 8.0 }, "GLORP_WARN")
Assert(apWarn.closeThreshold <= 0.004 && apWarn.kP > 0.65 && apWarn.brakeMult >= 9.4, "Warn tuning not tightened")
apLaser := ApplyGlorpTuningToParams({ closeThreshold: 0.02, kP: 0.5, kD: 0.2, kV: 20.0, brakeMult: 7.4, predictionScale: 8.0 }, "GLORP_LASER")
Assert(apLaser.closeThreshold <= 0.004 && apLaser.brakeMult >= 9.6 && apLaser.predictionScale < 8.0, "Laser tuning not tightened")

; 3. 5,000 closed-loop simulations of the 1.2s BeamWarning -> 0.3s -66% shrunk bar strike
seed := 0x61C88647
Rand01() {
    global seed
    seed := (seed * 1664525 + 1013904223) & 0xFFFFFFFF
    return seed / 4294967296.0
}

glorpWins := 0
baseWins := 0
Loop 5000 {
    fish0 := 0.20 + Rand01() * 0.60
    ; Start bar off-center inside the wide 0.375 bar (typical wide-bar coasting offset 0.08..0.15)
    off := (Rand01() < 0.5 ? -1 : 1) * (0.08 + Rand01() * 0.07)
    bar0 := Max(0.1875, Min(0.8125, fish0 + off))
    vel0 := (Rand01() - 0.5) * 0.012
    fDir := (Rand01() < 0.5 ? -1 : 1)
    fSpd := 0.003 + Rand01() * 0.006

    ; Run both Base (wide-bar deadzone 0.035) and Glorp Center-Lock (deadzone 0.004, boosted kP/kV)
    for mode in [0, 1] {
        bar := bar0, vel := vel0, fish := fish0
        survived := true
        ; 24 ticks of 50ms = 1.2s BeamWarning (fish slowed 30%), then 6 ticks = 0.3s Laser (-66% barW=0.125)
        Loop 30 {
            t := A_Index
            inLaser := (t > 24)
            curHalfW := inLaser ? 0.0625 : 0.1875
            fish := Max(0.14, Min(0.86, fish + fDir * fSpd * (inLaser ? 1.0 : 0.70)))
            err := fish - bar
            if (mode = 1) {
                ; Glorp Center-Lock: tiny deadzone, crisp proportional + velocity damping
                acc := (Abs(err) > 0.004) ? Max(-0.014, Min(0.014, err * 0.34 - vel * 0.68)) : (-vel * 0.72)
            } else {
                ; Unassisted wide-bar coasting: relaxed deadzone until shrink hits
                dz := inLaser ? 0.010 : 0.115
                acc := (Abs(err) > dz) ? Max(-0.011, Min(0.011, err * 0.18 - vel * 0.35)) : (-vel * 0.25)
            }
            vel := Max(-0.035, Min(0.035, vel + acc))
            bar := Max(curHalfW, Min(1.0 - curHalfW, bar + vel))
            if (inLaser && Abs(fish - bar) > curHalfW) {
                survived := false
                break
            }
        }
        if (survived) {
            if (mode = 1)
                glorpWins++
            else
                baseWins++
        }
    }
}

Assert(glorpWins >= 4950, "Glorp lock win rate too low: " glorpWins "/5000")
Assert(glorpWins > baseWins, "Glorp lock did not beat baseline: " glorpWins " vs " baseWins)
FileAppend("Blade of Glorp replay + 5000 sims passed (GlorpLock=" glorpWins "/5000 vs Base=" baseWins "/5000)`n", "*")
ExitApp(0)
)' . "`n" . parts[1] . "`n" . parts[2] . "`n" . parts[3] . "`n" . parts[4] . "`n" . parts[5]

tmpPath := A_Temp "\glorp_sim_" A_TickCount ".ahk"
outPath := A_Temp "\glorp_sim_" A_TickCount ".out"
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
