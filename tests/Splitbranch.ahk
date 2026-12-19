#Requires AutoHotkey v2.0
choices := ["Driftwood", "Seaweed"]
if (PickSplitbranchFish(" seaweed , Driftwood", choices) != 2
    || PickSplitbranchFish("Cod, DRIFTWOOD", choices) != 1)
    throw Error("Splitbranch priority or case matching failed")
for wanted in ["", "wood, Cod"] {
    seen := Map()
    Loop 128
        seen[PickSplitbranchFish(wanted, choices)] := true
    if (seen.Count != 2 || !seen.Has(1) || !seen.Has(2))
        throw Error("Random fallback failed")
}
FileAppend("Splitbranch checks passed", "*")
ExitApp()
#Include %A_ScriptDir%\..
#Include Main.ahk
