#Requires AutoHotkey v2.0

global APPDATA_DIR := A_Temp "\StockFischTest"
global USERPREFS := Map("trade_overlay_enabled", 0)
global SETTINGS := Map("user", USERPREFS)
global OFFSETS := Map()
global ROBLOX_INSTANCE := "RobloxPlayerBeta.exe"
global UI_FONT := "Segoe UI"

SaveSettingsFile() => 0
ApplyStreamproofToHwnd(hwnd) => 0
IsNoMemoryModeEnabled() => false
IsMemoryReady() => false
EnsureGdipToken() => 0
AddRoundedRectPath(p, x, y, w, h, r) => 0
FindPlayerGui() => 0
FindChildByName(p, n) => 0
ReadChildren(p) => []
ReadInstanceName(a) => ""
ReadClassName(a) => ""
ReadGuiText(a) => ""
ReadByte(a) => 0
ReadFloat(a) => 0.0
ReadPointer(a) => 0
ReadBytes(a, n) => 0
global APPEARANCE := Map()
SendInstantAlert(t, d, c := "") => 0
GetMaterialPalette(a) => Map()
MaterialCard(a*) => 0
MaterialSwitch(a*) => 0
button(a*) => 0

#Include ..\library\JSON.ahk
#Include ..\library\DownloadAsync.ahk
#Include ..\shared\TradeOverlay.ahk

AssertEq(actual, expected, msg) {
    if (actual != expected) {
        FileAppend("FAIL: " msg " | expected=" expected " actual=" actual "`n", "*")
        ExitApp(1)
    }
}

; 1. Value parsing
p1 := ParseTradeValueText("70M-80M")
AssertEq(p1.priced, true, "range priced")
AssertEq(Round(p1.num), 75000000, "range midpoint")
p2 := ParseTradeValueText("675K")
AssertEq(Round(p2.num), 675000, "K suffix")
p3 := ParseTradeValueText("O/C")
AssertEq(p3.oc, true, "O/C flag")
AssertEq(p3.priced, false, "O/C not priced")
p4 := ParseTradeValueText("N/A")
AssertEq(p4.priced, false, "N/A unpriced")

; 2. Name normalization
AssertEq(NormalizeTradeItemName("Angel" Chr(0x2019) "s  Minigame"), "angel's minigame", "smart quote norm")

; 3. HTML + RSC parsing on sample snippet
sampleHtml := 'self.__next_f.push([1,"[\"$\",\"li\",\"evangeline-value-fisch\",{\"className\":\"x\",\"children\":[[\"$\",\"$L36\",null,{\"href\":\"/evangeline-value-fisch\",\"children\":\"Evangeline\"}],[\"$\",\"span\",null,{\"children\":\"13.8M\"}]]}]"])'
    . '<div class="cos-d2-name">Cozy Cloudflock</div><span class="gg-vs" data-vs-on="hub"><div class="cos-d2-price"><span>675K</span></div></span><div class="cos-d2-verdict">More sellers</div>'
    . String(Format("{:2000s}", " "))
parsed := ParseGameGuideFischHtml(sampleHtml)
AssertEq(parsed.Has("evangeline"), true, "RSC item parsed")
AssertEq(parsed["evangeline"].val, "13.8M", "RSC val parsed")
AssertEq(parsed["evangeline"].slug, "evangeline-value-fisch", "RSC slug parsed")
AssertEq(parsed.Has("cozy cloudflock"), true, "Card item parsed")
AssertEq(parsed["cozy cloudflock"].val, "675K", "Card hub val parsed")
AssertEq(parsed["cozy cloudflock"].demand, "Low", "Card demand parsed")

; 3b. Per-item demand & stability meta parsing
meta := ParseGameGuideItemMeta('content="Sweet Symphony Value. Demand: High. Stability: Rising. Last updated Dec 28."')
AssertEq(meta.demand, "High", "item meta demand")
AssertEq(meta.trend, "Rising", "item meta stability")
AssertEq(ShortTrendSymbol(meta.trend), " ↑", "trend arrow")

