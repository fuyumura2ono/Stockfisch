; SPDX-License-Identifier: AGPL-3.0-only
; Two-way Discord Bot remote control for StockFisch.
; Polls a single private Discord channel via Discord REST API v10 (async WinHTTP)
; and executes commands only from the configured Discord User ID.
#Requires AutoHotkey v2.0

global g_DiscordRemote := {
    panel: 0,
    statusCtrl: 0,
    inFlight: false,
    lastMessageId: "",
    initialized: false,
    backoffUntil: 0,
    statusText: "Disabled",
    runningCmd: false,
    pendingRod: "",
    pendingRodResume: false,
    pendingNoMem: "",
    pendingNoMemForce: false,
    pendingNoMemResume: false
}

GetDiscordRemotePref(key, defVal := "") {
    global WEBHOOK
    if (IsSet(WEBHOOK) && IsObject(WEBHOOK) && WEBHOOK.Has(key))
        return WEBHOOK[key]
    return defVal
}

SetDiscordRemotePref(key, val, save := true) {
    global WEBHOOK, SETTINGS
    WEBHOOK[key] := val
    SETTINGS["webhook"][key] := val
    if (save)
        SaveSettingsFile()
}

IsDiscordRemoteEnabled() {
    return GetDiscordRemotePref("remote_enabled", 0) ? true : false
}

GetDiscordRemotePollMs() {
    raw := GetDiscordRemotePref("remote_poll_sec", 4)
    sec := IsNumber(raw) ? Round(raw + 0) : 4
    return Max(3, Min(30, sec)) * 1000
}

SetDiscordRemoteStatus(text) {
    global g_DiscordRemote
    g_DiscordRemote.statusText := text
    if (g_DiscordRemote.statusCtrl)
        try g_DiscordRemote.statusCtrl.Value := "Status: " text
}

StartDiscordRemotePoller() {
    global g_DiscordRemote
    SetTimer(PollDiscordRemoteTick, 0)
    g_DiscordRemote.inFlight := false
    g_DiscordRemote.backoffUntil := 0
    if (!IsDiscordRemoteEnabled()) {
        g_DiscordRemote.initialized := false
        g_DiscordRemote.lastMessageId := ""
        SetDiscordRemoteStatus("Disabled")
        return
    }
    token := Trim(GetDiscordRemotePref("remote_bot_token", ""))
    chanId := Trim(GetDiscordRemotePref("remote_channel_id", ""))
    userId := Trim(GetDiscordRemotePref("remote_allowed_user_id", ""))
    if (token = "" || !RegExMatch(chanId, "^\d+$") || !RegExMatch(userId, "^\d+$")) {
        SetDiscordRemoteStatus("Missing Bot Token, Channel ID, or User ID")
        return
    }
    SetDiscordRemoteStatus("Connecting...")
    SetTimer(PollDiscordRemoteTick, GetDiscordRemotePollMs())
    PollDiscordRemoteTick()
}

StopDiscordRemotePoller() {
    global g_DiscordRemote
    SetTimer(PollDiscordRemoteTick, 0)
    g_DiscordRemote.inFlight := false
    SetDiscordRemoteStatus("Disabled")
}

IsNewerDiscordSnowflake(a, b) {
    a := Trim(String(a)), b := Trim(String(b))
    if (b = "")
        return (a != "")
    if (a = "")
        return false
    if (StrLen(a) != StrLen(b))
        return StrLen(a) > StrLen(b)
    return StrCompare(a, b) > 0
}

PollDiscordRemoteTick() {
    global g_DiscordRemote
    if (!IsDiscordRemoteEnabled() || g_DiscordRemote.inFlight || g_DiscordRemote.runningCmd)
        return
    if (A_TickCount < g_DiscordRemote.backoffUntil)
        return

    token := Trim(GetDiscordRemotePref("remote_bot_token", ""))
    chanId := Trim(GetDiscordRemotePref("remote_channel_id", ""))
    userId := Trim(GetDiscordRemotePref("remote_allowed_user_id", ""))
    if (token = "" || !RegExMatch(chanId, "^\d+$") || !RegExMatch(userId, "^\d+$")) {
        SetDiscordRemoteStatus("Missing Bot Token, Channel ID, or User ID")
        return
    }

    url := g_DiscordRemote.initialized && g_DiscordRemote.lastMessageId != ""
        ? ("https://discord.com/api/v10/channels/" chanId "/messages?after=" g_DiscordRemote.lastMessageId "&limit=5")
        : ("https://discord.com/api/v10/channels/" chanId "/messages?limit=1")

    try {
        wr := ComObject("WinHttp.WinHttpRequest.5.1")
        wr.SetTimeouts(3000, 3000, 5000, 5000)
        wr.Open("GET", url, true)
        wr.SetRequestHeader("Authorization", "Bot " token)
        wr.SetRequestHeader("User-Agent", "StockFischRemote (https://github.com/fuyumura2ono/Stockfisch, 1.0)")
        wr.Send()
        g_DiscordRemote.inFlight := true
        SetTimer(_CheckDiscordRemotePoll.Bind(wr, A_TickCount), -150)
    } catch {
        g_DiscordRemote.inFlight := false
        g_DiscordRemote.backoffUntil := A_TickCount + 10000
        SetDiscordRemoteStatus("Network error (retrying...)")
    }
}

_CheckDiscordRemotePoll(wr, startedAt) {
    global g_DiscordRemote
    try {
        if (!wr.WaitForResponse(0)) {
            if ((A_TickCount - startedAt) >= 12000) {
                try wr.Abort()
                g_DiscordRemote.inFlight := false
                g_DiscordRemote.backoffUntil := A_TickCount + 5000
            } else {
                SetTimer(_CheckDiscordRemotePoll.Bind(wr, startedAt), -150)
            }
            return
        }

        status := wr.Status
        body := wr.ResponseText
        g_DiscordRemote.inFlight := false

        if (status = 401 || status = 403) {
            g_DiscordRemote.backoffUntil := A_TickCount + 30000
            SetDiscordRemoteStatus("Auth/Perm error (HTTP " status ") — check token & bot perms")
            return
        }
        if (status = 429) {
            g_DiscordRemote.backoffUntil := A_TickCount + 10000
            SetDiscordRemoteStatus("Rate limited (waiting 10s)")
            return
        }
        if (status < 200 || status >= 300) {
            g_DiscordRemote.backoffUntil := A_TickCount + 10000
            SetDiscordRemoteStatus("Discord HTTP " status " (retrying...)")
            return
        }

        msgs := JSON.parse(body)
        if !(msgs is Array) {
            SetDiscordRemoteStatus("Connected (polling every " Round(GetDiscordRemotePollMs() / 1000) "s)")
            return
        }

        ; First poll only bookmarks the latest message so old commands never re-run.
        if (!g_DiscordRemote.initialized) {
            g_DiscordRemote.initialized := true
            if (msgs.Length >= 1 && msgs[1] is Map && msgs[1].Has("id"))
                g_DiscordRemote.lastMessageId := String(msgs[1]["id"])
            SetDiscordRemoteStatus("Connected · Polling every " Round(GetDiscordRemotePollMs() / 1000) "s")
            return
        }

        SetDiscordRemoteStatus("Connected · Polling every " Round(GetDiscordRemotePollMs() / 1000) "s")
        if (msgs.Length = 0)
            return

        allowedUserId := Trim(GetDiscordRemotePref("remote_allowed_user_id", ""))
        pending := []
        ; Discord returns newest-first; walk oldest-first so commands run in order.
        idx := msgs.Length
        while (idx >= 1) {
            msg := msgs[idx]
            idx -= 1
            if !(msg is Map) || !msg.Has("id")
                continue
            mid := String(msg["id"])
            if (IsNewerDiscordSnowflake(mid, g_DiscordRemote.lastMessageId))
                g_DiscordRemote.lastMessageId := mid

            author := msg.Has("author") && msg["author"] is Map ? msg["author"] : 0
            if (!author)
                continue
            if (author.Has("bot") && author["bot"])
                continue
            authorId := author.Has("id") ? Trim(String(author["id"])) : ""
            if (authorId != allowedUserId)
                continue

            content := msg.Has("content") ? Trim(String(msg["content"])) : ""
            if (content = "") {
                hasAtt := msg.Has("attachments") && msg["attachments"] is Array && msg["attachments"].Length > 0
                if (!hasAtt)
                    SetDiscordRemoteStatus("Saw empty msg — turn ON Message Content Intent in Dev Portal")
                continue
            }
            if (SubStr(content, 1, 1) = "!")
                pending.Push(content)
        }

        for cmdText in pending
            RunDiscordRemoteCommand(cmdText)
    } catch {
        g_DiscordRemote.inFlight := false
        g_DiscordRemote.backoffUntil := A_TickCount + 5000
    }
}

