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

BgGetNativeMonitorRes() {
    pw := 0, ph := 0
    try {
        dm := Buffer(220, 0)
        NumPut("UShort", 220, dm, 68)
        if DllCall("user32\EnumDisplaySettingsW", "Ptr", 0, "Int", -1, "Ptr", dm.Ptr, "Int") {
            pw := NumGet(dm, 172, "UInt")
            ph := NumGet(dm, 176, "UInt")
        }
    }
    if (pw < 640 || ph < 360) {
        MonitorGet(MonitorGetPrimary(), &ml, &mt, &mr, &mb)
        pw := mr - ml
        ph := mb - mt
    }
    return { w: Max(640, Min(4096, pw)), h: Max(360, Min(2160, ph)) }
}

GetBgPref(key, defVal) {
    global USERPREFS
    if (IsSet(USERPREFS) && IsObject(USERPREFS) && USERPREFS.Has(key))
        return USERPREFS[key]
    return defVal
}

SetBgPref(key, val, save := true) {
    global USERPREFS, SETTINGS
    USERPREFS[key] := val
    SETTINGS["user"][key] := val
    if (save)
        SaveSettingsFile()
}

BgWriteAutoLaunchFlag(serverUrl := "") {
    global APPDATA_DIR
    EnsureAppDataDirs()
    flagPath := APPDATA_DIR "\bg_autolaunch.txt"
    cleanUrl := Trim(serverUrl)
    if (cleanUrl != "" && !RegExMatch(cleanUrl, "i)^(https://|roblox://)"))
        cleanUrl := ""
    try FileDelete(flagPath)
    FileAppend(A_NowUTC "`n" A_ScriptDir "\Main.ahk`n" cleanUrl "`n", flagPath, "UTF-8-RAW")
}

