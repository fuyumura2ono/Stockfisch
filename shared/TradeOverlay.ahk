; ============================================================================
;  StockFisch — Live Fisch Trade W/F/L Overlay (100% Read-Only)
;  SPDX-License-Identifier: AGPL-3.0-only
;
;  Reads open Roblox Fisch Trade UI (hud/safezone/Trade) via PROCESS_VM_READ,
;  fetches live item values & demand from game.guide/fisch-value-list (cached
;  locally every 30 min), and draws per-slot value/demand pills plus a top
;  WIN / FAIR / LOSS summary banner.
; ============================================================================
#Requires AutoHotkey v2.0

global TRADE_VALUES_URL := "https://www.game.guide/fisch-value-list"
global TRADE_VALUES_CACHE_PATH := APPDATA_DIR "\trade_values_cache.json"
global TRADE_VALUES_CUSTOM_PATH := APPDATA_DIR "\trade_values_custom.json"
global TRADE_VALUES_TTL_SEC := 1800
global TRADE_OVERLAY_TICK_MS := 66

global g_TradeOverlay := {
    enabled: false,
    gui: 0,
    values: Map(),
    demandFetched: Map(),
    fetching: false,
    loadedAt: 0,
    itemCount: 0,
    statusNote: "Loading values...",
    req: 0,
    autoNote: "",
    autoPhase: "IDLE",
    autoSig: "",
    autoSigSince: 0,
    autoLastClickAt: 0,
    autoLastPopupClickAt: 0,
    autoLoggedSig: ""
}

IsAutoTraderEnabled() {
    global USERPREFS
    return USERPREFS.Has("auto_trader_enabled") && USERPREFS["auto_trader_enabled"] ? true : false
}

GetAutoTraderMinProfitPct() {
    global USERPREFS
    if (USERPREFS.Has("auto_trader_min_profit_pct")) {
        v := USERPREFS["auto_trader_min_profit_pct"]
        if (IsNumber(v))
            return Max(-50.0, Min(500.0, Float(v)))
    }
    return 10.0
}

IsAutoTraderAcceptRequestsEnabled() {
    global USERPREFS
    return !USERPREFS.Has("auto_trader_accept_requests") || USERPREFS["auto_trader_accept_requests"] ? true : false
}

SetAutoTraderSettings(enabled, minProfitPct, acceptReqs := 1) {
    global USERPREFS, SETTINGS
    en := enabled ? 1 : 0
    mp := IsNumber(minProfitPct) ? Max(-50.0, Min(500.0, Round(Float(minProfitPct), 1))) : 10.0
    ar := acceptReqs ? 1 : 0
    USERPREFS["auto_trader_enabled"] := en
    USERPREFS["auto_trader_min_profit_pct"] := mp
    USERPREFS["auto_trader_accept_requests"] := ar
    SETTINGS["user"]["auto_trader_enabled"] := en
    SETTINGS["user"]["auto_trader_min_profit_pct"] := mp
    SETTINGS["user"]["auto_trader_accept_requests"] := ar
    if (en && !IsTradeOverlayEnabled())
        SetTradeOverlayEnabled(true)
    else
        SaveSettingsFile()
}

IsTradeOverlayEnabled() {
    global USERPREFS
    return USERPREFS.Has("trade_overlay_enabled") && USERPREFS["trade_overlay_enabled"] ? true : false
}

SetTradeOverlayEnabled(enabled) {
    global USERPREFS, SETTINGS
    val := enabled ? 1 : 0
    USERPREFS["trade_overlay_enabled"] := val
    SETTINGS["user"]["trade_overlay_enabled"] := val
    SaveSettingsFile()
    if (val)
        StartTradeOverlay()
    else
        StopTradeOverlay()
}

StartTradeOverlay() {
    global g_TradeOverlay, TRADE_OVERLAY_TICK_MS
    g_TradeOverlay.enabled := true
    LoadTradeValuesCache()
    EnsureTradeValuesFresh()
    EnsureTradeOverlayGui()
    SetTimer(UpdateTradeOverlay, TRADE_OVERLAY_TICK_MS)
}

StopTradeOverlay() {
    global g_TradeOverlay
    g_TradeOverlay.enabled := false
    SetTimer(UpdateTradeOverlay, 0)
    HideTradeOverlayGui()
}

EnsureTradeOverlayGui() {
    global g_TradeOverlay
    if (IsObject(g_TradeOverlay.gui))
        return
    ov := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 +E0x80000 -DPIScale")
    ov.Show("NoActivate x-9999 y-9999 w100 h100")
    ov.Hide()
    ApplyStreamproofToHwnd(ov.Hwnd)
    g_TradeOverlay.gui := ov
}

HideTradeOverlayGui() {
    global g_TradeOverlay
    if (IsObject(g_TradeOverlay.gui))
        try g_TradeOverlay.gui.Hide()
}

; ============================================================================
;  VALUE PARSING, CACHE & LIVE FETCH
; ============================================================================

NormalizeTradeItemName(name) {
    s := Trim(String(name))
    s := StrReplace(s, Chr(0x2019), "'")
    s := StrReplace(s, Chr(0x2018), "'")
    s := StrReplace(s, Chr(0x201C), '"')
    s := StrReplace(s, Chr(0x201D), '"')
    s := StrReplace(s, "&#x27;", "'")
    s := StrReplace(s, "&amp;", "&")
    s := StrReplace(s, "&quot;", '"')
    s := RegExReplace(s, "\s+", " ")
    return StrLower(Trim(s))
}

ParseSingleTradeNumber(tok) {
    s := StrUpper(Trim(StrReplace(String(tok), ",", "")))
    if (!RegExMatch(s, "^(\d+(?:\.\d+)?)([KMBT])?$", &m))
        return -1.0
    n := Float(m[1])
    suf := m[2]
    if (suf = "K")
        n *= 1000.0
    else if (suf = "M")
        n *= 1000000.0
    else if (suf = "B")
        n *= 1000000000.0
    else if (suf = "T")
        n *= 1000000000000.0
    return n
}

ParseTradeValueText(raw) {
    s := Trim(String(raw))
    up := StrUpper(s)
    if (s = "" || up = "N/A" || up = "NONE" || InStr(up, "NO ") = 1)
        return { priced: false, oc: false, num: 0.0, display: "?" }
    if (InStr(up, "O/C"))
        return { priced: false, oc: true, num: 0.0, display: "O/C" }

    ; Range like "70M-80M" -> midpoint for W/F/L math, keep original text for display
    if (RegExMatch(up, "^([0-9.,]+[KMBT]?)\s*[-–]\s*([0-9.,]+[KMBT]?)$", &rm)) {
        lo := ParseSingleTradeNumber(rm[1])
        hi := ParseSingleTradeNumber(rm[2])
        if (lo >= 0 && hi >= 0)
            return { priced: true, oc: false, num: (lo + hi) * 0.5, display: s }
    }

    val := ParseSingleTradeNumber(up)
    if (val >= 0)
        return { priced: true, oc: false, num: val, display: s }
    return { priced: false, oc: false, num: 0.0, display: "?" }
}