SendDiscordRemoteReply(text, syncTest := false) {
    token := Trim(GetDiscordRemotePref("remote_bot_token", ""))
    chanId := Trim(GetDiscordRemotePref("remote_channel_id", ""))
    if (token = "" || !RegExMatch(chanId, "^\d+$"))
        return false

    msgText := String(text)
    if (StrLen(msgText) > 1900)
        msgText := SubStr(msgText, 1, 1890) "`n...(truncated)"

    payload := JSON.stringify(Map("content", msgText))
    url := "https://discord.com/api/v10/channels/" chanId "/messages"

    wr := ComObject("WinHttp.WinHttpRequest.5.1")
    wr.SetTimeouts(3000, 3000, 5000, 5000)
    wr.Open("POST", url, true)
    wr.SetRequestHeader("Authorization", "Bot " token)
    wr.SetRequestHeader("User-Agent", "StockFischRemote (https://github.com/fuyumura2ono/Stockfisch, 1.0)")
    wr.SetRequestHeader("Content-Type", "application/json")

    if (syncTest) {
        SendAndWaitResponsive(wr, payload, 12000)
        if (wr.Status < 200 || wr.Status >= 300)
            throw Error("HTTP " wr.Status ": " wr.ResponseText)
        return true
    }

    try {
        wr.Send(payload)
        SetTimer(PollWebhook.Bind(wr, A_TickCount), -150)
        return true
    } catch {
        return false
    }
}

RunDiscordRemoteCommand(rawText) {
    global g_DiscordRemote
    g_DiscordRemote.runningCmd := true
    try {
        reply := ExecuteDiscordRemoteCommand(rawText)
        if (reply != "")
            SendDiscordRemoteReply(reply)
    } catch as err {
        try SendDiscordRemoteReply("Command error: " err.Message)
    } finally {
        g_DiscordRemote.runningCmd := false
    }
}

ExecuteDiscordRemoteCommand(rawText) {
    global g_DiscordRemote, Macro, ROD, MAIN, SETTINGS, WebhookSession

    clean := Trim(rawText)
    spacePos := InStr(clean, " ")
    cmd := StrLower(spacePos ? SubStr(clean, 1, spacePos - 1) : clean)
    arg := spacePos ? Trim(SubStr(clean, spacePos + 1)) : ""

    switch cmd {
        case "!help", "!cmds":
            return "**StockFisch Remote Commands**`n"
                . "• ``!status`` — rod, caught/lost, rate, runtime, phase`n"
                . "• ``!ss`` — send live screenshot of Roblox to Discord`n"
                . "• ``!start`` / ``!stop`` / ``!reload`` — control macro`n"
                . "• ``!rod <name>`` — switch rod via Equipment Bag (resumes fishing)`n"
                . "• ``!passive on|off`` — toggle Passive Mode`n"
                . "• ``!nomem on|off`` — toggle No-Memory Mode`n"
                . "• ``!totem on|off|<name>`` — toggle or set Auto-Totem`n"
                . "• ``!inv`` — show last exported inventory summary"

        case "!status":
            total := Macro.fishCaughtCount + Macro.fishLostCount
            rate := total > 0 ? Format("{:.1f}%", (Macro.fishCaughtCount / total) * 100.0) : "0.0%"
            rt := WebhookSession.startedAt ? FormatSessionRuntime(A_TickCount - WebhookSession.startedAt) : "0s"
            modeBits := []
            if (IsNoMemoryModeEnabled())
                modeBits.Push("No-Mem")
            if (IsPassiveModeEnabled())
                modeBits.Push("Passive")
            if (MAIN["auto_totem_enabled"])
                modeBits.Push("Totem: " MAIN["auto_totem_name"])
            modeStr := modeBits.Length ? StrJoinDiscord(modeBits, " | ") : "Standard"
            return "**StockFisch Status**`n"
                . "• **Phase:** " GetMacroDisplayStatus() "`n"
                . "• **Rod:** " (ROD != "" ? ROD : "Unknown") "`n"
                . "• **Caught / Lost:** " Macro.fishCaughtCount " / " Macro.fishLostCount " (" rate ")`n"
                . "• **Runtime:** " rt "`n"
                . "• **Modes:** " modeStr

        case "!start":
            if (Macro.cycleEnabled && Macro.phase != "OFF")
                return "Already running (" GetMacroDisplayStatus() ")."
            StartMacro()
            return "Started macro (" GetMacroDisplayStatus() ")."

        case "!stop":
            hadQueued := HasPendingDiscordRemoteAction()
            ClearPendingDiscordRemoteActions()
            if (!Macro.cycleEnabled && Macro.phase = "OFF")
                return hadQueued ? "Cancelled queued action (macro already stopped)." : "Macro is already stopped."
            StopActiveMacroCycle()
            return hadQueued ? "Stopped macro and cancelled queued action." : "Stopped macro."

        case "!reload":
            SendDiscordRemoteReply("Reloading StockFisch...")
            SetTimer(ReloadMacro, -800)
            return ""

        case "!passive":
            if (arg = "")
                return "Passive Mode is currently **" (IsPassiveModeEnabled() ? "ON" : "OFF") "**. Use ``!passive on`` or ``!passive off``."
            onVal := (StrLower(arg) = "on" || arg = "1" || StrLower(arg) = "true") ? 1 : 0
            SetPassiveModeEnabled(onVal)
            if (IsSet(g_PassiveSwitch) && g_PassiveSwitch)
                try g_PassiveSwitch.Value := onVal
            return "Passive Mode set to **" (onVal ? "ON" : "OFF") "**."

        case "!nomem":
            if (arg = "")
                return "No-Memory Mode is currently **" (IsNoMemoryModeEnabled() ? "ON" : "OFF") "**. Use ``!nomem on`` (or ``!nomem on force``) / ``!nomem off``."
            return QueueOrRunRemoteNoMemToggle(arg)

        case "!totem":
            if (arg = "")
                return "Auto-Totem: **" (MAIN["auto_totem_enabled"] ? "ON" : "OFF") "** (" MAIN["auto_totem_name"] "). Use ``!totem on``, ``!totem off``, or ``!totem <name>``."
            low := StrLower(arg)
            if (low = "on" || low = "off") {
                v := (low = "on") ? 1 : 0
                MAIN["auto_totem_enabled"] := v
                SETTINGS["main"]["auto_totem_enabled"] := v
                SaveSettingsFile()
                return "Auto-Totem set to **" (v ? "ON" : "OFF") "** (" MAIN["auto_totem_name"] ")."
            }
            MAIN["auto_totem_name"] := arg
            SETTINGS["main"]["auto_totem_name"] := arg
            SaveSettingsFile()
            return "Auto-Totem name set to **" arg "** (currently " (MAIN["auto_totem_enabled"] ? "ON" : "OFF") ")."

        case "!rod":
            if (arg = "")
                return "Usage: ``!rod <rod name>`` (e.g. ``!rod Masterline``). Current rod: **" (ROD != "" ? ROD : "Unknown") "**."
            return QueueOrRunRemoteRodSwitch(arg)

        case "!inv":
            return ReadRemoteInventorySummary()

        case "!ss", "!screen", "!screenshot":
            return CaptureAndSendDiscordScreenshot()

        default:
            return ""
    }
}

