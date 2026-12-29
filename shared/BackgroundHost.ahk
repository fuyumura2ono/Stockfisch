; SPDX-License-Identifier: AGPL-3.0-only
; Background Mode host & elevated admin helper for StockFisch.
; Adapted from Windows Child Session concepts in Benz-Fisch-Macro / MMacro (GPL-3.0).
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon

global BG_OUR_KEY := "HKLM\SOFTWARE\StockFisch\BackgroundMode"
global BG_HELLO_KEY := "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\PasswordLess\Device"
global BG_HELLO_VAL := "DevicePasswordLessBuildVersion"
global BG_TSC_KEY := "HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server"
global BG_SVC_KEY := "HKLM\SYSTEM\CurrentControlSet\Services\TermService"
global BG_CLIENT_KEY := "HKCU\Software\Microsoft\Terminal Server Client"
global BG_CLIENT_VAL := "RemoteDesktop_SuppressWhenMinimized"
global BG_BACKUP_KEY := "HKCU\Software\StockFisch\BackgroundMode"
global BG_RUN_KEY := "HKCU\Software\Microsoft\Windows\CurrentVersion\Run"
global BG_RUN_VAL := "StockFischBgLaunch"
global BG_LAUNCH_FLAG := EnvGet("APPDATA") "\OpenMacro\XTernal\bg_autolaunch.txt"
global BG_FISCH_URI := "roblox://placeId=16732694052"

if (A_Args.Length < 1)
    ExitApp(2)

mode := A_Args[1]
if (mode = "--admin") {
    verb := (A_Args.Length >= 2) ? A_Args[2] : ""
    ExitApp(RunBgAdmin(verb))
} else if (mode = "--viewer") {
    w := (A_Args.Length >= 2 && IsInteger(A_Args[2])) ? Integer(A_Args[2]) : 1280
    h := (A_Args.Length >= 3 && IsInteger(A_Args[3])) ? Integer(A_Args[3]) : 720
    autoLaunch := (A_Args.Length >= 4 && IsInteger(A_Args[4])) ? Integer(A_Args[4]) : 0
    RunBgViewer(w, h, autoLaunch)
    return
} else if (mode = "--child-boot") {
    RunChildBoot()
    ExitApp(0)
}
ExitApp(2)

RegReadSafe(key, val) {
    try return RegRead(key, val)
    catch
        return ""
}

KeepOriginalDword(name, val) {
    global BG_OUR_KEY
    if (RegReadSafe(BG_OUR_KEY, name) = "")
        RegWrite(Integer(val), "REG_DWORD", BG_OUR_KEY, name)
}

RunSc(args) {
    return RunWait(A_ComSpec ' /c sc.exe ' args, , "Hide")
}

RunBgAdmin(verb) {
    global BG_OUR_KEY, BG_HELLO_KEY, BG_HELLO_VAL, BG_TSC_KEY, BG_SVC_KEY
    if (verb != "enable" && verb != "disable" && verb != "rdp")
        return 2
    try {
        if (verb = "enable") {
            hello := RegReadSafe(BG_HELLO_KEY, BG_HELLO_VAL)
            if (hello = 2) {
                KeepOriginalDword("HelloOnly", 2)
                RegWrite(0, "REG_DWORD", BG_HELLO_KEY, BG_HELLO_VAL)
            }
            svcStart := RegReadSafe(BG_SVC_KEY, "Start")
            if (svcStart = 4) {
                KeepOriginalDword("ServiceStart", 4)
                RunSc("config TermService start= demand")
            }
            RunSc("start TermService")
            enabled := 0
            DllCall("wtsapi32\WTSIsChildSessionsEnabled", "Int*", &enabled)
            if (!enabled) {
                KeepOriginalDword("ChildSessions", 0)
                if !DllCall("wtsapi32\WTSEnableChildSessions", "Int", 1, "Int")
                    return 1
            }
            return 0
        }
        if (verb = "rdp") {
            deny := RegReadSafe(BG_TSC_KEY, "fDenyTSConnections")
            if (deny = 1) {
                KeepOriginalDword("RdpOff", 1)
                RegWrite(0, "REG_DWORD", BG_TSC_KEY, "fDenyTSConnections")
            }
            return 0
        }
        ; disable (Reset): restore every remembered value.
        child := RegReadSafe(BG_OUR_KEY, "ChildSessions")
        if (child != "")
            DllCall("wtsapi32\WTSEnableChildSessions", "Int", child ? 1 : 0, "Int")
        rdp := RegReadSafe(BG_OUR_KEY, "RdpOff")
        if (rdp != "")
            RegWrite(Integer(rdp), "REG_DWORD", BG_TSC_KEY, "fDenyTSConnections")
        hello := RegReadSafe(BG_OUR_KEY, "HelloOnly")
        if (hello != "")
            RegWrite(Integer(hello), "REG_DWORD", BG_HELLO_KEY, BG_HELLO_VAL)
        svc := RegReadSafe(BG_OUR_KEY, "ServiceStart")
        if (svc = 4)
            RunSc("config TermService start= disabled")
        try RegDeleteKey(BG_OUR_KEY)
        return 0
    } catch {
        return 1
    }
}

