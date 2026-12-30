; ============================================================================
;  StockFisch — ViGEmBus Virtual Xbox 360 Controller Background Mode
;  SPDX-License-Identifier: AGPL-3.0-only
;
;  Pure AutoHotkey v2 kernel IOCTL client for Nefarius ViGEmBus (MIT protocol
;  definitions from https://github.com/nefarius/ViGEmClient). Zero extra DLLs.
;  Lets Roblox Fisch receive cast/shake/reel/lane inputs via a virtual Xbox 360
;  gamepad while Chrome/Discord covers Roblox (works on Windows Home & Pro;
;  do not minimize Roblox).
; ============================================================================
#Requires AutoHotkey v2.0

global VIGEM_BUS_GUID := "{96E42B22-F5E9-42F8-B043-ED0F932F014F}"
global VIGEM_COMMON_VERSION := 0x0001
global VIGEM_INSTALLER_URL := "https://github.com/nefarius/ViGEmBus/releases/download/v1.22.0/ViGEmBus_1.22.0_x64_x86_arm64.exe"

; CTL_CODE(FILE_DEVICE_BUS_EXTENDER=0x2A, 0x801+idx, METHOD_BUFFERED=0, FILE_WRITE_DATA=2)
global IOCTL_VIGEM_PLUGIN_TARGET     := 0x002AA004
global IOCTL_VIGEM_UNPLUG_TARGET     := 0x002AA008
global IOCTL_VIGEM_CHECK_VERSION     := 0x002AA00C
global IOCTL_VIGEM_WAIT_DEVICE_READY := 0x002AA010
global IOCTL_XUSB_SUBMIT_REPORT      := 0x002AA808

global XUSB_DPAD_UP        := 0x0001
global XUSB_DPAD_DOWN      := 0x0002
global XUSB_DPAD_LEFT      := 0x0004
global XUSB_DPAD_RIGHT     := 0x0008
global XUSB_START          := 0x0010
global XUSB_BACK           := 0x0020
global XUSB_LEFT_SHOULDER  := 0x0100
global XUSB_RIGHT_SHOULDER := 0x0200
global XUSB_A              := 0x1000
global XUSB_B              := 0x2000
global XUSB_X              := 0x4000
global XUSB_Y              := 0x8000

global g_ViGEm := {
    hBus: 0,
    serial: 0,
    connected: false,
    buttons: 0,
    leftTrigger: 0,
    rightTrigger: 0,
    shakeNavSentForCast: 0,
    lastWakeAt: 0,
    wasFocused: true,
    tapTimers: Map()
}

IsViGEmModeEnabled() {
    global USERPREFS
    return USERPREFS.Has("vigem_bg_mode") && USERPREFS["vigem_bg_mode"] ? true : false
}

SetViGEmModeEnabled(val) {
    global USERPREFS, SETTINGS, g_BgModeSwitch
    v := val ? 1 : 0
    USERPREFS["vigem_bg_mode"] := v
    SETTINGS["user"]["vigem_bg_mode"] := v
    SaveSettingsFile()
    if (IsSet(g_BgModeSwitch) && g_BgModeSwitch)
        try g_BgModeSwitch.Value := v
    if (!v)
        ViGEmDisconnect()
}

; Locates the ViGEmBus device interface path via SetupAPI (instant driver check).
ViGEmFindBusPath() {
    global VIGEM_BUS_GUID
    guid := Buffer(16, 0)
    if (DllCall("ole32\CLSIDFromString", "WStr", VIGEM_BUS_GUID, "Ptr", guid.Ptr, "Int") != 0)
        return ""

    ; DIGCF_PRESENT (0x2) | DIGCF_DEVICEINTERFACE (0x10)
    hDevInfo := DllCall("setupapi\SetupDiGetClassDevsW", "Ptr", guid.Ptr, "Ptr", 0, "Ptr", 0, "UInt", 0x12, "Ptr")
    if (!hDevInfo || hDevInfo = -1)
        return ""

    devPath := ""
    try {
        ; SP_DEVICE_INTERFACE_DATA: cbSize = 32 on x64, 28 on x86
        ifData := Buffer(A_PtrSize = 8 ? 32 : 28, 0)
        NumPut("UInt", ifData.Size, ifData, 0)

        idx := 0
        while DllCall("setupapi\SetupDiEnumDeviceInterfaces", "Ptr", hDevInfo, "Ptr", 0, "Ptr", guid.Ptr, "UInt", idx, "Ptr", ifData.Ptr, "Int") {
            reqSize := 0
            DllCall("setupapi\SetupDiGetDeviceInterfaceDetailW", "Ptr", hDevInfo, "Ptr", ifData.Ptr, "Ptr", 0, "UInt", 0, "UInt*", &reqSize, "Ptr", 0)
            if (reqSize > 8) {
                detail := Buffer(reqSize, 0)
                ; SP_DEVICE_INTERFACE_DETAIL_DATA_W: cbSize = 8 on x64, 6 on x86
                NumPut("UInt", A_PtrSize = 8 ? 8 : 6, detail, 0)
                if DllCall("setupapi\SetupDiGetDeviceInterfaceDetailW", "Ptr", hDevInfo, "Ptr", ifData.Ptr, "Ptr", detail.Ptr, "UInt", reqSize, "UInt*", &reqSize, "Ptr", 0, "Int") {
                    devPath := StrGet(detail.Ptr + 4, "UTF-16")
                    if (devPath != "")
                        break
                }
            }
            idx += 1
        }
    } finally {
        DllCall("setupapi\SetupDiDestroyDeviceInfoList", "Ptr", hDevInfo)
    }
    return devPath
}

IsViGEmDriverInstalled() {
    return ViGEmFindBusPath() != ""
}

ViGEmIoctl(hBus, code, inBuf, outBuf := 0, timeoutMs := 3000) {
    if (!hBus || hBus = -1)
        return false
    ol := Buffer(A_PtrSize = 8 ? 32 : 20, 0)
    hEvt := DllCall("kernel32\CreateEventW", "Ptr", 0, "Int", 1, "Int", 0, "Ptr", 0, "Ptr")
    if (!hEvt)
        return false
    NumPut("Ptr", hEvt, ol, A_PtrSize = 8 ? 24 : 16)
    bytes := 0
    ok := false
    try {
        inPtr := inBuf ? inBuf.Ptr : 0
        inSz := inBuf ? inBuf.Size : 0
        outPtr := outBuf ? outBuf.Ptr : 0
        outSz := outBuf ? outBuf.Size : 0
        res := DllCall("kernel32\DeviceIoControl", "Ptr", hBus, "UInt", code,
            "Ptr", inPtr, "UInt", inSz, "Ptr", outPtr, "UInt", outSz,
            "UInt*", &bytes, "Ptr", ol.Ptr, "Int")
        if (res) {
            ok := true
        } else if (A_LastError = 997) { ; ERROR_IO_PENDING
            w := DllCall("kernel32\WaitForSingleObject", "Ptr", hEvt, "UInt", timeoutMs, "UInt")
            if (w = 0)
                ok := DllCall("kernel32\GetOverlappedResult", "Ptr", hBus, "Ptr", ol.Ptr, "UInt*", &bytes, "Int", 0, "Int") ? true : false
            else
                DllCall("kernel32\CancelIoEx", "Ptr", hBus, "Ptr", ol.Ptr)
        }
    } finally {
        DllCall("kernel32\CloseHandle", "Ptr", hEvt)
    }
    return ok
}

ViGEmEnsureConnected() {
    global g_ViGEm, VIGEM_COMMON_VERSION
    global IOCTL_VIGEM_CHECK_VERSION, IOCTL_VIGEM_PLUGIN_TARGET, IOCTL_VIGEM_WAIT_DEVICE_READY

    if (g_ViGEm.connected && g_ViGEm.hBus && g_ViGEm.hBus != -1)
        return true

    ViGEmDisconnect()

    devPath := ViGEmFindBusPath()
    if (devPath = "")
        return false

    ; GENERIC_READ|GENERIC_WRITE (0xC0000000), FILE_SHARE_READ|WRITE (3), OPEN_EXISTING (3),
    ; FILE_ATTRIBUTE_NORMAL (0x80) | FILE_FLAG_NO_BUFFERING (0x20000000) | FILE_FLAG_WRITE_THROUGH (0x80000000) | FILE_FLAG_OVERLAPPED (0x40000000)
    hBus := DllCall("kernel32\CreateFileW", "WStr", devPath, "UInt", 0xC0000000, "UInt", 3,
        "Ptr", 0, "UInt", 3, "UInt", 0xE0000080, "Ptr", 0, "Ptr")
    if (!hBus || hBus = -1)
        return false

    chk := Buffer(8, 0)
    NumPut("UInt", 8, chk, 0)
    NumPut("UInt", VIGEM_COMMON_VERSION, chk, 4)
    if (!ViGEmIoctl(hBus, IOCTL_VIGEM_CHECK_VERSION, chk, 0, 2000)) {
        DllCall("kernel32\CloseHandle", "Ptr", hBus)
        return false
    }

    pluggedSerial := 0
    Loop 4 {
        sn := A_Index
        plug := Buffer(16, 0)
        NumPut("UInt", 16, plug, 0)       ; Size
        NumPut("UInt", sn, plug, 4)       ; SerialNo
        NumPut("UInt", 0, plug, 8)        ; TargetType = Xbox360Wired (0)
        NumPut("UShort", 0x045E, plug, 12) ; VendorId (Microsoft)
        NumPut("UShort", 0x028E, plug, 14) ; ProductId (Xbox 360 Controller)
        if (ViGEmIoctl(hBus, IOCTL_VIGEM_PLUGIN_TARGET, plug, 0, 3000)) {
            pluggedSerial := sn
            break
        }
    }

    if (!pluggedSerial) {
        DllCall("kernel32\CloseHandle", "Ptr", hBus)
        return false
    }

    waitBuf := Buffer(8, 0)
    NumPut("UInt", 8, waitBuf, 0)
    NumPut("UInt", pluggedSerial, waitBuf, 4)
    ; Ignore failure on pre-1.17 drivers that do not implement WAIT_DEVICE_READY.
    ViGEmIoctl(hBus, IOCTL_VIGEM_WAIT_DEVICE_READY, waitBuf, 0, 3000)

    g_ViGEm.hBus := hBus
    g_ViGEm.serial := pluggedSerial
    g_ViGEm.connected := true
    g_ViGEm.buttons := 0
    g_ViGEm.leftTrigger := 0
    g_ViGEm.rightTrigger := 0
    Sleep(150)
    ViGEmSubmitReport()
    return true
}

ViGEmSubmitReport() {
    global g_ViGEm, IOCTL_XUSB_SUBMIT_REPORT
    if (!g_ViGEm.connected || !g_ViGEm.hBus || g_ViGEm.hBus = -1)
        return false

    rep := Buffer(20, 0)
    NumPut("UInt", 20, rep, 0)
    NumPut("UInt", g_ViGEm.serial, rep, 4)
    NumPut("UShort", g_ViGEm.buttons & 0xFFFF, rep, 8)
    NumPut("UChar", g_ViGEm.leftTrigger & 0xFF, rep, 10)
    NumPut("UChar", g_ViGEm.rightTrigger & 0xFF, rep, 11)
    return ViGEmIoctl(g_ViGEm.hBus, IOCTL_XUSB_SUBMIT_REPORT, rep, 0, 1000)
}

ViGEmSetRightTrigger(down) {
    global g_ViGEm
    if (!g_ViGEm.connected && !ViGEmEnsureConnected())
        return false
    g_ViGEm.rightTrigger := down ? 255 : 0
    return ViGEmSubmitReport()
}

; Fisch's reel minigame listens for ButtonA (XUSB_A) while Roblox Tool.Activate uses RT.
; Hold both A + RT during reeling so any rod/minigame registers, while CASTING uses RT only
; (so the avatar never jumps on A before the cast starts).
ViGEmSetReelHold(down) {
    global g_ViGEm, XUSB_A
    if (!g_ViGEm.connected && !ViGEmEnsureConnected())
        return false
    g_ViGEm.rightTrigger := down ? 255 : 0
    if (down)
        g_ViGEm.buttons := g_ViGEm.buttons | XUSB_A
    else
        g_ViGEm.buttons := g_ViGEm.buttons & ~XUSB_A
    return ViGEmSubmitReport()
}

ViGEmSetLeftTrigger(down) {
    global g_ViGEm
    if (!g_ViGEm.connected && !ViGEmEnsureConnected())
        return false
    g_ViGEm.leftTrigger := down ? 255 : 0
    return ViGEmSubmitReport()
}

ViGEmSetButton(mask, down) {
    global g_ViGEm
    if (!g_ViGEm.connected && !ViGEmEnsureConnected())
        return false
    if (down)
        g_ViGEm.buttons := g_ViGEm.buttons | mask
    else
        g_ViGEm.buttons := g_ViGEm.buttons & ~mask
    return ViGEmSubmitReport()
}

ViGEmTapButton(mask, holdMs := 30) {
    global g_ViGEm
    if (!ViGEmSetButton(mask, true))
        return false
    if (g_ViGEm.tapTimers.Has(mask)) {
        try SetTimer(g_ViGEm.tapTimers[mask], 0)
    }
    fn := _ViGEmReleaseTappedButton.Bind(mask)
    g_ViGEm.tapTimers[mask] := fn
    SetTimer(fn, -Max(15, holdMs))
    return true
}

_ViGEmReleaseTappedButton(mask) {
    global g_ViGEm
    if (g_ViGEm.tapTimers.Has(mask))
        g_ViGEm.tapTimers.Delete(mask)
    if (g_ViGEm.connected)
        ViGEmSetButton(mask, false)
}

ViGEmTapShake() {
    global g_ViGEm, XUSB_A
    ; Do NOT toggle XUSB_BACK here (Back enables Roblox's virtual gamepad cursor which swallows reel input).
    ; Never re-trigger while a previous tap hold is still active (would suppress the release edge).
    if (g_ViGEm.tapTimers.Has(XUSB_A))
        return true
    ViGEmKeepRobloxAwake()
    return ViGEmTapButton(XUSB_A, 40)
}

; Equips the fishing rod via Xbox LB/RB hotbar bumpers without touching the real keyboard.
; Stops immediately on Slot 1 / empty hands so it NEVER wraps around into Magic Mirror / Whistles.
ViGEmEnsureRodEquipped() {
    global XUSB_LEFT_SHOULDER, XUSB_RIGHT_SHOULDER
    if (IsRodEquipped())
        return true
    if (!ViGEmEnsureConnected())
        return false
    ViGEmKeepRobloxAwake()

    ; If hands are empty, one RB press equips Slot 1 (rod) directly.
    if (!IsAnythingEquipped()) {
        ViGEmSetButton(XUSB_RIGHT_SHOULDER, true)
        Sleep(45)
        ViGEmSetButton(XUSB_RIGHT_SHOULDER, false)
        Sleep(200)
        return IsRodEquipped()
    }

    ; Holding another item: compute exact steps left to Slot 1 (never wrap past Slot 1).
    curName := GetEquippedToolName()
    curSlot := GetHotbarItemSlotKey(curName)
    steps := (curSlot != "" && IsNumber(curSlot) && Integer(curSlot) >= 2 && Integer(curSlot) <= 9)
        ? (Integer(curSlot) - 1)
        : 1

    Loop steps {
        ViGEmKeepRobloxAwake()
        ViGEmSetButton(XUSB_LEFT_SHOULDER, true)
        Sleep(40)
        ViGEmSetButton(XUSB_LEFT_SHOULDER, false)
        Sleep(180)
        if (IsRodEquipped())
            return true
        ; Stepped off Slot 1 into empty hands -> one RB lands right back on Slot 1.
        if (!IsAnythingEquipped()) {
            ViGEmSetButton(XUSB_RIGHT_SHOULDER, true)
            Sleep(45)
            ViGEmSetButton(XUSB_RIGHT_SHOULDER, false)
            Sleep(200)
            return IsRodEquipped()
        }
    }
    return IsRodEquipped()
}

; When the user Alt+Tabs away from Roblox (covering it without minimizing), Windows sends
; WM_ACTIVATE(WA_INACTIVE)/WM_KILLFOCUS and Roblox pauses XInput polling. Posting activation
; messages to Roblox's queue re-arms its internal windowFocused flag without stealing real
; OS foreground focus, mouse, or keyboard from Chrome/Discord.
ViGEmKeepRobloxAwake() {
    global g_ViGEm, ROBLOX_INSTANCE
    hwnd := WinExist("ahk_exe " ROBLOX_INSTANCE)
    if (!hwnd)
        return false
    if (DllCall("user32\IsIconic", "Ptr", hwnd, "Int"))
        return false

    isFg := (DllCall("user32\GetForegroundWindow", "Ptr") = hwnd)
    if (isFg) {
        g_ViGEm.wasFocused := true
        return true
    }

    now := A_TickCount
    lostJustNow := g_ViGEm.wasFocused
    g_ViGEm.wasFocused := false
    if (!lostJustNow && (now - g_ViGEm.lastWakeAt) < 250)
        return true

    g_ViGEm.lastWakeAt := now
    ; WM_ACTIVATEAPP (0x1C, TRUE), WM_ACTIVATE (0x06, WA_ACTIVE=1), WM_SETFOCUS (0x07)
    try DllCall("user32\PostMessageW", "Ptr", hwnd, "UInt", 0x001C, "UPtr", 1, "Ptr", 0)
    try DllCall("user32\PostMessageW", "Ptr", hwnd, "UInt", 0x0006, "UPtr", 1, "Ptr", 0)
    try DllCall("user32\PostMessageW", "Ptr", hwnd, "UInt", 0x0007, "UPtr", 0, "Ptr", 0)
    return true
}

ViGEmLaneButtonMask(key) {
    global XUSB_DPAD_LEFT, XUSB_DPAD_DOWN, XUSB_DPAD_UP, XUSB_DPAD_RIGHT
    switch StrLower(key) {
        case "a": return XUSB_DPAD_LEFT
        case "s": return XUSB_DPAD_DOWN
        case "d": return XUSB_DPAD_UP
        case "f": return XUSB_DPAD_RIGHT
    }
    return 0
}

ViGEmReleaseAll() {
    global g_ViGEm
    for _, fn in g_ViGEm.tapTimers
        try SetTimer(fn, 0)
    g_ViGEm.tapTimers := Map()
    g_ViGEm.buttons := 0
    g_ViGEm.leftTrigger := 0
    g_ViGEm.rightTrigger := 0
    if (g_ViGEm.connected)
        ViGEmSubmitReport()
}

ViGEmDisconnect() {
    global g_ViGEm, IOCTL_VIGEM_UNPLUG_TARGET
    ViGEmReleaseAll()
    if (g_ViGEm.hBus && g_ViGEm.hBus != -1) {
        if (g_ViGEm.serial) {
            unplug := Buffer(8, 0)
            NumPut("UInt", 8, unplug, 0)
            NumPut("UInt", g_ViGEm.serial, unplug, 4)
            try ViGEmIoctl(g_ViGEm.hBus, IOCTL_VIGEM_UNPLUG_TARGET, unplug, 0, 1500)
        }
        try DllCall("kernel32\CloseHandle", "Ptr", g_ViGEm.hBus)
    }
    g_ViGEm.hBus := 0
    g_ViGEm.serial := 0
    g_ViGEm.connected := false
}

InstallViGEmBusDriver() {
    global VIGEM_INSTALLER_URL
    ans := MsgBox("Download and install the official signed Nefarius ViGEmBus v1.22.0 virtual Xbox 360 controller driver from GitHub?`n`nWindows will ask for Administrator permission (takes ~5 seconds, no reboot needed).", "Install ViGEmBus Driver", "YesNo Icon? 0x40000")
    if (ans != "Yes")
        return false

    instPath := A_Temp "\ViGEmBus_1.22.0_Setup.exe"
    try FileDelete(instPath)
    try {
        Download(VIGEM_INSTALLER_URL, instPath)
    } catch as err {
        MsgBox("Download failed: " err.Message "`n`nYou can install ViGEmBus manually from:`nhttps://github.com/nefarius/ViGEmBus/releases", "ViGEmBus Download Error", "Iconx 0x40000")
        return false
    }
    if (!FileExist(instPath)) {
        MsgBox("Installer file missing after download.", "ViGEmBus Download Error", "Iconx 0x40000")
        return false
    }
    try {
        RunWait('"' instPath '"')
    } catch as err {
        MsgBox("Installer cancelled or failed: " err.Message, "ViGEmBus Install", "Icon! 0x40000")
    } finally {
        try FileDelete(instPath)
    }
    ; Bootstrapper spawns an elevated MSI that may finish a few seconds after RunWait returns.
    deadline := A_TickCount + 12000
    while (A_TickCount < deadline) {
        if (IsViGEmDriverInstalled())
            return true
        Sleep(500)
    }
    return IsViGEmDriverInstalled()
}

TestViGEmController() {
    global g_ViGEm, XUSB_A
    if (!IsViGEmDriverInstalled()) {
        MsgBox("ViGEmBus driver is not installed yet. Click 'Install Driver' first.", "Virtual Controller Test", "Icon! 0x40000")
        return false
    }
    if (!ViGEmEnsureConnected()) {
        MsgBox("ViGEmBus driver found, but failed to plug in virtual Xbox 360 controller.", "Virtual Controller Test", "Iconx 0x40000")
        return false
    }
    sn := g_ViGEm.serial
    ViGEmSetButton(XUSB_A, true)
    Sleep(80)
    ViGEmSetButton(XUSB_A, false)
    if (!IsViGEmModeEnabled())
        ViGEmDisconnect()
    MsgBox("Virtual Xbox 360 controller connected cleanly (Slot #" sn ")!`n`nCover Roblox with Chrome/Discord (do NOT minimize Roblox) and press F1 to fish in the background.", "Virtual Controller Ready", "Iconi 0x40000")
    return true
}