FormatTradeCompactValue(num) {
    n := Abs(Float(num))
    sign := (num < 0) ? "-" : ""
    if (n >= 1000000000.0)
        return sign RegExReplace(Format("{:.2f}", n / 1000000000.0), "\.?0+$", "") "B"
    if (n >= 1000000.0)
        return sign RegExReplace(Format("{:.2f}", n / 1000000.0), "\.?0+$", "") "M"
    if (n >= 1000.0)
        return sign RegExReplace(Format("{:.1f}", n / 1000.0), "\.?0+$", "") "K"
    return sign Round(n)
}

ShortDemandLabel(verdict) {
    v := StrLower(Trim(String(verdict)))
    if (v = "")
        return ""
    if (InStr(v, "very high") || InStr(v, "extreme"))
        return "V.High"
    if (InStr(v, "high") || InStr(v, "buyers") || InStr(v, "wanted"))
        return "High"
    if (InStr(v, "medium") || InStr(v, "balanced") || InStr(v, "fair") || InStr(v, "decent"))
        return "Med"
    if (InStr(v, "very low"))
        return "V.Low"
    if (InStr(v, "low") || InStr(v, "sellers") || InStr(v, "poor"))
        return "Low"
    return SubStr(Trim(verdict), 1, 7)
}

ShortTrendSymbol(stability) {
    s := StrLower(Trim(String(stability)))
    if (InStr(s, "ris") || InStr(s, "up") || InStr(s, "overpay") || InStr(s, "hype"))
        return " ↑"
    if (InStr(s, "drop") || InStr(s, "fall") || InStr(s, "down") || InStr(s, "underpay"))
        return " ↓"
    return ""
}

DemandColorRgb(demand, trend := "") {
    d := StrLower(demand)
    t := StrLower(trend)
    if (InStr(d, "high") || InStr(t, "ris"))
        return 0x4ADE80
    if (InStr(d, "low") || InStr(d, "sellers") || InStr(t, "drop") || InStr(t, "fall"))
        return 0xF87171
    if (InStr(d, "med") || InStr(d, "fair"))
        return 0x38BDF8
    return 0x94A3B8
}

ParseGameGuideItemMeta(html) {
    dem := "", trend := ""
    if (RegExMatch(html, "i)Demand:\s*([A-Za-z0-9/ +-]+?)\.(?:\s*Stability:\s*([A-Za-z0-9 +-]+?)\.)?", &m)) {
        dem := ShortDemandLabel(m[1])
        trend := (m.Count >= 2) ? Trim(m[2]) : ""
    } else if (RegExMatch(html, '<div class="cos-d2-verdict">([^<]+)</div>', &vm)) {
        dem := ShortDemandLabel(vm[1])
    }
    return { demand: dem, trend: trend }
}

; Parses both the 1,500+ item RSC list AND the featured HTML cards (Hub + live demand)
; from game.guide/fisch-value-list. Returns a Map of normalizedName -> { name, val, demand, trend, slug }.
ParseGameGuideFischHtml(html) {
    items := Map()
    if (StrLen(html) < 2000)
        return items

    ; 1. Embedded RSC complete value list (escaped JSON inside self.__next_f.push)
    pos := 1
    rscPattern := '\\"li\\",\\"([a-z0-9-]+-value-fisch)\\",\{.{0,500}?\\"children\\":\\"([^"\\]+)\\"\}\],\[\\"\$\\",\\"span\\",null,\{.{0,240}?\\"children\\":\\"([^"\\]+)\\"\}\]'
    while (pos := RegExMatch(html, rscPattern, &m, pos)) {
        slug := m[1]
        nm := m[2]
        valStr := m[3]
        key := NormalizeTradeItemName(nm)
        if (key != "") {
            items[key] := { name: nm, val: valStr, demand: "", trend: "", slug: slug }
        }
        pos += StrLen(m[0])
    }

    ; 2. Featured HTML cards (Hub value + live trader demand verdict; overrides RSC list)
    pos := 1
    cardPattern := '<div class="cos-d2-name">([^<]+)</div>([\s\S]{1,1800}?)<div class="cos-d2-verdict">([^<]+)</div>'
    while (pos := RegExMatch(html, cardPattern, &cm, pos)) {
        nm := cm[1]
        body := cm[2]
        dem := ShortDemandLabel(cm[3])
        hubVal := ""
        if (RegExMatch(body, 'data-vs-on="hub"[^>]*><div class="cos-d2-price"[^>]*>(?:<span[^>]*>)?([^<]+)', &hm))
            hubVal := Trim(hm[1])
        key := NormalizeTradeItemName(nm)
        if (key != "") {
            prevVal := items.Has(key) ? items[key].val : ""
            prevSlug := items.Has(key) ? items[key].slug : ""
            useVal := (hubVal != "" && !InStr(StrLower(hubVal), "no ")) ? hubVal : prevVal
            items[key] := { name: nm, val: useVal, demand: dem, trend: "", slug: prevSlug }
        }
        pos += StrLen(cm[0])
    }

    return items
}

ApplyCustomTradeOverrides(items) {
    global TRADE_VALUES_CUSTOM_PATH
    if (!FileExist(TRADE_VALUES_CUSTOM_PATH))
        return
    try {
        raw := FileRead(TRADE_VALUES_CUSTOM_PATH, "UTF-8")
        obj := JSON.Load(raw)
        if (!(obj is Map))
            return
        for k, v in obj {
            key := NormalizeTradeItemName(k)
            if (key = "")
                continue
            if (v is Map) {
                valStr := v.Has("val") ? String(v["val"]) : ""
                dem := v.Has("demand") ? String(v["demand"]) : ""
                tr := v.Has("trend") ? String(v["trend"]) : ""
                items[key] := { name: k, val: valStr, demand: dem, trend: tr, slug: "" }
            } else {
                items[key] := { name: k, val: String(v), demand: "", trend: "", slug: "" }
            }
        }
    } catch {
    }
}

LoadTradeValuesCache() {
    global g_TradeOverlay, TRADE_VALUES_CACHE_PATH
    if (!FileExist(TRADE_VALUES_CACHE_PATH))
        return false
    try {
        raw := FileRead(TRADE_VALUES_CACHE_PATH, "UTF-8")
        obj := JSON.Load(raw)
        if (!(obj is Map) || !obj.Has("items") || !(obj["items"] is Map) || !obj.Has("ver") || Integer(obj["ver"]) < 2)
            return false
        loaded := Map()
        for k, entry in obj["items"] {
            if (entry is Map) {
                loaded[k] := {
                    name: entry.Has("n") ? String(entry["n"]) : k,
                    val: entry.Has("v") ? String(entry["v"]) : "",
                    demand: entry.Has("d") ? String(entry["d"]) : "",
                    trend: entry.Has("t") ? String(entry["t"]) : "",
                    slug: entry.Has("s") ? String(entry["s"]) : ""
                }
            }
        }
        ApplyCustomTradeOverrides(loaded)
        g_TradeOverlay.values := loaded
        g_TradeOverlay.itemCount := loaded.Count
        g_TradeOverlay.loadedAt := obj.Has("ts") ? Integer(obj["ts"]) : 0
        g_TradeOverlay.statusNote := loaded.Count " items"
        return loaded.Count > 0
    } catch {
        return false
    }
}

