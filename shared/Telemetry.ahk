; ============================================================================
;  StockFisch — Anonymous Usage Telemetry (Opt-Out)
;  SPDX-License-Identifier: AGPL-3.0-only
;
;  Sends ONLY a locally generated random 32-hex install ID and app version
;  every 5 minutes to count Total Unique Users, Active Today, and Online Now
;  for GitHub README badges. Never sends IP, Roblox username, HWID, or configs.
;  Open-source server code: telemetry-worker/src/index.js
; ============================================================================
#Requires AutoHotkey v2.0

global TELEMETRY_HEARTBEAT_MS := 300000

IsTelemetryEnabled() {
    global USERPREFS
    if (!IsSet(USERPREFS) || !(USERPREFS is Map))
        return true
    return USERPREFS.Has("telemetry_enabled") ? (USERPREFS["telemetry_enabled"] ? true : false) : true
}

GenerateAnonymousInstallId() {
    buf := Buffer(16, 0)
    ok := false
    try {
        ; BCRYPT_USE_SYSTEM_PREFERRED_RNG = 0x2
        if (DllCall("bcrypt\BCryptGenRandom", "Ptr", 0, "Ptr", buf.Ptr, "UInt", 16, "UInt", 2, "Int") = 0)
            ok := true
    }
    if (!ok) {
        try {
            if (DllCall("ole32\CoCreateGuid", "Ptr", buf.Ptr, "Int") = 0)
                ok := true
        }
    }
    hex := ""
    if (ok) {
        Loop 16
            hex .= Format("{:02x}", NumGet(buf, A_Index - 1, "UChar"))
    } else {
        Loop 32
            hex .= SubStr("0123456789abcdef", Random(1, 16), 1)
    }
    return hex
}

GetOrCreateTelemetryId() {
    global USERPREFS, SETTINGS
    id := (USERPREFS.Has("telemetry_id") && IsSet(USERPREFS)) ? Trim(USERPREFS["telemetry_id"]) : ""
    if (RegExMatch(id, "^[0-9a-f]{32}$"))
        return id

    id := GenerateAnonymousInstallId()
    USERPREFS["telemetry_id"] := id
    SETTINGS["user"]["telemetry_id"] := id
    try SaveSettingsFile()
    return id
}

SetTelemetryEnabled(val) {
    global USERPREFS, SETTINGS
    v := val ? 1 : 0
    USERPREFS["telemetry_enabled"] := v
    SETTINGS["user"]["telemetry_enabled"] := v
    SaveSettingsFile()
    if (v)
        StartTelemetry(true)
    else
        StopTelemetry()
}

StartTelemetry(immediate := false) {
    global TELEMETRY_ENDPOINT, TELEMETRY_HEARTBEAT_MS
    StopTelemetry()
    if (TELEMETRY_ENDPOINT = "" || !IsTelemetryEnabled())
        return
    SetTimer(SendTelemetryPing, immediate ? -250 : -3000)
    SetTimer(TelemetryHeartbeatTick, TELEMETRY_HEARTBEAT_MS)
}

StopTelemetry() {
    SetTimer(SendTelemetryPing, 0)
    SetTimer(TelemetryHeartbeatTick, 0)
}

TelemetryHeartbeatTick() {
    if (!IsTelemetryEnabled()) {
        StopTelemetry()
        return
    }
    SendTelemetryPing()
}

SendTelemetryPing() {
    global TELEMETRY_ENDPOINT, FULL_VER
    if (TELEMETRY_ENDPOINT = "" || !IsTelemetryEnabled())
        return

    try {
        id := GetOrCreateTelemetryId()
        ver := RegExReplace(FULL_VER, '[^a-zA-Z0-9._-]', "")
        payload := '{"id":"' id '","v":"' ver '"}'

        wr := ComObject("WinHttp.WinHttpRequest.5.1")
        wr.SetTimeouts(2500, 2500, 4000, 4000)
        wr.Open("POST", TELEMETRY_ENDPOINT, true)
        wr.SetRequestHeader("Content-Type", "application/json")
        wr.Send(payload)
        SetTimer(PollTelemetryPing.Bind(wr, A_TickCount), -200)
    } catch {
        ; Never disturb the user or macro on network failure.
    }
}

PollTelemetryPing(wr, started) {
    try {
        if (wr.WaitForResponse(0))
            return
        if (A_TickCount - started >= 10000)
            wr.Abort()
        else
            SetTimer(PollTelemetryPing.Bind(wr, started), -200)
    }
}
