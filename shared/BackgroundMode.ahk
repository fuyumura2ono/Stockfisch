; SPDX-License-Identifier: AGPL-3.0-only
; Background Mode panel & Windows Child Session controls for StockFisch.
; Adapted from Windows Child Session concepts in Benz-Fisch-Macro / MMacro (GPL-3.0).
#Requires AutoHotkey v2.0

global BgModePanel := 0

BgIsChildSessionsEnabled() {
    enabled := 0
    try {
        if DllCall("wtsapi32\WTSIsChildSessionsEnabled", "Int*", &enabled, "Int")
            return enabled ? true : false
    }
    return false
}

BgGetChildSessionId() {
    sid := 0
    try {
        if DllCall("wtsapi32\WTSGetChildSessionId", "UInt*", &sid, "Int")
            return sid
    }
    return 0
}

BgIsTermServiceRunning() {
    try {
        svc := ComObjGet("winmgmts:\\.\root\cimv2").Get("Win32_Service.Name='TermService'")
        return (svc.State = "Running")
    }
    return false
}

BgIsRdpAllowed() {
    try return (RegRead("HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server", "fDenyTSConnections") = 0)
    catch
        return false
}

BgHasChangesToReset() {
    try {
        RegRead("HKLM\SOFTWARE\StockFisch\BackgroundMode", "ChildSessions")
        return true
    }
    try {
        RegRead("HKLM\SOFTWARE\StockFisch\BackgroundMode", "RdpOff")
        return true
    }
    try {
        RegRead("HKLM\SOFTWARE\StockFisch\BackgroundMode", "HelloOnly")
        return true
    }
    try {
        RegRead("HKLM\SOFTWARE\StockFisch\BackgroundMode", "ServiceStart")
        return true
    }
    return false
}

BgGetWindowsEdition() {
    try return RegRead("HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion", "ProductName")
    catch
        return "Windows"
}

BgRunElevatedAdmin(verb) {
    host := A_ScriptDir "\shared\BackgroundHost.ahk"
    if !FileExist(host) {
        MsgBox("Missing helper: " host, "Background Mode")
        return false
    }
    try {
        code := RunWait('*RunAs "' A_AhkPath '" "' host '" --admin ' verb)
        return (code = 0)
    } catch {
        return false
    }
}

BgRestoreMinimizedDrawing() {
    clientKey := "HKCU\Software\Microsoft\Terminal Server Client"
    clientVal := "RemoteDesktop_SuppressWhenMinimized"
    backupKey := "HKCU\Software\StockFisch\BackgroundMode"
    try {
        was := RegRead(backupKey, "SuppressBackup")
        if (was = "NONE") {
            try RegDelete(clientKey, clientVal)
        } else if IsInteger(was) {
            RegWrite(Integer(was), "REG_DWORD", clientKey, clientVal)
        }
        try RegDeleteKey(backupKey)
    }
}

BgSignOutChildSession() {
    sid := BgGetChildSessionId()
    if (!sid)
        return false
    try return DllCall("wtsapi32\WTSLogoffSession", "Ptr", 0, "UInt", sid, "Int", 1, "Int") ? true : false
    catch
        return false
}