HoldMinimizedDrawing() {
    global BG_CLIENT_KEY, BG_CLIENT_VAL, BG_BACKUP_KEY
    try {
        if (RegReadSafe(BG_BACKUP_KEY, "SuppressBackup") = "") {
            was := RegReadSafe(BG_CLIENT_KEY, BG_CLIENT_VAL)
            RegWrite(was = "" ? "NONE" : String(was), "REG_SZ", BG_BACKUP_KEY, "SuppressBackup")
        }
        RegWrite(2, "REG_DWORD", BG_CLIENT_KEY, BG_CLIENT_VAL)
    }
}

BgHostGetChildSessionId() {
    sid := 0
    try {
        if DllCall("wtsapi32\WTSGetChildSessionId", "UInt*", &sid, "Int")
            return sid
    }
    return 0
}

IsInsideChildOrRemoteSession() {
    try {
        if DllCall("user32\GetSystemMetrics", "Int", 0x1000, "Int")
            return true
    }
    curSid := 0
    pid := DllCall("kernel32\GetCurrentProcessId", "UInt")
    if DllCall("kernel32\ProcessIdToSessionId", "UInt", pid, "UInt*", &curSid, "Int") {
        consoleSid := DllCall("kernel32\WTSGetActiveConsoleSessionId", "UInt")
        if (consoleSid != 0xFFFFFFFF && curSid != consoleSid)
            return true
    }
    return false
}

ArmChildAutoLaunch() {
    global BG_RUN_KEY, BG_RUN_VAL
    try RegWrite('"' A_AhkPath '" "' A_ScriptFullPath '" --child-boot', "REG_SZ", BG_RUN_KEY, BG_RUN_VAL)
}

DisarmChildAutoLaunch() {
    global BG_RUN_KEY, BG_RUN_VAL, BG_LAUNCH_FLAG
    try RegDelete(BG_RUN_KEY, BG_RUN_VAL)
    try FileDelete(BG_LAUNCH_FLAG)
}

RunChildBoot() {
    global BG_RUN_KEY, BG_RUN_VAL, BG_LAUNCH_FLAG, BG_FISCH_URI
    try RegDelete(BG_RUN_KEY, BG_RUN_VAL)
    if (!IsInsideChildOrRemoteSession()) {
        try FileDelete(BG_LAUNCH_FLAG)
        return
    }
    if (!FileExist(BG_LAUNCH_FLAG))
        return
    raw := ""
    try raw := FileRead(BG_LAUNCH_FLAG, "UTF-8")
    try FileDelete(BG_LAUNCH_FLAG)
    lines := StrSplit(StrReplace(raw, "`r"), "`n")
    stamp := (lines.Length >= 1) ? Trim(lines[1]) : ""
    mainAhk := (lines.Length >= 2) ? Trim(lines[2]) : ""
    targetUrl := (lines.Length >= 3) ? Trim(lines[3]) : ""

    if (stamp != "" && RegExMatch(stamp, "^\d{14}$")) {
        ageSec := DateDiff(A_NowUTC, stamp, "Seconds")
        if (ageSec < -60 || ageSec > 600)
            return
    }

    Sleep(1800)
    if (mainAhk != "" && FileExist(mainAhk)) {
        try Run('"' A_AhkPath '" "' mainAhk '"')
    }
    Sleep(800)
    launchUrl := (targetUrl != "" && RegExMatch(targetUrl, "i)^(https://|roblox://)")) ? targetUrl : BG_FISCH_URI
    try Run(launchUrl)
}