BgClearAutoLaunchState() {
    global APPDATA_DIR
    try RegDelete("HKCU\Software\Microsoft\Windows\CurrentVersion\Run", "StockFischBgLaunch")
    try FileDelete(APPDATA_DIR "\bg_autolaunch.txt")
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
    bgFocusSink := InstallSafeFocusGuard(g)
    g.SetFont("s9 c" pal.text, "Segoe UI")

    MaterialCard(g, 12, 10, 416, 138, "Virtual Controller Mode (ViGEmBus)", pal, -1, -1, true)
    vigemSw := MaterialSwitch(g, 26, 38, IsViGEmModeEnabled() ? 1 : 0, pal.surface, pal)
    g.AddText("x68 y39 w196 h18 +0x80 c" pal.text " +Background" pal.surface, "Virtual Xbox Controller").SetFont("s9 bold")
    vigemDrvTxt := g.AddText("x268 y40 w146 h18 Right +0x80 c" pal.accent " +Background" pal.surface, "")
    vigemDrvTxt.SetFont("s8 bold")
    vigemInstBtn := button(g, "Install Driver", 26, 66, {w: 184, h: 26, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    vigemTestBtn := button(g, "Test Controller", 222, 66, {w: 192, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    g.AddText("x26 y98 w388 h42 +0x80 c" pal.subText " +Background" pal.surface, "Works on Win Home & Pro. Cover Roblox with Chrome/Discord (do NOT minimize) and press F1. Mouse-only rods (Stellarwave/Bellona) need Roblox in front.").SetFont("s8")

    yOff := 146
    MaterialCard(g, 12, 10 + yOff, 416, 142, "Windows Child Session Status (Pro / Enterprise)", pal)
    edTxt := g.AddText("x26 y" (40 + yOff) " w388 h18 +0x80 c" pal.subText " +Background" pal.surface, "")
    csTxt := g.AddText("x26 y" (60 + yOff) " w388 h18 +0x80 c" pal.text " +Background" pal.surface, "")
    svcTxt := g.AddText("x26 y" (80 + yOff) " w388 h18 +0x80 c" pal.text " +Background" pal.surface, "")
    sidTxt := g.AddText("x26 y" (100 + yOff) " w388 h18 +0x80 c" pal.accent " +Background" pal.surface, "")
    sidTxt.SetFont("s9 bold")
    g.AddText("x26 y" (120 + yOff) " w388 h26 +0x80 c" pal.subText " +Background" pal.surface, "Full hidden desktop (works for mouse rods & !rod). Requires Win Pro/Enterprise.").SetFont("s8")

    yOff2 := yOff + 8
    MaterialCard(g, 12, 152 + yOff2, 416, 86, "1. Windows Setup (Admin UAC)", pal)
    enBtn := button(g, "Enable", 26, 182 + yOff2, {w: 118, h: 26, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    rdpBtn := button(g, "Allow RDP", 156, 182 + yOff2, {w: 118, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    rstBtn := button(g, "Reset", 286, 182 + yOff2, {w: 128, h: 26, variant: "outlined", bg: pal.surface, textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    g.AddText("x26 y" (214 + yOff2) " w388 h16 +0x80 c" pal.subText " +Background" pal.surface, "Enable once. Click Allow RDP only if connect fails. Reset restores all.").SetFont("s8")

    MaterialCard(g, 12, 246 + yOff2, 416, 200, "2. Background Desktop", pal)
    nat := BgGetNativeMonitorRes()
    nativeLabel := "Match Monitor (" nat.w "x" nat.h ")"
    resChoices := [nativeLabel, "1920x1080", "1600x900", "1280x720"]
    g.AddText("x26 y" (278 + yOff2) " w74 h18 c" pal.subText " +Background" pal.surface, "Resolution")
    resDdl := g.AddDDL("x102 y" (274 + yOff2) " w174 h140", resChoices)
    savedRes := GetBgPref("bg_resolution_choice", "Match Monitor")
    if (savedRes = "Match Monitor" || savedRes = "")
        resDdl.Choose(1)
    else {
        try ControlChooseString(savedRes, resDdl)
        catch
            resDdl.Choose(1)
    }
    openBtn := button(g, "Open Desktop", 286, 273 + yOff2, {w: 128, h: 26, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})

    autoLaunchSw := MaterialSwitch(g, 26, 309 + yOff2, GetBgPref("bg_auto_launch", 1), pal.surface, pal)
    g.AddText("x68 y" (310 + yOff2) " w346 h18 +0x80 c" pal.text " +Background" pal.surface, "Auto-Launch StockFisch + Fisch on sign-in").SetFont("s9")

    g.AddText("x26 y" (338 + yOff2) " w84 h18 c" pal.subText " +Background" pal.surface, "Server URL").SetFont("s9")
    serverUrlEdit := AddMaterialEdit(g, 112, 335 + yOff2, 302, 21, GetBgPref("bg_server_url", ""), "", pal, pal.surface)

    signOutBtn := button(g, "Sign Out Session", 26, 366 + yOff2, {w: 184, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    refreshBtn := button(g, "Refresh Status", 222, 366 + yOff2, {w: 192, h: 26, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    g.AddText("x26 y" (399 + yOff2) " w388 h40 +0x80 c" pal.subText " +Background" pal.surface, "Leave Server URL blank to join Fisch directly, or paste a private server link. Auto-Launch runs once right after child session sign-in.").SetFont("s8")

    saveBgPrefs(*) {
        resVal := InStr(resDdl.Text, "Match Monitor") ? "Match Monitor" : resDdl.Text
        SetBgPref("bg_resolution_choice", resVal, false)
        SetBgPref("bg_auto_launch", autoLaunchSw.Value ? 1 : 0, false)
        SetBgPref("bg_server_url", Trim(serverUrlEdit.Value), false)
        SaveSettingsFile()
    }
    resDdl.OnEvent("Change", saveBgPrefs)
    autoLaunchSw.OnEvent("Click", saveBgPrefs)
    serverUrlEdit.OnEvent("LoseFocus", saveBgPrefs)

    refreshStatus(*) {
        drvOk := IsViGEmDriverInstalled()
        vigemDrvTxt.Value := drvOk ? "Driver: Installed" : "Driver: Missing"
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

    onViGEmToggle(ctrl, *) {
        wantOn := ctrl.Value ? 1 : 0
        if (wantOn && IsNoMemoryModeEnabled()) {
            ctrl.Value := 0
            MsgBox("Virtual Controller Background Mode reads Roblox memory while Chrome covers Roblox.`n`nTurn OFF No-Mem first.", "Virtual Controller Mode", "Iconi 0x40000")
            return
        }
        if (wantOn && !IsViGEmDriverInstalled()) {
            if (!InstallViGEmBusDriver()) {
                ctrl.Value := 0
                refreshStatus()
                return
            }
        }
        SetViGEmModeEnabled(wantOn)
        refreshStatus()
    }

    onViGEmInstall(*) {
        InstallViGEmBusDriver()
        refreshStatus()
    }

    onViGEmTest(*) {
        TestViGEmController()
        refreshStatus()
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
        BgClearAutoLaunchState()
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
        saveBgPrefs()
        if InStr(resDdl.Text, "Match Monitor") {
            liveNat := BgGetNativeMonitorRes()
            w := liveNat.w, h := liveNat.h
        } else {
            parts := StrSplit(resDdl.Text, "x")
            w := Integer(parts[1]), h := Integer(parts[2])
        }
        autoOn := autoLaunchSw.Value ? 1 : 0
        if (autoOn)
            BgWriteAutoLaunchFlag(Trim(serverUrlEdit.Value))
        else
            BgClearAutoLaunchState()
        host := A_ScriptDir "\shared\BackgroundHost.ahk"
        try Run('"' A_AhkPath '" "' host '" --viewer ' w ' ' h ' ' autoOn)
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

    vigemSw.OnEvent("Click", onViGEmToggle)
    vigemInstBtn.OnEvent("Click", onViGEmInstall)
    vigemTestBtn.OnEvent("Click", onViGEmTest)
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
    g.Show("w440 h612")
    ClearGuiInputFocus(g, bgFocusSink, true)
}
