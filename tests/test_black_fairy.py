"""Replay Black Fairy indicator samples without Roblox or keyboard input."""
from pathlib import Path
import subprocess
import tempfile

source = (Path(__file__).resolve().parents[1] / "shared/BlackFairy.ahk").read_text(encoding="utf8")
logic = source[source.index("ClearBlackFairyIndicatorHistory() {"):source.index("IsBlackFairyBarInWhirlpool() {")]
script = source[:source.index("StartBlackFairyMacro() {")] + """
global OFFSETS := Map("Children", 8), hits := 0, tick := 0, x := 0, blocked := false
for direction in [1,-1] {
    for blocked in [false,true] {
        ClearBlackFairyIndicatorHistory()
        hits := 0
        for sample in [[7609,0.458],[7625,0.468],[7640,0.477],[7656,0.489],[7672,0.500]] {
            tick := sample[1]
            x := direction = 1 ? sample[2] : 1-sample[2]
            ProcessBlackFairySkillcheck(100)
            if hits
                break
        }
        if (blocked ? hits : (!hits || tick < 7656 || tick > 7672))
            ExitApp(1)
    }
}
ExitApp(0)
ReadPointer(addr) => 200
ReadParent(addr) => 100
ReadChildren(addr) => [1,2,3]
ReadInstanceName(addr) => addr = 2 ? "PC_Shift" : "Indicator"
ReadGuiObjectVisible(addr) => true
ReadFramePosition(addr) => {X: addr = 1 ? x : (addr = 2 ? 0.5 : 0.468)}
IsReasonableGuiScale(value) => true
IsBlackFairyBarInWhirlpool() => blocked
SendBlackFairyShift() {
    global hits
    hits += 1
}
""" + logic.replace("A_TickCount", "tick")

with tempfile.TemporaryDirectory() as folder:
    path = Path(folder) / "replay.ahk"
    path.write_text(script, encoding="utf8")
    subprocess.run([r"C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe", "/ErrorStdOut", path], check=True, timeout=5)
print("Black Fairy replay passed")