CaptureAndSendDiscordScreenshot() {
    global Macro, ROD
    token := Trim(GetDiscordRemotePref("remote_bot_token", ""))
    chanId := Trim(GetDiscordRemotePref("remote_channel_id", ""))
    if (token = "" || !RegExMatch(chanId, "^\d+$"))
        return "Bot Token or Channel ID not configured."

    rect := GetNoMemRobloxClientRect()
    if (IsObject(rect)) {
        sx := rect.x, sy := rect.y, sw := rect.w, sh := rect.h
        srcLabel := "Roblox"
    } else {
        sx := 0, sy := 0, sw := A_ScreenWidth, sh := A_ScreenHeight
        srcLabel := "Desktop (Roblox not visible)"
    }
    if (sw < 64 || sh < 64)
        return "Screen rect unavailable (" sw "x" sh ")."

    stamp := A_TickCount
    jpgPath := A_Temp "\stockfisch_ss_" stamp ".jpg"
    bodyPath := A_Temp "\stockfisch_ss_body_" stamp ".bin"
    hdcScreen := 0, hdcMem := 0, hBmp := 0, hOld := 0, pBitmap := 0

    try {
        EnsureGdipToken()
        hdcScreen := DllCall("user32\GetDC", "Ptr", 0, "Ptr")
        hdcMem := DllCall("gdi32\CreateCompatibleDC", "Ptr", hdcScreen, "Ptr")
        hBmp := DllCall("gdi32\CreateCompatibleBitmap", "Ptr", hdcScreen, "Int", sw, "Int", sh, "Ptr")
        if (!hdcScreen || !hdcMem || !hBmp)
            return "Screenshot failed: GDI allocation error."
        hOld := DllCall("gdi32\SelectObject", "Ptr", hdcMem, "Ptr", hBmp, "Ptr")
        if (!DllCall("gdi32\BitBlt", "Ptr", hdcMem, "Int", 0, "Int", 0, "Int", sw, "Int", sh,
            "Ptr", hdcScreen, "Int", sx, "Int", sy, "UInt", 0x00CC0020))
            return "Screenshot failed: BitBlt returned 0."

        if (DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "Ptr", hBmp, "Ptr", 0, "Ptr*", &pBitmap) != 0 || !pBitmap)
            return "Screenshot failed: GDI+ bitmap conversion failed."

        clsid := Buffer(16, 0)
        DllCall("ole32\CLSIDFromString", "WStr", "{557CF401-1A04-11D3-9A73-0000F81EF32E}", "Ptr", clsid.Ptr)
        if (DllCall("gdiplus\GdipSaveImageToFile", "Ptr", pBitmap, "WStr", jpgPath, "Ptr", clsid.Ptr, "Ptr", 0) != 0 || !FileExist(jpgPath))
            return "Screenshot failed: could not encode JPEG."

        imgBuf := FileRead(jpgPath, "RAW")
        boundary := "----StockFischSS" stamp
        caption := "**" srcLabel "** · " GetMacroDisplayStatus()
            . " · Rod: **" (ROD != "" ? ROD : "Unknown") "**"
            . " · Caught: " Macro.fishCaughtCount " / Lost: " Macro.fishLostCount
        payloadJson := JSON.stringify(Map("content", caption))

        headStr := "--" boundary "`r`n"
            . "Content-Disposition: form-data; name=`"payload_json`"`r`n"
            . "Content-Type: application/json`r`n`r`n"
            . payloadJson "`r`n"
            . "--" boundary "`r`n"
            . "Content-Disposition: form-data; name=`"files[0]`"; filename=`"stockfisch.jpg`"`r`n"
            . "Content-Type: image/jpeg`r`n`r`n"
        tailStr := "`r`n--" boundary "--`r`n"

        headBuf := Buffer(StrPut(headStr, "UTF-8") - 1)
        StrPut(headStr, headBuf, "UTF-8")
        tailBuf := Buffer(StrPut(tailStr, "UTF-8") - 1)
        StrPut(tailStr, tailBuf, "UTF-8")

        f := FileOpen(bodyPath, "w")
        f.RawWrite(headBuf)
        f.RawWrite(imgBuf)
        f.RawWrite(tailBuf)
        f.Close()

        stm := ComObject("ADODB.Stream")
        stm.Type := 1
        stm.Open()
        stm.LoadFromFile(bodyPath)
        bodyBytes := stm.Read()
        stm.Close()

        wr := ComObject("WinHttp.WinHttpRequest.5.1")
        wr.SetTimeouts(5000, 5000, 10000, 15000)
        wr.Open("POST", "https://discord.com/api/v10/channels/" chanId "/messages", true)
        wr.SetRequestHeader("Authorization", "Bot " token)
        wr.SetRequestHeader("User-Agent", "StockFischRemote (https://github.com/fuyumura2ono/Stockfisch, 1.0)")
        wr.SetRequestHeader("Content-Type", "multipart/form-data; boundary=" boundary)
        SendAndWaitResponsive(wr, bodyBytes, 15000)
        if (wr.Status < 200 || wr.Status >= 300) {
            hint := (wr.Status = 403) ? " (enable Attach Files permission for bot)" : ""
            return "Screenshot upload failed (HTTP " wr.Status ")" hint "."
        }
        return ""
    } catch as err {
        return "Screenshot error: " err.Message
    } finally {
        if (pBitmap)
            try DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
        if (hdcMem && hOld)
            try DllCall("gdi32\SelectObject", "Ptr", hdcMem, "Ptr", hOld)
        if (hBmp)
            try DllCall("gdi32\DeleteObject", "Ptr", hBmp)
        if (hdcMem)
            try DllCall("gdi32\DeleteDC", "Ptr", hdcMem)
        if (hdcScreen)
            try DllCall("user32\ReleaseDC", "Ptr", 0, "Ptr", hdcScreen)
        try FileDelete(jpgPath)
        try FileDelete(bodyPath)
    }
}