SaveTradeValuesCache(items) {
    global TRADE_VALUES_CACHE_PATH, APPDATA_DIR
    try {
        if (!DirExist(APPDATA_DIR))
            DirCreate(APPDATA_DIR)
        ser := Map()
        for k, e in items {
            ser[k] := Map("n", e.name, "v", e.val, "d", e.demand, "t", e.trend, "s", e.slug)
        }
        payload := Map("ver", 2, "ts", DateDiff(A_NowUTC, "19700101000000", "Seconds"), "items", ser)
        txt := JSON.Dump(payload)
        f := FileOpen(TRADE_VALUES_CACHE_PATH, "w", "UTF-8-RAW")
        if (f) {
            f.Write(txt)
            f.Close()
        }
    } catch {
    }
}

EnsureTradeValuesFresh() {
    global g_TradeOverlay, TRADE_VALUES_URL, TRADE_VALUES_TTL_SEC
    if (g_TradeOverlay.fetching)
        return
    nowUnix := DateDiff(A_NowUTC, "19700101000000", "Seconds")
    if (g_TradeOverlay.itemCount > 0 && (nowUnix - g_TradeOverlay.loadedAt) < TRADE_VALUES_TTL_SEC)
        return

    g_TradeOverlay.fetching := true
    if (g_TradeOverlay.itemCount = 0)
        g_TradeOverlay.statusNote := "Fetching values..."

    try {
        g_TradeOverlay.req := DownloadAsync(TRADE_VALUES_URL, , OnTradeValuesFetched)
    } catch {
        g_TradeOverlay.fetching := false
        if (g_TradeOverlay.itemCount = 0)
            g_TradeOverlay.statusNote := "Fetch failed"
    }
}

OnTradeValuesFetched(whrOrErr) {
    global g_TradeOverlay
    g_TradeOverlay.fetching := false
    g_TradeOverlay.req := 0
    if (whrOrErr is Error) {
        if (g_TradeOverlay.itemCount = 0)
            g_TradeOverlay.statusNote := "Offline"
        return
    }
    try {
        html := whrOrErr.ResponseText
        parsed := ParseGameGuideFischHtml(html)
        if (parsed.Count > 50) {
            SaveTradeValuesCache(parsed)
            ApplyCustomTradeOverrides(parsed)
            g_TradeOverlay.values := parsed
            g_TradeOverlay.itemCount := parsed.Count
            g_TradeOverlay.loadedAt := DateDiff(A_NowUTC, "19700101000000", "Seconds")
            g_TradeOverlay.statusNote := parsed.Count " items"
        }
    } catch {
    }
}

FetchItemDemandAsync(key) {
    global g_TradeOverlay
    if (key = "" || !g_TradeOverlay.values.Has(key) || g_TradeOverlay.demandFetched.Has(key))
        return
    entry := g_TradeOverlay.values[key]
    if (entry.demand != "" || entry.slug = "")
        return
    g_TradeOverlay.demandFetched[key] := "pending"
    url := "https://www.game.guide/" entry.slug
    try {
        DownloadAsync(url, , (whrOrErr) => _OnItemDemandFetched(key, whrOrErr))
    } catch {
        g_TradeOverlay.demandFetched[key] := "done"
    }
}

_OnItemDemandFetched(key, whrOrErr) {
    global g_TradeOverlay
    g_TradeOverlay.demandFetched[key] := "done"
    if (whrOrErr is Error || !g_TradeOverlay.values.Has(key))
        return
    try {
        meta := ParseGameGuideItemMeta(whrOrErr.ResponseText)
        if (meta.demand != "") {
            entry := g_TradeOverlay.values[key]
            entry.demand := meta.demand
            entry.trend := meta.trend
            SaveTradeValuesCache(g_TradeOverlay.values)
        }
    } catch {
    }
}

LookupTradeItemValue(itemName, qty := 1) {
    global g_TradeOverlay
    q := Max(1, Integer(qty))
    key := NormalizeTradeItemName(itemName)
    matchedKey := ""
    entry := ""
    if (g_TradeOverlay.values.Has(key)) {
        matchedKey := key
        entry := g_TradeOverlay.values[key]
    } else {
        ; Strip leading mutation/enchant prefixes like "Shiny ", "Sparkling ", "Big "
        words := StrSplit(key, " ")
        if (words.Length >= 2) {
            Loop Min(2, words.Length - 1) {
                sub := ""
                idx := A_Index + 1
                while (idx <= words.Length) {
                    sub .= (sub != "" ? " " : "") words[idx]
                    idx += 1
                }
                if (g_TradeOverlay.values.Has(sub)) {
                    matchedKey := sub
                    entry := g_TradeOverlay.values[sub]
                    break
                }
            }
        }
    }

    if (!IsObject(entry)) {
        return {
            found: false,
            priced: false,
            oc: false,
            unitVal: 0.0,
            totalVal: 0.0,
            qty: q,
            demand: "",
            trend: "",
            demandLabel: "",
            demandRgb: 0x94A3B8,
            label: "?"
        }
    }

    if (entry.demand = "" && entry.slug != "")
        FetchItemDemandAsync(matchedKey)

    pv := ParseTradeValueText(entry.val)
    total := pv.priced ? (pv.num * q) : 0.0
    lbl := pv.oc ? "O/C" : (pv.priced ? (q > 1 ? FormatTradeCompactValue(total) " (" q "x)" : pv.display) : "?")
    demLbl := (entry.demand != "") ? (entry.demand ShortTrendSymbol(entry.trend)) : ""
    return {
        found: true,
        priced: pv.priced,
        oc: pv.oc,
        unitVal: pv.num,
        totalVal: total,
        qty: q,
        demand: entry.demand,
        trend: entry.trend,
        demandLabel: demLbl,
        demandRgb: DemandColorRgb(entry.demand, entry.trend),
        label: lbl
    }
}