SetRdpExtendedProp(rdpCom, propName, boolVal) {
    ext := ComObjQuery(rdpCom, "{302D8188-0052-4807-806A-362B628F9AC5}")
    var := Buffer(24, 0)
    NumPut("UShort", 11, var, 0) ; VT_BOOL
    NumPut("Short", boolVal ? -1 : 0, var, 8) ; VARIANT_TRUE / VARIANT_FALSE
    bstr := DllCall("oleaut32\SysAllocString", "WStr", propName, "Ptr")
    try {
        return ComCall(3, ext, "Ptr", bstr, "Ptr", var.Ptr, "Int")
    } finally {
        if (bstr)
            DllCall("oleaut32\SysFreeString", "Ptr", bstr)
    }
}

RunBgViewer(w, h, autoLaunch := 0) {
    HoldMinimizedDrawing()
    w := Max(640, Min(4096, w))
    h := Max(360, Min(2160, h))
    armedLaunch := false
    if (autoLaunch && !BgHostGetChildSessionId()) {
        ArmChildAutoLaunch()
        armedLaunch := true
    }

    g := Gui("+Resize +MinSize640x360", "StockFisch | Background Desktop (" w "x" h ")")
    g.BackColor := "0x0F1115"
    g.MarginX := 0
    g.MarginY := 0

    ; Fit nicely inside the primary monitor work area while keeping desktop aspect.
    MonitorGetWorkArea(, &wl, &wt, &wr, &wb)
    maxW := Max(640, (wr - wl) - 80)
    maxH := Max(360, (wb - wt) - 80)
    scale := Min(1.0, maxW / w, maxH / h)
    winW := Round(w * scale)
    winH := Round(h * scale)

    ax := ""
    for progId in ["MsTscAx.MsTscAx.10", "MsTscAx.MsTscAx.9", "MsTscAx.MsTscAx.8", "MsTscAx.MsTscAx"] {
        try {
            ax := g.AddActiveX("x0 y0 w" winW " h" winH, progId)
            break
        }
    }
    if (!ax) {
        if (armedLaunch)
            DisarmChildAutoLaunch()
        MsgBox("Windows Remote Desktop ActiveX control (MsTscAx) could not be loaded on this PC.", "StockFisch Background Mode")
        ExitApp(1)
    }

    rdp := ax.Value
    try {
        SetRdpExtendedProp(rdp, "ConnectToChildSession", true)
        rdp.Server := "localhost"
        rdp.DesktopWidth := w
        rdp.DesktopHeight := h
        try {
            adv := rdp.AdvancedSettings9
            adv.EnableCredSspSupport := true
            adv.SmartSizing := true
            try adv.RedirectClipboard := false
            try adv.RedirectDrives := false
            try adv.RedirectPrinters := false
        }
        try rdp.SecuredSettings3.KeyboardHookMode := 0
        try SetRdpExtendedProp(rdp, "AllowRelativeMouseMode", true)
    } catch as err {
        if (armedLaunch)
            DisarmChildAutoLaunch()
        MsgBox("Failed to configure Child Session RDP: " err.Message, "StockFisch Background Mode")
        ExitApp(1)
    }

    onResize(guiObj, minMax, nw, nh) {
        if (minMax = -1)
            return
        try ax.Move(0, 0, nw, nh)
    }
    onClose(*) {
        if (armedLaunch)
            DisarmChildAutoLaunch()
        try {
            if (rdp.Connected)
                rdp.Disconnect()
        }
        ExitApp(0)
    }
    g.OnEvent("Size", onResize)
    g.OnEvent("Close", onClose)
    g.Show("w" winW " h" winH)

    try {
        rdp.Connect()
    } catch as err {
        if (armedLaunch)
            DisarmChildAutoLaunch()
        MsgBox("Could not connect to Child Session: " err.Message "`n`nMake sure you clicked 'Enable' (and 'Allow RDP' if needed) first.", "StockFisch Background Mode")
        ExitApp(1)
    }
}