StrJoinDiscord(arr, sep := ", ") {
    out := ""
    for i, v in arr
        out .= (i > 1 ? sep : "") v
    return out
}

ReadRemoteInventorySummary() {
    dlDir := GetUserDownloadsDir()
    invPath := dlDir "\StockFisch_Inventory.txt"
    if (!FileExist(invPath))
        return "No exported inventory yet. Click **More > Export Inv** once (saves to Downloads\StockFisch_Inventory.txt)."
    raw := FileRead(invPath, "UTF-8")
    lines := StrSplit(StrReplace(raw, "`r"), "`n")
    out := "**Last Exported Inventory (top 30)**`n``````" "`n"
    shown := 0
    for line in lines {
        t := Trim(line)
        if (t = "")
            continue
        out .= t "`n"
        shown += 1
        if (shown >= 30 || StrLen(out) > 1750)
            break
    }
    if (lines.Length > shown)
        out .= "... (" (lines.Length - shown) " more lines)`n"
    out .= "``````"
    return out
}

; ============================================================================
;  Remote Rod Switcher (Queue after catch -> Stop -> Equipment Bag -> Resume)
; ============================================================================
IsMacroMidCatchForRemote() {
    global Macro
    if (!IsSet(Macro) || !Macro.cycleEnabled)
        return false
    p := Macro.phase
    if (p = "CASTED" || p = "SHAKE" || p = "FISHING" || p = "BELLONA" || p = "TRANQUILITY" || p = "LULLABY")
        return true
    if (p = "CASTING" && (Macro.isHolding || Macro.castBarSeen))
        return true
    return false
}

HasPendingDiscordRemoteAction() {
    global g_DiscordRemote
    return (IsSet(g_DiscordRemote) && (g_DiscordRemote.pendingRod != "" || g_DiscordRemote.pendingNoMem != ""))
}

ClearPendingDiscordRemoteActions() {
    global g_DiscordRemote
    g_DiscordRemote.pendingRod := ""
    g_DiscordRemote.pendingRodResume := false
    g_DiscordRemote.pendingNoMem := ""
    g_DiscordRemote.pendingNoMemForce := false
    g_DiscordRemote.pendingNoMemResume := false
}

; Checks whether the currently equipped rod works in No-Memory Mode and picks the best No-Mem Rod Mode.
CheckNoMemRodCompatibility(rodName) {
    rod := Trim(rodName)
    if (rod = "")
        return { ok: true, mode: "Auto", reason: "" }
    if (IsLullabyRodText(rod))
        return { ok: false, mode: "Auto", reason: "uses a custom radial metronome minigame (requires memory reading)" }
    if (IsTranquilityRodText(rod))
        return { ok: false, mode: "Auto", reason: "uses a custom rhythm-lane minigame (requires memory reading)" }
    if (IsBellonaRodText(rod))
        return { ok: false, mode: "Auto", reason: "uses dual simultaneous reel bars (requires memory reading)" }
    if (IsStellarwaveRodText(rod))
        return { ok: false, mode: "Auto", reason: "uses a custom zodiac-wheel minigame (requires memory reading)" }
    if (InStr(rod, "Black Fairy") || InStr(rod, "Masterline"))
        return { ok: true, mode: "Black Fairy", reason: "" }
    if (IsPinionRodText(rod) || IsHalibutRodText(rod) || IsWishkeeperRodText(rod))
        return { ok: true, mode: "Falling Targets", reason: "" }
    return { ok: true, mode: "Auto", reason: "" }
}

QueueOrRunRemoteNoMemToggle(rawArg) {
    global g_DiscordRemote, Macro, ROD

    low := StrLower(Trim(rawArg))
    wantOn := (InStr(low, "on") = 1 || low = "1" || low = "true")
    wantOff := (InStr(low, "off") = 1 || low = "0" || low = "false")
    if (!wantOn && !wantOff)
        return "Usage: ``!nomem on`` (or ``!nomem on force``) / ``!nomem off``."
    forceOn := InStr(low, "force") ? true : false

    curOn := IsNoMemoryModeEnabled()
    if ((wantOn && curOn) || (wantOff && !curOn))
        return "No-Memory Mode is already **" (curOn ? "ON" : "OFF") "**."

    if (wantOn && !forceOn && IsMemoryReady() && IsInFischGame()) {
        ReadHotbarRodNow()
        compat := CheckNoMemRodCompatibility(ROD)
        if (!compat.ok)
            return "Blocked ``!nomem on``: **" ROD "** " compat.reason ". Switch to a compatible rod with ``!rod <name>`` first (or send ``!nomem on force``)."
    }

    if (IsMacroMidCatchForRemote()) {
        g_DiscordRemote.pendingNoMem := wantOn ? "on" : "off"
        g_DiscordRemote.pendingNoMemForce := forceOn
        g_DiscordRemote.pendingNoMemResume := true
        return "Queued **No-Memory Mode " (wantOn ? "ON" : "OFF") "** — finishing current catch first, then switching & restarting."
    }

    return ExecuteRemoteNoMemToggle(wantOn, forceOn, Macro.cycleEnabled)
}

ExecuteRemoteNoMemToggle(wantOn, forceOn := false, resumeAfter := false) {
    global Macro, ROD, g_NoMemSwitch

    rodBefore := ROD
    rodModeNote := ""
    if (wantOn) {
        if (IsMemoryReady() && IsInFischGame())
            ReadHotbarRodNow()
        rodBefore := ROD
        compat := CheckNoMemRodCompatibility(rodBefore)
        if (!compat.ok && !forceOn) {
            if (resumeAfter && !Macro.cycleEnabled)
                StartMacro()
            return "Blocked ``!nomem on`` after catch: **" rodBefore "** " compat.reason ". Kept memory mode" (resumeAfter ? " and restarted fishing." : ".")
        }
        SetNoMemPref("nomem_rod_mode", compat.mode, false)
        rodModeNote := (rodBefore != "" ? ("Rod: **" rodBefore "**, ") : "") "No-Mem Mode: **" compat.mode "**"
    }

    SetNoMemoryModeEnabled(wantOn ? 1 : 0)
    if (IsSet(g_NoMemSwitch) && g_NoMemSwitch)
        try g_NoMemSwitch.Value := wantOn ? 1 : 0

    if (!wantOn) {
        Sleep(250)
        if (EnsureRobloxReady(false, true) && IsInFischGame())
            ReadHotbarRodNow()
        rodModeNote := "re-attached memory" (ROD != "" ? (", Rod: **" ROD "**") : "")
    }

    if (resumeAfter) {
        Sleep(250)
        StartMacro()
    }

    return "No-Memory Mode set to **" (wantOn ? "ON" : "OFF") "**"
        . (rodModeNote != "" ? (" (" rodModeNote ")") : "")
        . (resumeAfter ? " — restarted macro." : ".")
}