EvaluateTradeWfl(yourSlots, theirSlots) {
    yourTotal := 0.0, yourOC := 0, yourUnk := 0
    for s in yourSlots {
        if (s.info.priced)
            yourTotal += s.info.totalVal
        else if (s.info.oc)
            yourOC += s.qty
        else
            yourUnk += s.qty
    }

    theirTotal := 0.0, theirOC := 0, theirUnk := 0
    for s in theirSlots {
        if (s.info.priced)
            theirTotal += s.info.totalVal
        else if (s.info.oc)
            theirOC += s.qty
        else
            theirUnk += s.qty
    }

    diff := theirTotal - yourTotal
    hasCaveat := (yourOC > 0 || theirOC > 0 || yourUnk > 0 || theirUnk > 0)
    verdict := "WAITING"
    rgb := 0x94A3B8
    pctText := ""

    if (yourSlots.Length = 0 && theirSlots.Length = 0) {
        verdict := "ADD ITEMS"
    } else if (yourTotal <= 0 && theirTotal <= 0) {
        verdict := (yourOC > 0 || theirOC > 0) ? "O/C ONLY" : "UNPRICED"
        rgb := 0xF59E0B
    } else if (yourTotal <= 0 && theirTotal > 0) {
        verdict := "FREE WIN"
        rgb := 0x4ADE80
    } else if (theirTotal <= 0 && yourTotal > 0) {
        verdict := "LOSS"
        rgb := 0xF87171
    } else {
        pct := (diff / yourTotal) * 100.0
        pctSign := (pct >= 0) ? "+" : ""
        pctText := " (" pctSign Round(pct) "%)"
        if (pct >= 5.0) {
            verdict := "WIN"
            rgb := 0x4ADE80
        } else if (pct <= -5.0) {
            verdict := "LOSS"
            rgb := 0xF87171
        } else {
            verdict := "FAIR"
            rgb := 0x38BDF8
        }
    }

    if (hasCaveat && (verdict = "WIN" || verdict = "FAIR" || verdict = "LOSS"))
        verdict .= "*"

    return {
        yourTotal: yourTotal,
        theirTotal: theirTotal,
        yourOC: yourOC,
        theirOC: theirOC,
        yourUnk: yourUnk,
        theirUnk: theirUnk,
        diff: diff,
        verdict: verdict,
        pctText: pctText,
        hasCaveat: hasCaveat,
        rgb: rgb
    }
}

; ============================================================================
;  READ-ONLY ROBLOX TRADE GUI READER (hud/safezone/Trade)
; ============================================================================

_TradeVis(addr) {
    global OFFSETS
    return OFFSETS.Has("FrameVisible") ? (ReadByte(addr + OFFSETS["FrameVisible"]) != 0) : true
}

_TradeBounds(addr) {
    global OFFSETS
    pxOff := OFFSETS.Has("GuiObjectAbsolutePosition") ? OFFSETS["GuiObjectAbsolutePosition"] : (OFFSETS.Has("AbsolutePosition") ? OFFSETS["AbsolutePosition"] : 0)
    szOff := OFFSETS.Has("GuiObjectAbsoluteSize") ? OFFSETS["GuiObjectAbsoluteSize"] : (OFFSETS.Has("AbsoluteSize") ? OFFSETS["AbsoluteSize"] : 0)
    if (!pxOff || !szOff)
        return 0
    bx := ReadFloat(addr + pxOff)
    by := ReadFloat(addr + pxOff + 4)
    bw := ReadFloat(addr + szOff)
    bh := ReadFloat(addr + szOff + 4)
    if (bw <= 2 || bh <= 2 || Abs(bx) > 50000 || Abs(by) > 50000)
        return 0
    return { x: bx, y: by, w: bw, h: bh }
}

_TradeReadChildren(instanceAddr, maxKids := 4000) {
    global OFFSETS
    children := []
    listPtr := ReadPointer(instanceAddr + (OFFSETS["Children"] + 0))
    if (!listPtr)
        return children
    arrayStart := ReadPointer(listPtr)
    arrayEnd := ReadPointer(listPtr + 8)
    if (!arrayStart || !arrayEnd || arrayEnd <= arrayStart)
        return children
    numChildren := (arrayEnd - arrayStart) // 0x10
    if (numChildren <= 0 || numChildren > maxKids)
        return children
    entries := ReadBytes(arrayStart, numChildren * 0x10)
    Loop numChildren {
        off := (A_Index - 1) * 0x10
        childPtr := entries ? NumGet(entries, off, "UPtr") : ReadPointer(arrayStart + off)
        if (childPtr)
            children.Push(childPtr)
    }
    return children
}

_ReadTradeSideSlots(offerFrame, drawPills := true) {
    out := []
    if (!offerFrame)
        return out
    listFrame := FindChildByName(offerFrame, "List")
    scroll := listFrame ? FindChildByName(listFrame, "ScrollingFrame") : 0
    if (!scroll)
        return out
    scrollVis := drawPills && _TradeVis(scroll)
    clip := scrollVis ? _TradeBounds(scroll) : 0

    for ch in _TradeReadChildren(scroll, 500) {
        nm := ReadInstanceName(ch)
        if (nm = "_add" || nm = "" || nm = "<null>")
            continue
        cls := ReadClassName(ch)
        if (cls != "ImageButton" && cls != "Frame" && cls != "TextButton")
            continue
        if (!_TradeVis(ch))
            continue
        b := _TradeBounds(ch)
        if (!IsObject(b))
            continue
        lblNode := FindChildByName(ch, "Label")
        if (!lblNode)
            continue
        itemName := Trim(RegExReplace(ReadGuiText(lblNode), "[\r\n]+", " "))
        if (itemName = "" || itemName = "+")
            continue

        qty := 1
        stackNode := FindChildByName(ch, "Stack")
        if (stackNode) {
            stTxt := Trim(ReadGuiText(stackNode))
            if (RegExMatch(stTxt, "i)x\s*(\d+)", &qm))
                qty := Max(1, Integer(qm[1]))
        }

        visibleInList := scrollVis
        if (visibleInList && IsObject(clip)) {
            cy := b.y + b.h * 0.5
            if (cy < clip.y - 4 || cy > clip.y + clip.h + 4)
                visibleInList := false
        }

        out.Push({
            name: itemName,
            qty: qty,
            rect: b,
            visible: visibleInList,
            info: LookupTradeItemValue(itemName, qty)
        })
    }
    return out
}

_ReadSlotItemName(slotAddr) {
    for nm in ["Label", "ItemName", "Title", "Name"] {
        node := FindChildByName(slotAddr, nm)
        if (node) {
            txt := Trim(RegExReplace(ReadGuiText(node), "[\r\n]+", " "))
            if (txt != "" && txt != "+" && txt != "-" && !(txt ~= "i)^x\d+$"))
                return txt
        }
    }
    for sub in _TradeReadChildren(slotAddr, 24) {
        if (ReadClassName(sub) != "TextLabel")
            continue
        if (!_TradeVis(sub))
            continue
        txt := Trim(RegExReplace(ReadGuiText(sub), "[\r\n]+", " "))
        if (txt != "" && txt != "+" && txt != "-" && !(txt ~= "i)^x\d+$"))
            return txt
    }
    return ""
}

; Reads ONLY on-screen visible tiles inside the "+" item picker (Offerables) so
; scrolling stays fast even with 2,000+ inventory items.
_ReadTradePickerSlots(yourFrame, &isOpen) {
    out := []
    isOpen := false
    if (!yourFrame)
        return out
    listFrame := FindChildByName(yourFrame, "List")
    offFrame := listFrame ? FindChildByName(listFrame, "Offerables") : 0
    if (!offFrame || !_TradeVis(offFrame))
        return out
    isOpen := true
    clip := _TradeBounds(offFrame)
    if (!IsObject(clip))
        return out

    for ch in _TradeReadChildren(offFrame, 12000) {
        nm := ReadInstanceName(ch)
        if (nm = "_rem" || nm = "_add" || nm = "UIGridLayout" || nm = "UIListLayout" || nm = "UIPadding")
            continue
        if (!_TradeVis(ch))
            continue
        b := _TradeBounds(ch)
        if (!IsObject(b))
            continue
        cy := b.y + b.h * 0.5
        if (cy < clip.y - 4 || cy > clip.y + clip.h + 4)
            continue
        cx := b.x + b.w * 0.5
        if (cx < clip.x - 4 || cx > clip.x + clip.w + 4)
            continue
        cls := ReadClassName(ch)
        if (cls != "ImageButton" && cls != "Frame" && cls != "TextButton")
            continue
        itemName := _ReadSlotItemName(ch)
        if (itemName = "")
            continue

        out.Push({
            name: itemName,
            qty: 1,
            rect: b,
            visible: true,
            info: LookupTradeItemValue(itemName, 1)
        })
        if (out.Length >= 32)
            break
    }
    return out
}

