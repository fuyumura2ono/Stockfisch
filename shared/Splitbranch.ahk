; SPDX-License-Identifier: AGPL-3.0-only
#Requires AutoHotkey v2.0

OpenSplitbranch(*) {
    global USERPREFS, APPEARANCE
    static panel := 0
    if (panel) {
        panel.Show()
        return
    }
    pal := GetMaterialPalette(APPEARANCE)
    panel := Gui("+AlwaysOnTop", "StockFisch | Splitbranch Twig")
    panel.BackColor := "0x" pal.bg
    ApplyMaterialWindowChrome(panel, pal)
    panel.SetFont("s10 c" pal.text, "Segoe UI")
    MaterialCard(panel, 12, 10, 406, 214, "Splitbranch Twig", pal)
    toggle := MaterialSwitch(panel, 26, 43, USERPREFS["splitbranch_enabled"], pal.surface, pal)
    panel.AddText("x72 y44 w322 h20 c" pal.text " +Background" pal.surface, "Auto-pick while fishing with Splitbranch Twig")
    panel.AddText("x26 y77 w376 h20 c" pal.text " +Background" pal.surface, "Fish names, highest priority first")
    names := AddMaterialEdit(panel, 26, 99, 376, 28, USERPREFS["splitbranch_fish"], "", pal, pal.surface)
    panel.AddText("x26 y136 w376 h44 c" pal.subText " +Background" pal.surface, "Separate names with commas, e.g. Trout, Seaweed. A blank list or no match picks a random fish.")
    save := button(panel, "Save", 286, 185, {w: 116, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface})
    save.OnEvent("Click", SaveTwig)
    panel.OnEvent("Escape", CloseTwig)
    panel.OnEvent("Close", CloseTwig)
    ApplyMaterialControlThemes(panel, pal)
    panel.Show("w430 h236")

    SaveTwig(*) {
        USERPREFS["splitbranch_enabled"] := toggle.Value
        USERPREFS["splitbranch_fish"] := Trim(names.Value)
        SaveSettingsFile()
        CloseTwig()
    }

    CloseTwig(*) {
        panel.Destroy()
        panel := 0
    }
}

PickSplitbranchFish(wanted, choices) {
    for item in StrSplit(wanted, ",") {
        name := Trim(item)
        for i, option in choices {
            if (name != "" && name = option)
                return i
        }
    }
    return Random(1, choices.Length)
}

HandleSplitbranchChoice() {
    global Macro, ROD, USERPREFS, ROBLOX_INSTANCE, XUSB_LEFT_SHOULDER, XUSB_RIGHT_SHOULDER
    static nextScan := 0, pending := false, lastPanel := 0, selected := 0, retryAt := 0
    if (!Macro.cycleEnabled || !USERPREFS["splitbranch_enabled"] || !InStr(ROD, "Splitbranch Twig"))
        return false
    if (A_TickCount < nextScan)
        return pending
    nextScan := A_TickCount + 120
    pg := FindPlayerGui()
    panel := pg ? FindChildByName(pg, "FishSelection") : 0
    list := panel ? FindChildByName(panel, "List") : 0
    pending := list && IsGuiChainVisible(list)
    if (!pending) {
        lastPanel := 0
        return false
    }

    ; Pause shake input while both cards load. Keep the same pick on retry.
    useViGEm := IsViGEmModeEnabled()
    ReleaseMouse()
    if (panel != lastPanel) {
        lastPanel := panel
        selected := 0
        retryAt := A_TickCount + 350
    }
    if (A_TickCount < retryAt)
        return true
    if (!useViGEm && (CameraDragActive() || !WinActive("ahk_exe " ROBLOX_INSTANCE)))
        return true
    buttons := [], bounds := [], choices := []
    Loop 2 {
        card := FindChildPath(list, [String(A_Index), "Button"])
        label := card ? FindChildPath(card, ["Frame", "_Name"]) : 0
        name := label ? Trim(RegExReplace(ReadGuiText(label), "<[^>]+>")) : ""
        b := card ? ReadGuiBounds(card) : 0
        if (name = "" || !b)
            return true
        buttons.Push(card)
        bounds.Push(b)
        choices.Push(name)
    }
    if (!selected)
        selected := PickSplitbranchFish(USERPREFS["splitbranch_fish"], choices)
    if (useViGEm) {
        otherIdx := (selected = 1) ? 2 : 1
        isLeft := (bounds[selected].x <= bounds[otherIdx].x)
        ViGEmKeepRobloxAwake()
        ViGEmTapButton(isLeft ? XUSB_LEFT_SHOULDER : XUSB_RIGHT_SHOULDER, 55)
        retryAt := A_TickCount + 650
        return true
    }
    point := GuiObjectScreenCentre(buttons[selected])
    if (!point || !Macro.cycleEnabled)
        return true
    prevMode := A_CoordModeMouse
    try {
        CoordMode("Mouse", "Screen")
        MouseMove(Round(point[1]), Round(point[2]), 0)
        Sleep(85)
        if (!Macro.cycleEnabled || CameraDragActive() || !WinActive("ahk_exe " ROBLOX_INSTANCE)
            || !IsGuiChainVisible(buttons[selected]))
            return true
        HoldMouse()
        Sleep(65)
        retryAt := A_TickCount + 650
    } finally {
        ReleaseMouse()
        CoordMode("Mouse", prevMode)
    }
    return true
}