QueueOrRunRemoteRodSwitch(rodQuery) {
    global g_DiscordRemote, Macro, ROD

    if (IsNoMemoryModeEnabled())
        return "Cannot switch rods in No-Memory Mode (needs memory reading to find Equipment Bag & rod tiles)."
    if (!EnsureRobloxReady(false, true) || !IsInFischGame())
        return "Roblox / Fisch is not attached."

    query := Trim(rodQuery)
    queryLow := StrLower(query)
    ReadHotbarRodNow()
    if (ROD != "" && InStr(StrLower(ROD), queryLow))
        return "Already holding **" ROD "**."

    if (IsMacroMidCatchForRemote()) {
        g_DiscordRemote.pendingRod := query
        g_DiscordRemote.pendingRodResume := true
        return "Queued switch to **" query "** — finishing current catch first, then stopping, switching, and restarting."
    }

    return RemoteSwitchRod(query, Macro.cycleEnabled)
}

RunPendingDiscordRemoteAction() {
    global g_DiscordRemote
    if (!HasPendingDiscordRemoteAction())
        return false

    if (g_DiscordRemote.pendingRod != "") {
        query := g_DiscordRemote.pendingRod
        resumeAfter := g_DiscordRemote.pendingRodResume
        g_DiscordRemote.pendingRod := ""
        g_DiscordRemote.pendingRodResume := false

        ; Stop immediately so MacroLoop cannot recast before the deferred switch runs.
        StopActiveMacroCycle()
        SetTimer(() => _ExecuteDeferredRemoteRod(query, resumeAfter), -550)
        return true
    }

    if (g_DiscordRemote.pendingNoMem != "") {
        wantOn := (g_DiscordRemote.pendingNoMem = "on")
        forceOn := g_DiscordRemote.pendingNoMemForce
        resumeAfter := g_DiscordRemote.pendingNoMemResume
        g_DiscordRemote.pendingNoMem := ""
        g_DiscordRemote.pendingNoMemForce := false
        g_DiscordRemote.pendingNoMemResume := false

        StopActiveMacroCycle()
        SetTimer(() => _ExecuteDeferredRemoteNoMem(wantOn, forceOn, resumeAfter), -450)
        return true
    }
    return false
}

_ExecuteDeferredRemoteNoMem(wantOn, forceOn, resumeAfter) {
    global g_DiscordRemote
    g_DiscordRemote.runningCmd := true
    try {
        reply := ExecuteRemoteNoMemToggle(wantOn, forceOn, resumeAfter)
        if (reply != "")
            SendDiscordRemoteReply(reply)
    } catch as err {
        try SendDiscordRemoteReply("No-Mem toggle error: " err.Message)
    } finally {
        g_DiscordRemote.runningCmd := false
    }
}

_ExecuteDeferredRemoteRod(query, resumeAfter) {
    global g_DiscordRemote
    g_DiscordRemote.runningCmd := true
    try {
        reply := RemoteSwitchRod(query, resumeAfter)
        if (reply != "")
            SendDiscordRemoteReply(reply)
    } catch as err {
        try SendDiscordRemoteReply("Rod switch error: " err.Message)
    } finally {
        g_DiscordRemote.runningCmd := false
    }
}

RemoteSwitchRod(rodQuery, resumeAfter := false) {
    global Macro, ROD, ROBLOX_INSTANCE

    if (IsNoMemoryModeEnabled())
        return "Cannot switch rods in No-Memory Mode (needs memory reading to find Equipment Bag & rod tiles)."
    if (!EnsureRobloxReady(false, true) || !IsInFischGame())
        return "Roblox / Fisch is not attached."

    query := Trim(rodQuery)
    queryLow := StrLower(query)

    ; Refresh current rod first.
    ReadHotbarRodNow()
    if (ROD != "" && InStr(StrLower(ROD), queryLow)) {
        if (resumeAfter && !Macro.cycleEnabled)
            StartMacro()
        return "Already holding **" ROD "**."
    }

    wasRunning := resumeAfter || Macro.cycleEnabled
    if (Macro.cycleEnabled || Macro.phase != "OFF") {
        StopActiveMacroCycle()
        Sleep(350)
    }

    EnsureRobloxForegroundCursor()
    Sleep(140)

    ; 1. Fast path: if the rod is already sitting on the hotbar, click its slot.
    hotbar := GetHotbarGui()
    if (hotbar) {
        for slotPtr in ReadChildren(hotbar) {
            if (ReadClassName(slotPtr) != "ImageButton" || ReadInstanceName(slotPtr) != "ItemTemplate")
                continue
            nameInst := FindChildByName(slotPtr, "ItemName")
            if (!nameInst)
                continue
            txt := NormalizeHotbarItemText(ReadGuiText(nameInst))
            if (txt != "" && InStr(StrLower(txt), queryLow) && !InStr(StrLower(txt), "equipment bag")) {
                ClickGuiObject(slotPtr)
                Sleep(300)
                ReadHotbarRodNow()
                if (wasRunning)
                    StartMacro()
                return "Switched to hotbar rod **" (ROD != "" ? ROD : txt) "**" (wasRunning ? " (restarted macro)." : ".")
            }
        }
    }

    ; 2. Equipment Bag path: open via hotbar key (never leave cursor on hotbar), search, click rod, equip slot 1.
    eqKey := GetHotbarItemSlotKey("Equipment Bag")
    if (eqKey = "")
        eqKey := "2"
    rodGui := FindEquipmentBagRodGui()
    openedBag := false
    if (!rodGui) {
        SelectHotbarSlot(eqKey)
        openedBag := true
        deadline := A_TickCount + 2400
        while (A_TickCount < deadline) {
            Sleep(120)
            rodGui := FindEquipmentBagRodGui()
            if (rodGui)
                break
        }
        if (!rodGui) {
            eqSlot := FindHotbarSlotByText("equipment bag")
            if (eqSlot)
                ClickGuiObject(eqSlot)
            deadline := A_TickCount + 1800
            while (A_TickCount < deadline) {
                Sleep(120)
                rodGui := FindEquipmentBagRodGui()
                if (rodGui)
                    break
            }
        }
    }

    if (!rodGui) {
        if (wasRunning)
            StartMacro()
        return "Could not open Equipment Bag (make sure Equipment Bag is on your hotbar)."
    }

    prevRod := ROD
    switched := false
    matchedName := ""
    diagInfo := ""

    try {
        searchBox := PickRodSearchBox(rodGui)
        diagInfo := "boxes=" rodGui.textBoxes.Length " picked=" (searchBox ? 1 : 0) " sf=" (rodGui.scrollFrame ? 1 : 0)
        focusedBox := 0
        if (searchBox) {
            ClickGuiObject(searchBox)
            focusDeadline := A_TickCount + 900
            while (A_TickCount < focusDeadline && !GetFocusedTextBox())
                Sleep(60)
            focusedBox := GetFocusedTextBox()
        }
        ; Fallback: click the "Search Rods.." box in the Fishing Rods header bar directly by geometry.
        if (!focusedBox && rodGui.scrollFrame) {
            sfb := ReadGuiBounds(rodGui.scrollFrame)
            if (sfb && sfb.w > 100) {
                gx := sfb.x + sfb.w * 0.82
                gy := (rodGui.headerBounds) ? (rodGui.headerBounds.y + rodGui.headerBounds.h / 2) : (sfb.y - 22)
                pt := GuiToScreen(gx, gy)
                if (pt) {
                    ReliableScreenClick(pt[1], pt[2])
                    diagInfo .= " geoClick"
                    focusDeadline := A_TickCount + 1000
                    while (A_TickCount < focusDeadline && !GetFocusedTextBox())
                        Sleep(60)
                    focusedBox := GetFocusedTextBox()
                }
            }
        }
        if (focusedBox) {
            TypeTextIntoRobloxBox(query, focusedBox)
            Sleep(350)
            SendInput("{Enter}")
            Sleep(250)
        } else {
            diagInfo .= " nofocus"
        }

        ; Re-locate the scrolling rod list after filtering.
        rodGui := FindEquipmentBagRodGui()
        if (rodGui && rodGui.scrollFrame) {
            pick := FindMatchingRodNode(rodGui.scrollFrame, queryLow)
            if (pick) {
                matchedName := pick.name
                ClickGuiObject(pick.node)
                Sleep(380)
                ; Some Fisch Equipment Bag layouts show a separate Equip button after clicking a card.
                curRod := GetHotbarRodName()
                if (curRod = "" || curRod = prevRod || !RodNameMatchesQuery(curRod, queryLow)) {
                    eqBtn := FindEquipButtonInGui(rodGui.root)
                    if (eqBtn) {
                        ClickGuiObject(eqBtn)
                        Sleep(380)
                    }
                }
                ReadHotbarRodNow()
                if (ROD != "" && (RodNameMatchesQuery(ROD, queryLow) || ROD != prevRod))
                    switched := true
            }
        }
    } finally {
        ReleaseFocusedTextBox()
        Sleep(80)
        if (openedBag) {
            ; Equipping slot 1 switches off Equipment Bag (closing it) and puts the new rod in hand.
            SelectHotbarSlot("1")
            Sleep(250)
            if (FindEquipmentBagRodGui()) {
                SelectHotbarSlot(eqKey)
                Sleep(250)
                SelectHotbarSlot("1")
                Sleep(200)
            }
        }
        ParkCursorSafeForCast()
    }

    if (wasRunning) {
        EnsureRodEquipped()
        Sleep(200)
        StartMacro()
    }

    if (switched)
        return "Switched rod to **" ROD "**" (wasRunning ? " (restarted macro)." : ".")
    if (matchedName != "")
        return "Clicked **" matchedName "** in Equipment Bag, but hotbar rod still reads **" (ROD != "" ? ROD : "Unknown") "** (" diagInfo ")."
    return "Could not find a rod matching ``" query "`` in Equipment Bag (" diagInfo ")."
}