IsAcceptableTradeDemand(demand, trend := "") {
    d := StrLower(Trim(String(demand)))
    t := StrLower(Trim(String(trend)))
    if (InStr(t, "drop") || InStr(t, "fall") || InStr(t, "down"))
        return false
    return (d = "med" || d = "medium" || d = "high" || d = "v.high" || d = "very high")
}

; Strict Auto Trader decision engine:
; - Every item in Their Offer must be priced (no "?" or "O/C") and Med/High demand (not Dropping).
; - Every item in Your Offer must be priced (no "?" or "O/C") so we never give away unpriced items.
; - Their total must beat Your total by >= minProfitPct% (default +10%).
; Returns { action: "WAIT"|"ACCEPT"|"DECLINE", reason: string }
EvaluateAutoTradeDecision(tr, wfl, minProfitPct := 10.0) {
    global g_TradeOverlay
    if (tr.theirSlots.Length = 0)
        return { action: "DECLINE", reason: "Empty offer" }

    ; Wait only while a Their Offer item's live demand page is actively in-flight
    for s in tr.theirSlots {
        if (s.info.found && s.info.demand = "") {
            key := NormalizeTradeItemName(s.name)
            if (g_TradeOverlay.demandFetched.Has(key) && g_TradeOverlay.demandFetched[key] = "pending")
                return { action: "WAIT", reason: "Loading demand..." }
        }
    }

    if (wfl.yourOC > 0 || wfl.yourUnk > 0)
        return { action: "DECLINE", reason: "Your offer has unpriced/OC" }
    if (wfl.theirOC > 0 || wfl.theirUnk > 0)
        return { action: "DECLINE", reason: "Their offer has unpriced/OC" }

    for s in tr.theirSlots {
        if (!IsAcceptableTradeDemand(s.info.demand, s.info.trend)) {
            badTag := (s.info.demand != "") ? s.info.demand : "No demand"
            if (InStr(StrLower(s.info.trend), "drop") || InStr(StrLower(s.info.trend), "fall"))
                badTag .= " Dropping"
            return { action: "DECLINE", reason: badTag ": " SubStr(s.name, 1, 18) }
        }
    }

    if (wfl.yourTotal <= 0 && wfl.theirTotal > 0)
        return { action: "ACCEPT", reason: "Free win (Med/High)" }

    if (wfl.yourTotal <= 0)
        return { action: "DECLINE", reason: "Zero value" }

    pct := ((wfl.theirTotal - wfl.yourTotal) / wfl.yourTotal) * 100.0
    if (pct >= minProfitPct)
        return { action: "ACCEPT", reason: "+" Round(pct) "% >= +" Round(minProfitPct) "%" }

    sign := (pct >= 0) ? "+" : ""
    return { action: "DECLINE", reason: sign Round(pct) "% < +" Round(minProfitPct) "%" }
}

_BuildTradeOfferSig(tr) {
    sig := "Y:"
    for s in tr.yourSlots
        sig .= s.name "x" s.qty "|"
    sig .= "T:"
    for s in tr.theirSlots
        sig .= s.name "x" s.qty "|"
    return sig
}

_TradeClickGuiRect(rect, wx, wy) {
    if (!IsObject(rect) || rect.w <= 4 || rect.h <= 4)
        return false
    cx := Round(wx + rect.x + rect.w * 0.5)
    cy := Round(wy + rect.y + rect.h * 0.5)
    CoordMode("Mouse", "Screen")
    MouseMove(cx + 2, cy, 0)
    Sleep(30)
    MouseMove(cx, cy, 0)
    Sleep(35)
    Click("Left Down")
    Sleep(45)
    Click("Left Up")
    return true
}

_StripRichText(s) {
    return Trim(RegExReplace(RegExReplace(String(s), "<[^>]+>", ""), "[\r\n]+", " "))
}

_TryAcceptIncomingTradePopup(wx, wy) {
    global g_TradeOverlay
    if (!IsAutoTraderAcceptRequestsEnabled())
        return false
    now := A_TickCount
    if ((now - g_TradeOverlay.autoLastPopupClickAt) < 2500)
        return false

    pg := FindPlayerGui()
    hud := pg ? FindChildByName(pg, "hud") : 0
    safe := hud ? FindChildByName(hud, "safezone") : 0
    bodyAnn := safe ? FindChildByName(safe, "bodyannouncements") : 0
    offer := bodyAnn ? FindChildByName(bodyAnn, "offer") : 0
    if (!offer || !_TradeVis(offer))
        return false

    ; Confirm this announcement is actually a Trade Request (not a gift/other prompt)
    titleNode := FindChildByName(offer, "title")
    qNode := FindChildByName(offer, "question")
    titleTxt := titleNode ? StrLower(_StripRichText(ReadGuiText(titleNode))) : ""
    qTxt := qNode ? StrLower(_StripRichText(ReadGuiText(qNode))) : ""
    if (!InStr(titleTxt, "trade") && !InStr(qTxt, "trade"))
        return false

    ; Find the [Yes] button inside offer (handles RichText tags, TextButton, or ImageButton)
    yesRect := _FindOfferYesButton(offer, 0)
    if (!IsObject(yesRect)) {
        ; Geometry fallback from offer/question bounds ([Yes] is always left button below question)
        oRect := _TradeBounds(offer)
        qRect := qNode ? _TradeBounds(qNode) : 0
        if (IsObject(oRect) && IsObject(qRect))
            yesRect := { x: oRect.x + oRect.w * 0.05, y: qRect.y + qRect.h + 6, w: oRect.w * 0.42, h: 28 }
    }
    if (!IsObject(yesRect))
        return false

    g_TradeOverlay.autoLastPopupClickAt := now
    _TradeClickGuiRect(yesRect, wx, wy)
    return true
}