; 4. Lookup + stack multiplier + W/F/L verdict
g_TradeOverlay.values := parsed
sYou := [{ qty: 2, info: LookupTradeItemValue("Cozy Cloudflock", 2) }]
sThem := [{ qty: 1, info: LookupTradeItemValue("Evangeline", 1) }]
AssertEq(Round(sYou[1].info.totalVal), 1350000, "2x Cozy Cloudflock = 1.35M")
wfl := EvaluateTradeWfl(sYou, sThem)
AssertEq(wfl.verdict, "WIN", "1.35M -> 13.8M is WIN")

; 4b. Auto Trader decision rules (+10% profit, Med/High demand only, no Dropping/Low/unpriced)
g_TradeOverlay.values := Map(
    "sweet symphony", { name: "Sweet Symphony", val: "340K", demand: "High", trend: "Rising", slug: "s1" },
    "rawrboard", { name: "Rawrboard", val: "210K", demand: "Med", trend: "Stable", slug: "s2" },
    "stardrop astraea", { name: "Stardrop Astraea", val: "245K", demand: "Med", trend: "Stable", slug: "s3" },
    "junk boat", { name: "Junk Boat", val: "500K", demand: "Low", trend: "Stable", slug: "s4" },
    "crash skin", { name: "Crash Skin", val: "500K", demand: "High", trend: "Dropping", slug: "s5" }
)
you1 := [{ name: "Sweet Symphony", qty: 1, info: LookupTradeItemValue("Sweet Symphony", 1) }]
themGood := [
    { name: "Rawrboard", qty: 1, info: LookupTradeItemValue("Rawrboard", 1) },
    { name: "Stardrop Astraea", qty: 1, info: LookupTradeItemValue("Stardrop Astraea", 1) }
]
wflGood := EvaluateTradeWfl(you1, themGood)
decGood := EvaluateAutoTradeDecision({ yourSlots: you1, theirSlots: themGood }, wflGood, 10.0)
AssertEq(decGood.action, "ACCEPT", "340K -> 455K (+34%) Med/Med should ACCEPT at +10%")

decStrict := EvaluateAutoTradeDecision({ yourSlots: you1, theirSlots: themGood }, wflGood, 40.0)
AssertEq(decStrict.action, "DECLINE", "340K -> 455K (+34%) should DECLINE at +40%")

themLow := [{ name: "Junk Boat", qty: 1, info: LookupTradeItemValue("Junk Boat", 1) }]
decLow := EvaluateAutoTradeDecision({ yourSlots: you1, theirSlots: themLow }, EvaluateTradeWfl(you1, themLow), 10.0)
AssertEq(decLow.action, "DECLINE", "Low demand item must DECLINE even at +47%")

themDrop := [{ name: "Crash Skin", qty: 1, info: LookupTradeItemValue("Crash Skin", 1) }]
decDrop := EvaluateAutoTradeDecision({ yourSlots: you1, theirSlots: themDrop }, EvaluateTradeWfl(you1, themDrop), 10.0)
AssertEq(decDrop.action, "DECLINE", "Dropping item must DECLINE even if High demand")

; 5. Live fetch sanity check against game.guide (non-fatal if offline)
whr := ComObject("WinHttp.WinHttpRequest.5.1")
whr.Open("GET", TRADE_VALUES_URL, false)
whr.SetRequestHeader("User-Agent", "Mozilla/5.0")
whr.Send()
if (whr.Status = 200) {
    live := ParseGameGuideFischHtml(whr.ResponseText)
    if (live.Count < 1000) {
        FileAppend("FAIL: live game.guide parsed too few items: " live.Count "`n", "*")
        ExitApp(1)
    }
    FileAppend("PASS: trade_overlay unit + live fetch (" live.Count " items parsed)`n", "*")
} else {
    FileAppend("PASS: trade_overlay unit tests (live HTTP status=" whr.Status ")`n", "*")
}
ExitApp(0)