ParkCursorSafeForCast() {
    global ROBLOX_INSTANCE
    hwnd := WinExist("ahk_exe " ROBLOX_INSTANCE)
    if (!hwnd)
        return
    WinGetClientPos(&cx, &cy, &cw, &ch, hwnd)
    if (cw <= 0 || ch <= 0)
        return
    tx := cx + cw // 2
    ty := cy + Round(ch * 0.35)
    prevMode := A_CoordModeMouse
    CoordMode("Mouse", "Screen")
    try {
        MouseMove(tx, ty, 0)
        Sleep(35)
        MouseMove(tx + 2, ty, 0)
        Sleep(35)
        MouseMove(tx, ty, 0)
        Sleep(35)
    } finally {
        CoordMode("Mouse", prevMode)
    }
}

FindHotbarSlotByText(needleLow) {
    hotbar := GetHotbarGui()
    if (!hotbar)
        return 0
    for slotPtr in ReadChildren(hotbar) {
        if (ReadClassName(slotPtr) != "ImageButton" || ReadInstanceName(slotPtr) != "ItemTemplate")
            continue
        nameInst := FindChildByName(slotPtr, "ItemName")
        if (!nameInst)
            continue
        if (InStr(StrLower(ReadGuiText(nameInst)), needleLow))
            return slotPtr
    }
    return 0
}

RodNameMatchesQuery(rodName, queryLow) {
    candLow := StrLower(Trim(rodName))
    if (candLow = "" || queryLow = "")
        return false
    if (InStr(candLow, queryLow))
        return true
    qCore := Trim(RegExReplace(queryLow, "\s+rod$"))
    cCore := Trim(RegExReplace(candLow, "\s+rod$"))
    if (qCore != "" && InStr(cCore, qCore))
        return true
    ; Ignore hyphens, apostrophes, and spaces (e.g. "upsidedown" -> "Upside-Down Rod").
    qFlat := RegExReplace(qCore != "" ? qCore : queryLow, "[^a-z0-9]")
    cFlat := RegExReplace(cCore != "" ? cCore : candLow, "[^a-z0-9]")
    return (qFlat != "" && InStr(cFlat, qFlat))
}

TypeTextIntoRobloxBox(text, boxAddr := 0) {
    want := StrLower(Trim(text))
    for _, charDelay in [40, 70] {
        SendInput("^a")
        Sleep(50)
        SendInput("{Backspace}")
        Sleep(80)
        Loop Parse text {
            SendText(A_LoopField)
            Sleep(charDelay)
        }
        Sleep(140)
        if (!boxAddr)
            return true
        typed := StrLower(Trim(ReadGuiText(boxAddr)))
        if (typed = want)
            return true
    }
    return false
}

FindEquipmentBagRodGui() {
    pg := FindPlayerGui()
    if (!pg)
        return 0
    for top in ReadChildren(pg) {
        topLow := StrLower(ReadInstanceName(top))
        if (topLow = "chat" || topLow = "bubblechat" || topLow = "freecam" || topLow = "topbar" || topLow = "reel")
            continue
        if (!IsTopGuiVisible(top))
            continue
        isRodGui := false
        rodLists := []
        textBoxes := []
        searchLabelNode := 0
        headerBounds := 0
        stack := [top]
        visited := 0
        while (stack.Length && visited < 25000) {
            node := stack.Pop()
            visited += 1
            cls := ReadClassName(node)
            if (cls = "Folder") {
                for ch in ReadChildren(node)
                    stack.Push(ch)
                continue
            }
            if (cls != "ScreenGui" && !ReadGuiObjectVisible(node))
                continue
            if (cls = "TextBox") {
                b := ReadGuiBounds(node)
                if (b && b.w >= 20 && b.h >= 10)
                    textBoxes.Push({ node: node, b: b, name: StrLower(ReadInstanceName(node)) })
                txt := Trim(ReadGuiText(node))
                if (InStr(txt, "Search Rods")) {
                    isRodGui := true
                    searchLabelNode := node
                }
                continue
            }
            if (cls = "TextLabel" || cls = "TextButton") {
                txt := Trim(ReadGuiText(node))
                if (InStr(txt, "Fishing Rods")) {
                    isRodGui := true
                    if (!headerBounds)
                        headerBounds := ReadGuiBounds(node)
                }
                if (InStr(txt, "Search Rods")) {
                    isRodGui := true
                    searchLabelNode := node
                }
                for ch in ReadChildren(node)
                    stack.Push(ch)
                continue
            }
            if (cls = "ScrollingFrame") {
                rodLists.Push(node)
                continue
            }
            if (cls = "Frame" || cls = "CanvasGroup" || cls = "ImageLabel" || cls = "ImageButton" || cls = "ScreenGui") {
                for ch in ReadChildren(node)
                    stack.Push(ch)
            }
        }
        if (isRodGui) {
            bestSf := 0, bestArea := 0
            for sf in rodLists {
                sfPath := StrLower(ReadInstanceName(ReadParent(sf)) "/" ReadInstanceName(sf))
                if (RegExMatch(sfPath, "(bait|bobber|lantern|accessor|skin|crate)"))
                    continue
                sb := ReadGuiBounds(sf)
                area := sb ? (sb.w * sb.h) : 0
                if (area > bestArea) {
                    bestArea := area
                    bestSf := sf
                }
            }
            return { root: top, scrollFrame: bestSf, textBoxes: textBoxes, searchLabel: searchLabelNode, headerBounds: headerBounds }
        }
    }
    return 0
}