_FindOfferYesButton(node, depth) {
    if (depth > 4)
        return 0
    leftmostBtn := 0
    for ch in _TradeReadChildren(node, 40) {
        cls := ReadClassName(ch)
        if (cls = "UICorner" || cls = "UIStroke" || cls = "UIGradient" || cls = "UIShadow" || cls = "UIPadding" || cls = "UIListLayout" || cls = "UIGridLayout" || cls = "LocalScript")
            continue
        if (cls != "Folder" && !_TradeVis(ch))
            continue

        nmLow := StrLower(ReadInstanceName(ch))
        if (cls = "TextButton" || cls = "ImageButton") {
            txtLow := StrLower(_StripRichText(ReadGuiText(ch)))
            if (txtLow = "") {
                for sub in _TradeReadChildren(ch, 10) {
                    if (ReadClassName(sub) = "TextLabel") {
                        txtLow := StrLower(_StripRichText(ReadGuiText(sub)))
                        if (txtLow != "")
                            break
                    }
                }
            }
            b := _TradeBounds(ch)
            if (IsObject(b)) {
                if (txtLow ~= "^\[?\s*(yes|accept)\s*\]?$" || nmLow = "yes" || nmLow = "accept" || nmLow = "confirm")
                    return b
                if (!IsObject(leftmostBtn) || b.x < leftmostBtn.x)
                    leftmostBtn := b
            }
        } else if (cls = "Frame" || cls = "Folder" || cls = "CanvasGroup") {
            found := _FindOfferYesButton(ch, depth + 1)
            if (IsObject(found))
                return found
        }
    }
    return leftmostBtn
}

TickAutoTrader(tr, wfl, wx, wy) {
    global g_TradeOverlay
    if (!IsAutoTraderEnabled()) {
        g_TradeOverlay.autoNote := ""
        return
    }
    if (tr.pickerOpen) {
        g_TradeOverlay.autoNote := "AUTO: Paused (picker open)"
        return
    }

    now := A_TickCount
    sig := _BuildTradeOfferSig(tr)
    if (sig != g_TradeOverlay.autoSig) {
        g_TradeOverlay.autoSig := sig
        g_TradeOverlay.autoSigSince := now
    }

    minPct := GetAutoTraderMinProfitPct()
    dec := EvaluateAutoTradeDecision(tr, wfl, minPct)
    isAlreadyReady := (StrLower(tr.readyLabel) = "unready" || tr.readyLabel ~= "\d")

    ; Anti-swap guard: if we already clicked Ready and offer changed to invalid/bad, immediately Unready/Cancel!
    if (isAlreadyReady) {
        if (dec.action = "DECLINE") {
            g_TradeOverlay.autoNote := "AUTO SWAP GUARD: " dec.reason
            if ((now - g_TradeOverlay.autoLastClickAt) >= 450) {
                g_TradeOverlay.autoLastClickAt := now
                if (IsObject(tr.cancelRect))
                    _TradeClickGuiRect(tr.cancelRect, wx, wy)
                else if (IsObject(tr.readyRect))
                    _TradeClickGuiRect(tr.readyRect, wx, wy)
            }
        } else {
            g_TradeOverlay.autoNote := "AUTO: Ready (" dec.reason ")"
        }
        return
    }

    ; Wait until the other player clicks Ready (Confirmed checkmark visible) before acting
    if (!tr.otherConfirmed) {
        g_TradeOverlay.autoNote := "AUTO +" Round(minPct) "%: Waiting for Ready (" dec.action ")"
        return
    }

    if (dec.action = "WAIT") {
        g_TradeOverlay.autoNote := "AUTO: " dec.reason
        return
    }

    ; Require offer to stay stable for 700ms (anti-swap) before clicking Ready, or 1200ms before Cancel
    stableMs := now - g_TradeOverlay.autoSigSince
    if (dec.action = "ACCEPT") {
        if (stableMs < 700) {
            g_TradeOverlay.autoNote := "AUTO: Verifying offer..."
            return
        }
        g_TradeOverlay.autoNote := "AUTO ACCEPT: " dec.reason
        if ((now - g_TradeOverlay.autoLastClickAt) >= 1200 && IsObject(tr.readyRect)) {
            g_TradeOverlay.autoLastClickAt := now
            _TradeClickGuiRect(tr.readyRect, wx, wy)
            _LogAutoTradeWebhook("ACCEPTED", tr, wfl, dec.reason)
        }
    } else if (dec.action = "DECLINE") {
        if (stableMs < 1200) {
            g_TradeOverlay.autoNote := "AUTO DECLINE in 1s: " dec.reason
            return
        }
        g_TradeOverlay.autoNote := "AUTO DECLINED: " dec.reason
        if ((now - g_TradeOverlay.autoLastClickAt) >= 1500 && IsObject(tr.cancelRect)) {
            g_TradeOverlay.autoLastClickAt := now
            _TradeClickGuiRect(tr.cancelRect, wx, wy)
            _LogAutoTradeWebhook("DECLINED", tr, wfl, dec.reason)
        }
    }
}

_LogAutoTradeWebhook(action, tr, wfl, reason) {
    global g_TradeOverlay
    sig := action "|" _BuildTradeOfferSig(tr)
    if (sig = g_TradeOverlay.autoLoggedSig)
        return
    g_TradeOverlay.autoLoggedSig := sig
    try {
        youList := "", themList := ""
        for s in tr.yourSlots
            youList .= (youList != "" ? ", " : "") s.name (s.qty > 1 ? " x" s.qty : "") " (" s.info.label ")"
        for s in tr.theirSlots
            themList .= (themList != "" ? ", " : "") s.name (s.qty > 1 ? " x" s.qty : "") " (" s.info.label (s.info.demandLabel != "" ? " " s.info.demandLabel : "") ")"
        color := (action = "ACCEPTED") ? 0x4ADE80 : 0xF87171
        desc := "**Reason:** " reason "`n"
            . "**You (" FormatTradeCompactValue(wfl.yourTotal) "):** " (youList != "" ? youList : "none") "`n"
            . "**Them (" FormatTradeCompactValue(wfl.theirTotal) "):** " (themList != "" ? themList : "none")
        SendInstantAlert("Auto Trader — " action, desc, color)
    } catch {
    }
}

OpenAutoTraderDialog(*) {
    global APPEARANCE
    pal := GetMaterialPalette(APPEARANCE)
    txtBg := "Background" pal.surface
    dlg := Gui("+AlwaysOnTop -MinimizeBox", "Auto Trader Settings")
    dlg.BackColor := pal.bg
    dlg.SetFont("s9 c" pal.text, UI_FONT)

    MaterialCard(dlg, 14, 14, 372, 238, "Auto Trader (Med/High Demand Only)", pal)

    enSw := MaterialSwitch(dlg, 28, 52, IsAutoTraderEnabled() ? 1 : 0, pal.surface, pal)
    dlg.AddText("x74 y48 w280 h18 +0x80 c" pal.text " " txtBg, "Enable Auto Trader").SetFont("s9 w600 q5", UI_FONT)
    dlg.AddText("x74 y65 w290 h16 +0x80 c" pal.subText " " txtBg, "Clicks Ready on good trades, Cancel on bad trades").SetFont("s8 norm q5", UI_FONT)

    reqSw := MaterialSwitch(dlg, 28, 96, IsAutoTraderAcceptRequestsEnabled() ? 1 : 0, pal.surface, pal)
    dlg.AddText("x74 y92 w280 h18 +0x80 c" pal.text " " txtBg, "Auto-Accept Incoming Trade Popups").SetFont("s9 w600 q5", UI_FONT)
    dlg.AddText("x74 y109 w290 h16 +0x80 c" pal.subText " " txtBg, "Accepts trade requests so values can be checked").SetFont("s8 norm q5", UI_FONT)

    dlg.AddText("x28 y144 w190 h20 +0x80 c" pal.text " " txtBg, "Minimum Profit Required (%):").SetFont("s9 w600 q5", UI_FONT)
    pctEdit := dlg.AddEdit("x228 y140 w74 h24 Number Background" pal.inputBg " c" pal.text, Round(GetAutoTraderMinProfitPct()))
    dlg.AddText("x308 y144 w40 h20 +0x80 c" pal.subText " " txtBg, "%").SetFont("s9 w600 q5", UI_FONT)

    dlg.AddText("x28 y176 w344 h62 c" pal.subText " " txtBg,
        "Safety guardrails always active:`n"
        . "• Rejects Low, Dropping, O/C, or unpriced (?) items.`n"
        . "• Waits for other player Ready + re-checks during 3s countdown.").SetFont("s8 norm q5", UI_FONT)

    saveBtn := button(dlg, "Save", 296, 264, {w: 90, h: 32, variant: "filled", textColor: pal.accentText, parentBg: pal.bg, fontSize: 9})
    saveBtn.OnEvent("Click", (*) => (
        SetAutoTraderSettings(enSw.Value, pctEdit.Value, reqSw.Value),
        dlg.Destroy()
    ))
    cancelBtn := button(dlg, "Cancel", 196, 264, {w: 90, h: 32, variant: "tonal", textColor: pal.text, parentBg: pal.bg, fontSize: 9})
    cancelBtn.OnEvent("Click", (*) => dlg.Destroy())

    dlg.Show("w400 h310")
}

