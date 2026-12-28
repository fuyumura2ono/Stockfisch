#Requires AutoHotkey v2.0
#Warn All, Off
OnError((err, mode) => (FileAppend(err.Message "`n", "*"), ExitApp(1)))

source := FileRead(A_ScriptDir "\..\shared\BlackFairy.ahk", "UTF-8")
header := SubStr(source, 1, InStr(source, "StartBlackFairyMacro() {") - 1)
logicStart := InStr(source, "ClearBlackFairyIndicatorHistory() {")
logicEnd := InStr(source, "IsBlackFairyBarInWhirlpool() {")
logic := StrReplace(SubStr(source, logicStart, logicEnd - logicStart), "A_TickCount", "tick")

replay := header . '
(
global OFFSETS := Map("Children", 8), hits := 0, tick := 0, x := 0, blocked := false
for direction in [1, -1] {
    for blocked in [false, true] {
        ClearBlackFairyIndicatorHistory()
        hits := 0
        for sample in [[7609, 0.458], [7625, 0.468], [7640, 0.477], [7656, 0.489], [7672, 0.500]] {
            tick := sample[1]
            x := (direction = 1) ? sample[2] : (1 - sample[2])
            ProcessBlackFairySkillcheck(100)
            if (hits)
                break
        }
        if (blocked ? hits : (!hits || tick < 7656 || tick > 7672))
            ExitApp(1)
    }
}
ExitApp(0)
ReadPointer(addr) => 200
ReadParent(addr) => 100
ReadChildren(addr) => [1, 2, 3]
ReadInstanceName(addr) => (addr = 2) ? "PC_Shift" : "Indicator"
ReadGuiObjectVisible(addr) => true
ReadFramePosition(addr) => {X: (addr = 1) ? x : ((addr = 2) ? 0.5 : 0.468)}
IsReasonableGuiScale(value) => true
IsBlackFairyBarInWhirlpool() => blocked
SendBlackFairyShift() {
    global hits
    hits += 1
}
)' . logic

tmpPath := A_Temp "\bf_replay_" A_TickCount ".ahk"
FileOpen(tmpPath, "w", "UTF-8-RAW").Write(replay)
try {
    code := RunWait('"' A_AhkPath '" /ErrorStdOut "' tmpPath '"')
} finally {
    try FileDelete(tmpPath)
}
if (code != 0)
    ExitApp(code)
FileAppend("Black Fairy replay passed`n", "*")
ExitApp(0)
