; SPDX-License-Identifier: AGPL-3.0-only
#Requires AutoHotkey v2.0
link := A_ScriptDir "\StockFisch.lnk"
if !FileExist(link)
    FileCreateShortcut(A_AhkPath, link, A_ScriptDir, '"' A_ScriptDir '\Main.ahk"', "Launch StockFisch", A_ScriptDir "\images\StockFisch.ico")