ReadOpenFischTrade() {
    pg := FindPlayerGui()
    if (!pg)
        return 0
    hud := FindChildByName(pg, "hud")
    if (!hud)
        return 0
    safe := FindChildByName(hud, "safezone")
    if (!safe)
        return 0
    trade := FindChildByName(safe, "Trade")
    if (!trade || !_TradeVis(trade))
        return 0
    tRect := _TradeBounds(trade)
    if (!IsObject(tRect))
        return 0

    yourFrame := FindChildByName(trade, "PlayerOffer")
    theirFrame := FindChildByName(trade, "OtherOffer")
    optsFrame := FindChildByName(trade, "Options")
    rdyBtn := optsFrame ? FindChildByName(optsFrame, "Ready") : 0
    canBtn := optsFrame ? FindChildByName(optsFrame, "Cancel") : 0
    rdyLblNode := rdyBtn ? FindChildByName(rdyBtn, "Label") : 0
    rdyLabel := rdyLblNode ? Trim(ReadGuiText(rdyLblNode)) : ""
    othHdr := theirFrame ? FindChildByName(theirFrame, "Header") : 0
    othConf := othHdr ? FindChildByName(othHdr, "Confirmed") : 0
    otherConfirmed := (othConf && _TradeVis(othConf)) ? true : false

    pickerOpen := false
    pickerSlots := _ReadTradePickerSlots(yourFrame, &pickerOpen)
    return {
        rect: tRect,
        yourSlots: _ReadTradeSideSlots(yourFrame, !pickerOpen),
        theirSlots: _ReadTradeSideSlots(theirFrame, true),
        pickerSlots: pickerSlots,
        pickerOpen: pickerOpen,
        readyRect: rdyBtn ? _TradeBounds(rdyBtn) : 0,
        cancelRect: canBtn ? _TradeBounds(canBtn) : 0,
        readyLabel: rdyLabel,
        otherConfirmed: otherConfirmed
    }
}

; ============================================================================
;  GDI+ TRANSPARENT CLICK-THROUGH OVERLAY RENDERER
; ============================================================================

UpdateTradeOverlay() {
    global g_TradeOverlay, ROBLOX_INSTANCE

    if (!g_TradeOverlay.enabled || IsNoMemoryModeEnabled() || !IsMemoryReady() || !WinActive("ahk_exe " ROBLOX_INSTANCE)) {
        HideTradeOverlayGui()
        return
    }

    EnsureTradeValuesFresh()

    try {
        wx := 0, wy := 0, ww := 0, wh := 0
        WinGetClientPos(&wx, &wy, &ww, &wh, "ahk_exe " ROBLOX_INSTANCE)
        if (ww <= 100 || wh <= 100) {
            HideTradeOverlayGui()
            return
        }

        tr := ReadOpenFischTrade()
        if (!IsObject(tr)) {
            HideTradeOverlayGui()
            if (IsAutoTraderEnabled())
                _TryAcceptIncomingTradePopup(wx, wy)
            return
        }

        wfl := EvaluateTradeWfl(tr.yourSlots, tr.theirSlots)
        TickAutoTrader(tr, wfl, wx, wy)
        EnsureTradeOverlayGui()
        DrawTradeOverlayFrame(g_TradeOverlay.gui.Hwnd, wx, wy, ww, wh, tr, wfl)
        g_TradeOverlay.gui.Show("NoActivate x" wx " y" wy " w" ww " h" wh)
    } catch {
        HideTradeOverlayGui()
    }
}

_TradeFormatSideSummary(prefix, total, ocCnt, unkCnt) {
    s := prefix ": " FormatTradeCompactValue(total)
    if (ocCnt > 0)
        s .= " +" ocCnt " O/C"
    if (unkCnt > 0)
        s .= " +" unkCnt "?"
    return s
}