PickRodSearchBox(rodGui) {
    if (!rodGui)
        return 0
    if (rodGui.HasOwnProp("searchLabel") && rodGui.searchLabel)
        return rodGui.searchLabel
    if (!rodGui.textBoxes.Length)
        return 0
    sfBounds := rodGui.scrollFrame ? ReadGuiBounds(rodGui.scrollFrame) : 0
    best := 0
    bestScore := 999999999
    for item in rodGui.textBoxes {
        b := item.b
        cx := b.x + b.w / 2
        cy := b.y + b.h / 2
        if (sfBounds) {
            ; Right panel (Baits/Bobbers/etc.) sits to the right of Fishing Rods ScrollingFrame.
            if (cx > (sfBounds.x + sfBounds.w + 25))
                continue
            ; Prefer the search box sitting right above the Fishing Rods grid.
            dy := Abs(cy - sfBounds.y)
            if (dy < bestScore) {
                bestScore := dy
                best := item.node
            }
        } else if (b.x < bestScore) {
            bestScore := b.x
            best := item.node
        }
    }
    return best
}

FindMatchingRodNode(sf, queryLow) {
    area := ReadGuiBounds(sf)
    if (!area)
        return 0
    qCore := Trim(RegExReplace(queryLow, "\s+rod$"))
    qFlat := RegExReplace(qCore != "" ? qCore : queryLow, "[^a-z0-9]")
    exactPick := 0
    subPick := 0
    visibleRods := []
    stack := [sf]
    visited := 0
    while (stack.Length && visited < 15000) {
        n := stack.Pop()
        visited += 1
        if (n != sf && !ReadGuiObjectVisible(n))
            continue
        cls := ReadClassName(n)
        if (cls = "TextLabel" || cls = "TextButton") {
            nmLow := StrLower(ReadInstanceName(n))
            if (!InStr(nmLow, "enchant") && !InStr(nmLow, "bait") && !InStr(nmLow, "skin") && !InStr(nmLow, "mutat")) {
                txt := Trim(ReadGuiText(n))
                if (txt != "") {
                    pure := ExtractPureRodName(txt)
                    cand := (pure != "") ? pure : txt
                    candLow := StrLower(cand)
                    b := ReadGuiBounds(n)
                    inArea := b && ((b.x + b.w / 2) >= area.x && (b.x + b.w / 2) <= area.x + area.w && (b.y + b.h / 2) >= area.y && (b.y + b.h / 2) <= area.y + area.h)
                    if (inArea && pure != "")
                        visibleRods.Push({ node: n, name: cand })
                    if (inArea && RodNameMatchesQuery(cand, queryLow)) {
                        cCore := Trim(RegExReplace(candLow, "\s+rod$"))
                        cFlat := RegExReplace(cCore, "[^a-z0-9]")
                        if (candLow = queryLow || cCore = qCore || (qFlat != "" && cFlat = qFlat)) {
                            exactPick := { node: n, name: cand }
                            break
                        }
                        if (!subPick)
                            subPick := { node: n, name: cand }
                    }
                }
            }
            for ch in ReadChildren(n)
                stack.Push(ch)
        } else if (cls = "Frame" || cls = "ImageLabel" || cls = "ImageButton" || cls = "CanvasGroup" || cls = "ScrollingFrame") {
            for ch in ReadChildren(n)
                stack.Push(ch)
        }
    }
    if (exactPick)
        return exactPick
    if (subPick)
        return subPick
    ; If Fisch's Search Rods filter narrowed the grid to a single rod card, click it.
    return (visibleRods.Length = 1) ? visibleRods[1] : 0
}

FindEquipButtonInGui(root) {
    if (!root)
        return 0
    stack := [root]
    visited := 0
    while (stack.Length && visited < 8000) {
        n := stack.Pop()
        visited += 1
        cls := ReadClassName(n)
        if (cls = "TextButton" || cls = "TextLabel") {
            if (!ReadGuiObjectVisible(n))
                continue
            txt := StrLower(Trim(ReadGuiText(n)))
            if (txt = "equip")
                return n
            continue
        }
        if (cls = "Frame" || cls = "CanvasGroup" || cls = "ImageLabel" || cls = "ImageButton" || cls = "ScreenGui") {
            if (cls != "ScreenGui" && !ReadGuiObjectVisible(n))
                continue
            for ch in ReadChildren(n)
                stack.Push(ch)
        }
    }
    return 0
}

FindCloseButtonInGui(root) {
    if (!root)
        return 0
    stack := [root]
    visited := 0
    while (stack.Length && visited < 6000) {
        n := stack.Pop()
        visited += 1
        cls := ReadClassName(n)
        nm := StrLower(ReadInstanceName(n))
        if ((cls = "TextButton" || cls = "ImageButton") && ReadGuiObjectVisible(n) && (nm = "close" || nm = "closebutton" || nm = "exit"))
            return n
        if (cls = "TextButton" && ReadGuiObjectVisible(n) && StrUpper(Trim(ReadGuiText(n))) = "X")
            return n
        if (cls = "Frame" || cls = "CanvasGroup" || cls = "ImageLabel" || cls = "ImageButton" || cls = "ScreenGui") {
            if (cls != "ScreenGui" && !ReadGuiObjectVisible(n))
                continue
            for ch in ReadChildren(n)
                stack.Push(ch)
        }
    }
    return 0
}