OpenBackgroundMode(*) {
    global BgModePanel, APPEARANCE
    if BgModePanel {
        try BgModePanel.win.Show()
        return
    }

    pal := GetMaterialPalette(APPEARANCE)
    g := Gui("+AlwaysOnTop", "StockFisch | Background Mode")
    g.BackColor := "0x" pal.bg
    ApplyMaterialWindowChrome(g, pal)
    g.SetFont("s9 c" pal.text, "Segoe UI")

    MaterialCard(g, 12, 10, 416, 134, "Windows Child Session Status", pal, -1, -1, true)
    edTxt := g.AddText("x26 y40 w388 h18 c" pal.subText " +Background" pal.surface, "")
    csTxt := g.AddText("x26 y60 w388 h18 c" pal.text " +Background" pal.surface, "")
    svcTxt := g.AddText("x26 y80 w388 h18 c" pal.text " +Background" pal.surface, "")
    sidTxt := g.AddText("x26 y100 w388 h18 c" pal.accent " +Background" pal.surface, "")
    sidTxt.SetFont("s9 bold")
    g.AddText("x26 y120 w388 h16 c" pal.subText " +Background" pal.surface, "Requires Windows Pro or Enterprise. Does nothing unless enabled.").SetFont("s8")

    MaterialCard(g, 12, 152, 416, 86, "1. Windows Setup (Admin UAC)", pal)
    enBtn := button(g, "Enable", 26, 182, {w: 118, h: 26, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    rdpBtn := button(g, "Allow RDP", 156, 182, {w: 118, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    rstBtn := button(g, "Reset", 286, 182, {w: 128, h: 26, variant: "outlined", bg: pal.surface, textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    g.AddText("x26 y214 w388 h16 c" pal.subText " +Background" pal.surface, "Enable once. Click Allow RDP only if connect fails. Reset restores all.").SetFont("s8")

    MaterialCard(g, 12, 246, 416, 136, "2. Background Desktop", pal)
    g.AddText("x26 y278 w90 h18 c" pal.subText " +Background" pal.surface, "Resolution")
    resDdl := g.AddDDL("x120 y274 w136 h120", ["1280x720", "1600x900", "1920x1080"])
    resDdl.Choose(1)
    openBtn := button(g, "Open Desktop", 268, 273, {w: 146, h: 26, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})

    signOutBtn := button(g, "Sign Out Session", 26, 308, {w: 184, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    refreshBtn := button(g, "Refresh Status", 222, 308, {w: 192, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    g.AddText("x26 y342 w388 h34 c" pal.subText " +Background" pal.surface, "Open Roblox + StockFisch inside the background window and press F1 there. Your real mouse and keyboard stay completely free.").SetFont("s8")

    refreshStatus(*) {
        ed := BgGetWindowsEdition()
        csOn := BgIsChildSessionsEnabled()
        svcOn := BgIsTermServiceRunning()
        rdpOn := BgIsRdpAllowed()
        sid := BgGetChildSessionId()
        edTxt.Value := "OS: " ed
        csTxt.Value := "Child Sessions: " (csOn ? "Enabled" : "Disabled") "   |   Local RDP: " (rdpOn ? "Allowed" : "Off")
        svcTxt.Value := "TermService: " (svcOn ? "Running" : "Stopped") "   |   Modified: " (BgHasChangesToReset() ? "Yes" : "No")
        sidTxt.Value := sid ? ("Active Background Session: #" sid) : "Active Background Session: None"
    }

    onEnable(*) {
        ans := MsgBox("This will ask for Administrator permission to enable Windows Child Sessions and start TermService.`n`nOriginal settings are saved so Reset restores them cleanly. Continue?", "StockFisch Background Mode", "YesNo Icon?")
        if (ans != "Yes")
            return
        if !BgRunElevatedAdmin("enable")
            MsgBox("Enable cancelled or failed. Make sure you are on Windows Pro or Enterprise.", "Background Mode")
        refreshStatus()
    }

    onRdp(*) {
        ans := MsgBox("Allow local Remote Desktop connections (fDenyTSConnections = 0)? Firewall rules are not touched, and Reset restores it.", "StockFisch Background Mode", "YesNo Icon?")
        if (ans != "Yes")
            return
        BgRunElevatedAdmin("rdp")
        refreshStatus()
    }

    onReset(*) {
        BgSignOutChildSession()
        BgRestoreMinimizedDrawing()
        BgRunElevatedAdmin("disable")
        refreshStatus()
        MsgBox("Windows settings restored.", "Background Mode")
    }

    onOpenDesktop(*) {
        if (!BgIsChildSessionsEnabled() || !BgIsTermServiceRunning()) {
            MsgBox("Click 'Enable' first to turn on Windows Child Sessions.", "Background Mode")
            return
        }
        parts := StrSplit(resDdl.Text, "x")
        w := Integer(parts[1]), h := Integer(parts[2])
        host := A_ScriptDir "\shared\BackgroundHost.ahk"
        try Run('"' A_AhkPath '" "' host '" --viewer ' w ' ' h)
        catch as err
            MsgBox("Failed to launch viewer: " err.Message, "Background Mode")
        SetTimer(refreshStatus, -2500)
    }

    onSignOut(*) {
        if (!BgGetChildSessionId()) {
            MsgBox("No active background session.", "Background Mode")
            return
        }
        BgSignOutChildSession()
        Sleep(500)
        refreshStatus()
    }

    onClose(*) {
        BgModePanel := 0
        g.Destroy()
    }

    enBtn.OnEvent("Click", onEnable)
    rdpBtn.OnEvent("Click", onRdp)
    rstBtn.OnEvent("Click", onReset)
    openBtn.OnEvent("Click", onOpenDesktop)
    signOutBtn.OnEvent("Click", onSignOut)
    refreshBtn.OnEvent("Click", refreshStatus)
    g.OnEvent("Close", onClose)
    g.OnEvent("Escape", onClose)

    BgModePanel := {win: g}
    ApplyMaterialControlThemes(g, pal)
    refreshStatus()
    g.Show("w440 h394")
}