DrawTradeOverlayFrame(hwnd, wx, wy, ww, wh, tr, wfl) {
    global g_TradeOverlay
    EnsureGdipToken()

    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", ww, "Int", wh, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &pBmp := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pBmp, "Ptr*", &g := 0)
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", g, "Int", 4)
    DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", g, "Int", 5)
    DllCall("gdiplus\GdipGraphicsClear", "Ptr", g, "UInt", 0x00000000)

    DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", UI_FONT, "Ptr", 0, "Ptr*", &fam := 0)
    DllCall("gdiplus\GdipCreateFont", "Ptr", fam, "Float", 10.5, "Int", 1, "Int", 2, "Ptr*", &slotFont := 0)
    DllCall("gdiplus\GdipCreateFont", "Ptr", fam, "Float", 9.0, "Int", 1, "Int", 2, "Ptr*", &demFont := 0)
    DllCall("gdiplus\GdipCreateFont", "Ptr", fam, "Float", 13.0, "Int", 1, "Int", 2, "Ptr*", &bannerFont := 0)
    DllCall("gdiplus\GdipCreateStringFormat", "Int", 0, "UShort", 0, "Ptr*", &fmtC := 0)
    DllCall("gdiplus\GdipSetStringFormatAlign", "Ptr", fmtC, "Int", 1)
    DllCall("gdiplus\GdipSetStringFormatLineAlign", "Ptr", fmtC, "Int", 1)

    ; 1. Draw per-slot value + demand pills on every visible item in offers & open "+" picker
    for side in [tr.yourSlots, tr.theirSlots, tr.pickerSlots] {
        for s in side {
            if (!s.visible)
                continue
            rgb := s.info.oc ? 0xFBBF24 : (s.info.priced ? 0x6CD494 : 0x94A3B8)
            cx := s.rect.x + s.rect.w * 0.5
            topY := s.rect.y + 3.0
            _TradeDrawPill(g, slotFont, fmtC, cx, topY, s.info.label, rgb, 18.0, s.rect.w + 16.0)
            if (s.info.demandLabel != "")
                _TradeDrawPill(g, demFont, fmtC, cx, topY + 20.0, s.info.demandLabel, s.info.demandRgb, 16.0, s.rect.w + 8.0)
        }
    }

    ; 2. Draw top W/F/L summary bar right above the Trade window
    tRect := tr.rect
    barW := Max(520.0, Min(tRect.w, ww - 40.0))
    barH := 38.0
    barX := Max(16.0, Min(ww - barW - 16.0, tRect.x + (tRect.w - barW) * 0.5))
    barY := Max(10.0, tRect.y - barH - 8.0)

    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &pPath := 0)
    AddRoundedRectPath(pPath, barX, barY, barW, barH, 12.0)
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xE60B1310, "Ptr*", &bgBr := 0)
    DllCall("gdiplus\GdipFillPath", "Ptr", g, "Ptr", bgBr, "Ptr", pPath)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", bgBr)

    DllCall("gdiplus\GdipCreatePen1", "UInt", 0xDD000000 | wfl.rgb, "Float", 1.6, "Int", 2, "Ptr*", &pen := 0)
    DllCall("gdiplus\GdipDrawPath", "Ptr", g, "Ptr", pen, "Ptr", pPath)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
    DllCall("gdiplus\GdipDeletePath", "Ptr", pPath)

    leftTxt := _TradeFormatSideSummary("YOU", wfl.yourTotal, wfl.yourOC, wfl.yourUnk)
    rightTxt := _TradeFormatSideSummary("THEM", wfl.theirTotal, wfl.theirOC, wfl.theirUnk)
    diffSign := (wfl.diff >= 0) ? "+" : ""
    midTxt := wfl.verdict
    if (wfl.yourTotal > 0 || wfl.theirTotal > 0)
        midTxt .= "  " diffSign FormatTradeCompactValue(wfl.diff) wfl.pctText
    else if (g_TradeOverlay.itemCount = 0)
        midTxt := g_TradeOverlay.statusNote

    _TradeDrawTextBox(g, bannerFont, fmtC, barX + 12.0, barY, barW * 0.30, barH, leftTxt, 0xFFE2E8F0)
    _TradeDrawTextBox(g, bannerFont, fmtC, barX + barW * 0.31, barY, barW * 0.38, barH, midTxt, 0xFF000000 | wfl.rgb)
    _TradeDrawTextBox(g, bannerFont, fmtC, barX + barW * 0.70, barY, barW * 0.30 - 12.0, barH, rightTxt, 0xFFE2E8F0)

    if (g_TradeOverlay.autoNote != "") {
        aRgb := InStr(g_TradeOverlay.autoNote, "ACCEPT") ? 0x4ADE80 : (InStr(g_TradeOverlay.autoNote, "DECLIN") || InStr(g_TradeOverlay.autoNote, "SWAP") ? 0xF87171 : 0x38BDF8)
        _TradeDrawPill(g, demFont, fmtC, barX + barW * 0.5, Max(2.0, barY - 22.0), g_TradeOverlay.autoNote, aRgb, 19.0, 360.0)
    }

    DllCall("gdiplus\GdipDeleteStringFormat", "Ptr", fmtC)
    DllCall("gdiplus\GdipDeleteFont", "Ptr", bannerFont)
    DllCall("gdiplus\GdipDeleteFont", "Ptr", demFont)
    DllCall("gdiplus\GdipDeleteFont", "Ptr", slotFont)
    DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", fam)

    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", pBmp, "Ptr*", &hbm := 0, "UInt", 0)
    hdcScr := DllCall("user32\GetDC", "Ptr", 0, "Ptr")
    hdcMem := DllCall("gdi32\CreateCompatibleDC", "Ptr", hdcScr, "Ptr")
    oldBm := DllCall("gdi32\SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")

    ptDst := Buffer(8, 0), NumPut("Int", Round(wx), "Int", Round(wy), ptDst)
    szWnd := Buffer(8, 0), NumPut("Int", ww, "Int", wh, szWnd)
    ptSrc := Buffer(8, 0)
    blend := Buffer(4, 0), NumPut("UChar", 0, "UChar", 0, "UChar", 255, "UChar", 1, blend)

    DllCall("user32\UpdateLayeredWindow", "Ptr", hwnd, "Ptr", hdcScr, "Ptr", ptDst.Ptr, "Ptr", szWnd.Ptr, "Ptr", hdcMem, "Ptr", ptSrc.Ptr, "UInt", 0, "Ptr", blend.Ptr, "UInt", 2)

    DllCall("gdi32\SelectObject", "Ptr", hdcMem, "Ptr", oldBm)
    DllCall("gdi32\DeleteObject", "Ptr", hbm)
    DllCall("gdi32\DeleteDC", "Ptr", hdcMem)
    DllCall("user32\ReleaseDC", "Ptr", 0, "Ptr", hdcScr)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", pBmp)
}

_TradeDrawTextBox(g, font, fmt, x, y, w, h, text, argb) {
    tRect := Buffer(16, 0)
    NumPut("Float", x, "Float", y, "Float", w, "Float", h, tRect)
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", argb, "Ptr*", &br := 0)
    DllCall("gdiplus\GdipDrawString", "Ptr", g, "WStr", text, "Int", -1, "Ptr", font, "Ptr", tRect.Ptr, "Ptr", fmt, "Ptr", br)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", br)
}

_TradeDrawPill(g, font, fmt, centerX, topY, text, rgb, ph := 19.0, maxW := 130.0) {
    layout := Buffer(16, 0)
    NumPut("Float", 0.0, "Float", 0.0, "Float", maxW, "Float", ph + 4.0, layout)
    bbox := Buffer(16, 0)
    DllCall("gdiplus\GdipMeasureString", "Ptr", g, "WStr", text, "Int", -1, "Ptr", font, "Ptr", layout.Ptr, "Ptr", fmt, "Ptr", bbox.Ptr, "Int*", 0, "Int*", 0)
    pw := Max(34.0, Min(maxW, NumGet(bbox, 8, "Float") + 14.0))
    px := centerX - pw * 0.5

    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &pPath := 0)
    AddRoundedRectPath(pPath, px, topY, pw, ph, 8.0)
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xE00A1014, "Ptr*", &bgBr := 0)
    DllCall("gdiplus\GdipFillPath", "Ptr", g, "Ptr", bgBr, "Ptr", pPath)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", bgBr)

    DllCall("gdiplus\GdipCreatePen1", "UInt", 0xCC000000 | rgb, "Float", 1.2, "Int", 2, "Ptr*", &pen := 0)
    DllCall("gdiplus\GdipDrawPath", "Ptr", g, "Ptr", pen, "Ptr", pPath)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
    DllCall("gdiplus\GdipDeletePath", "Ptr", pPath)

    _TradeDrawTextBox(g, font, fmt, px + 3.0, topY, pw - 6.0, ph, text, 0xFFF4F8FA)
}
