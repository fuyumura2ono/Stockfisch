#Requires AutoHotkey v2.0
; Exercise the writer without launching StockFisch or touching user settings.
path := A_Temp "\StockFisch-save-" DllCall("GetCurrentProcessId", "UInt") ".json"
try {
    _WriteSettingsFile(path, Map("value", 1))
    reader := FileOpen(path, "r-d")
    rejected := false
    try _WriteSettingsFile(path, Map("value", 2))
    catch as err
        rejected := InStr(err.Message, path)
    finally
        reader.Close()
    if (!rejected || JSON.parse(FileRead(path))["value"] != 1 || FileExist(path "*.tmp"))
        throw Error("Failed replacement must preserve original and clean up temporary file")
    _WriteSettingsFile(path, Map("value", 3))
    if (JSON.parse(FileRead(path))["value"] != 3 || A_IsCritical)
        throw Error("Save did not recover after unlock")
    FileAppend("Settings checks passed", "*")
} catch as err {
    FileAppend(err.Message " " err.Stack, "*")
    ExitApp(1)
} finally {
    try FileDelete(path)
}
ExitApp()
#Include %A_ScriptDir%\..
#Include Main.ahk