; ============================================================================
;  Discord Remote Control Settings Dialog
; ============================================================================
OpenDiscordRemoteDialog(*) {
    global g_DiscordRemote, APPEARANCE

    if (IsObject(g_DiscordRemote.panel)) {
        try {
            g_DiscordRemote.panel.Show()
            return
        } catch {
            g_DiscordRemote.panel := 0
        }
    }

    pal := GetMaterialPalette(APPEARANCE)
    g := Gui("+AlwaysOnTop", "StockFisch | Discord Remote Control")
    g.BackColor := "0x" pal.bg
    g.SetFont("s9", "Segoe UI")
    ApplyMaterialWindowChrome(g, pal)
    remoteFocusSink := InstallSafeFocusGuard(g)

    MaterialCard(g, 12, 10, 416, 250, "Discord Bot Remote Control", pal, -1, -1, true)

    enSw := MaterialSwitch(g, 26, 38, IsDiscordRemoteEnabled() ? 1 : 0, pal.surface, pal)
    g.AddText("x68 y39 w210 h18 c" pal.text " +Background" pal.surface, "Enable Remote Control").SetFont("s9 bold")
    AddHelpBadge(g, 396, 39, "Discord Remote Setup", "1. Go to discord.com/developers/applications -> New Application -> Bot.`n2. Turn ON 'Message Content Intent' -> Save Changes -> Reset & copy Bot Token.`n3. OAuth2 -> URL Generator: check 'bot' + View Channels, Send Messages, Read Message History, Attach Files -> invite to your private server.`n4. Turn ON Developer Mode in Discord -> right-click channel (Copy Channel ID) and yourself (Copy User ID).`n5. Paste here -> Test Bot -> Enable -> Save -> type !help in Discord.", pal)

    statusTxt := g.AddText("x26 y64 w388 h18 +0x80 c" pal.accent " +Background" pal.surface, "Status: " g_DiscordRemote.statusText)
    statusTxt.SetFont("s8 bold")
    g_DiscordRemote.statusCtrl := statusTxt

    g.AddText("x26 y92 w118 h18 c" pal.subText " +Background" pal.surface, "Bot Token").SetFont("s9")
    tokenEdit := AddMaterialEdit(g, 148, 89, 266, 22, GetDiscordRemotePref("remote_bot_token", ""), "Password", pal, pal.surface)

    g.AddText("x26 y122 w118 h18 c" pal.subText " +Background" pal.surface, "Channel ID").SetFont("s9")
    chanEdit := AddMaterialEdit(g, 148, 119, 266, 22, GetDiscordRemotePref("remote_channel_id", ""), "", pal, pal.surface)

    g.AddText("x26 y152 w118 h18 c" pal.subText " +Background" pal.surface, "Your User ID").SetFont("s9")
    userEdit := AddMaterialEdit(g, 148, 149, 266, 22, GetDiscordRemotePref("remote_allowed_user_id", ""), "", pal, pal.surface)

    g.AddText("x26 y182 w118 h18 c" pal.subText " +Background" pal.surface, "Poll Interval (s)").SetFont("s9")
    pollEdit := AddMaterialEdit(g, 148, 179, 86, 22, GetDiscordRemotePref("remote_poll_sec", 4), "", pal, pal.surface)
    g.AddText("x244 y182 w170 h18 c" pal.subText " +Background" pal.surface, "3 - 30 sec (default 4)").SetFont("s8")

    testBtn := button(g, "Test Bot", 26, 214, {w: 118, h: 28, variant: "tonal", textColor: pal.text, parentBg: pal.surface, fontSize: 9})
    saveBtn := button(g, "Save", 156, 214, {w: 126, h: 28, bg: pal.accent, textColor: pal.accentText, parentBg: pal.surface, fontSize: 9})
    closeBtn := button(g, "Close", 294, 214, {w: 120, h: 28, variant: "outlined", bg: pal.surface, textColor: pal.text, parentBg: pal.surface, fontSize: 9})

    MaterialCard(g, 12, 268, 416, 110, "Phone Commands", pal)
    g.AddText("x26 y296 w388 h74 c" pal.subText " +Background" pal.surface, "!help  |  !status  |  !ss  |  !start  |  !stop  |  !reload`n!rod <name>  (switches rod via Equipment Bag & resumes)`n!passive on|off  |  !nomem on|off  |  !totem on|off|<name>  |  !inv`nOnly accepts commands from Your User ID (security lock).").SetFont("s8")

    SaveRemote(*) {
        tok := Trim(tokenEdit.Value)
        cid := Trim(chanEdit.Value)
        uid := Trim(userEdit.Value)
        rawPoll := Trim(pollEdit.Value)
        pollSec := (RegExMatch(rawPoll, "^\d+$") && (rawPoll + 0) >= 3 && (rawPoll + 0) <= 30) ? Integer(rawPoll) : 4
        pollEdit.Value := pollSec

        if (enSw.Value) {
            if (tok = "" || !RegExMatch(cid, "^\d+$") || !RegExMatch(uid, "^\d+$")) {
                MsgBox("Fill in Bot Token, numeric Channel ID, and your numeric Discord User ID before enabling.", "Discord Remote", "Icon! 0x40000")
                return false
            }
        }

        SetDiscordRemotePref("remote_enabled", enSw.Value ? 1 : 0, false)
        SetDiscordRemotePref("remote_bot_token", tok, false)
        SetDiscordRemotePref("remote_channel_id", cid, false)
        SetDiscordRemotePref("remote_allowed_user_id", uid, false)
        SetDiscordRemotePref("remote_poll_sec", pollSec, false)
        SaveSettingsFile()
        g_DiscordRemote.initialized := false
        g_DiscordRemote.lastMessageId := ""
        StartDiscordRemotePoller()
        saveBtn.ctrl.Value := "Saved!"
        SetTimer((*) => (IsObject(g_DiscordRemote.panel) ? (saveBtn.ctrl.Value := "Save") : 0), -1300)
        return true
    }

    TestRemote(*) {
        tok := Trim(tokenEdit.Value)
        cid := Trim(chanEdit.Value)
        if (tok = "" || !RegExMatch(cid, "^\d+$")) {
            MsgBox("Enter Bot Token and numeric Channel ID first.", "Discord Remote", "Icon! 0x40000")
            return
        }
        SetDiscordRemotePref("remote_bot_token", tok, false)
        SetDiscordRemotePref("remote_channel_id", cid, false)
        try {
            SendDiscordRemoteReply("StockFisch Remote Control connected. Type ``!help`` for commands.", true)
            testBtn.ctrl.Value := "Sent!"
            SetTimer((*) => (IsObject(g_DiscordRemote.panel) ? (testBtn.ctrl.Value := "Test Bot") : 0), -1500)
        } catch as err {
            MsgBox("Bot test failed: " err.Message "`n`nCheck Bot Token, Channel ID, and Send Messages permission.", "Discord Remote Error", "Iconx 0x40000")
        }
    }

    CloseRemote(*) {
        g_DiscordRemote.statusCtrl := 0
        g_DiscordRemote.panel := 0
        g.Destroy()
    }

    saveBtn.OnEvent("Click", (*) => SaveRemote())
    testBtn.OnEvent("Click", (*) => TestRemote())
    closeBtn.OnEvent("Click", CloseRemote)
    g.OnEvent("Close", CloseRemote)

    ApplyMaterialControlThemes(g, pal)
    g.Show("w440 h390")
    ClearGuiInputFocus(g, remoteFocusSink, true)
    ApplyStreamproofToHwnd(g.Hwnd)
    g_DiscordRemote.panel := g
}
