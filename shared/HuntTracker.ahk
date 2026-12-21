#Requires AutoHotkey v2.0

ScanHuntsOnce(*) {
    global ROD_DATA_DIR, OFFSETS

    if (!IsMemoryReady() || !IsInFischGame()) {
        MsgBox("Attach to Fisch first before scanning hunts.", "Scan Hunts")
        return
    }

    EnsureRodDataDir()
    outPath := ROD_DATA_DIR "\hunt_scan.log"
    lines := []
    lines.Push("=== HUNT SCAN " FormatTime(, "yyyy-MM-dd HH:mm:ss") " ===")

    dm := GetDataModel()
    ws := dm ? FindChildByName(dm, "Workspace") : 0
    if (!ws) {
        MsgBox("Workspace not found.", "Scan Hunts")
        return
    }

    readPos(inst) {
        cls := ReadClassName(inst)
        if (InStr(cls, "Part") || cls = "MeshPart" || cls = "UnionOperation") {
            prim := ReadPointer(inst + (OFFSETS["PartPrimitive"] + 0))
            if (prim)
                return ReadFloats(prim + (OFFSETS["PrimitivePosition"] + 0), 3)
        }
        for ch in ReadChildren(inst) {
            c2 := ReadClassName(ch)
            if (InStr(c2, "Part") || c2 = "MeshPart") {
                prim := ReadPointer(ch + (OFFSETS["PartPrimitive"] + 0))
                if (prim)
                    return ReadFloats(prim + (OFFSETS["PrimitivePosition"] + 0), 3)
            }
        }
        return ""
    }

    char := GetCharacterModel()
    root := char ? FindChildByName(char, "HumanoidRootPart") : 0
    ppos := root ? readPos(root) : ""
    if (IsObject(ppos))
        lines.Push("PLAYER_POS=(" Round(ppos[1], 1) ", " Round(ppos[2], 1) ", " Round(ppos[3], 1) ")")

    fmtPos(inst) {
        p := readPos(inst)
        if (!IsObject(p))
            return ""
        d := ""
        if (IsObject(ppos)) {
            dx := p[1] - ppos[1], dy := p[2] - ppos[2], dz := p[3] - ppos[3]
            d := " dist=" Round(Sqrt(dx*dx + dy*dy + dz*dz), 1)
        }
        return " pos=(" Round(p[1], 1) ", " Round(p[2], 1) ", " Round(p[3], 1) ")" d
    }

    kw := "i)(serpent|depth|megalodon|ancient|hunt|abundance|kraken|whale|leviathan|scylla|bloop|shark|eel|dragon|iso)"
    matches := 0
    lines.Push("=== WORKSPACE TOP ===")
    for ch in ReadChildren(ws) {
        nm := ReadInstanceName(ch)
        cls := ReadClassName(ch)
        if (cls = "Folder" || cls = "Model" || RegExMatch(nm, kw))
            lines.Push("  " nm " [" cls "]" (RegExMatch(nm, kw) ? fmtPos(ch) : ""))
    }

    lines.Push("=== MATCHES (depth 4) ===")
    scanNode(node, path, depth) {
        if (depth > 4 || matches >= 150)
            return
        for ch in ReadChildren(node) {
            nm := ReadInstanceName(ch)
            cls := ReadClassName(ch)
            full := path "/" nm
            if (RegExMatch(nm, kw)) {
                lines.Push("  " full " [" cls "]" fmtPos(ch))
                matches += 1
            }
            if (depth < 4 && (cls = "Folder" || cls = "Model")) {
                nmLow := StrLower(nm)
                if (nmLow = "active" || nmLow = "zones" || nmLow = "fishing" || nmLow = "world" || nmLow = "events" || nmLow = "hunts" || nmLow = "spawns" || nmLow = "roamingfish" || RegExMatch(nm, kw))
                    scanNode(ch, full, depth + 1)
            }
        }
    }
    scanNode(ws, "Workspace", 1)

    active := FindChildByName(ws, "active")
    if (active) {
        lines.Push("=== Workspace/active ===")
        for ch in ReadChildren(active) {
            nm := ReadInstanceName(ch)
            cls := ReadClassName(ch)
            lines.Push("  " nm " [" cls "]" fmtPos(ch))
        }
    }

    zones := FindChildPath(ws, ["zones", "fishing"])
    if (zones) {
        lines.Push("=== Workspace/zones/fishing (matching) ===")
        for ch in ReadChildren(zones) {
            nm := ReadInstanceName(ch)
            if (RegExMatch(nm, kw))
                lines.Push("  " nm " [" ReadClassName(ch) "]" fmtPos(ch))
        }
    }

    lines.Push("DONE matches=" matches)
    out := ""
    for i, l in lines
        out .= (i > 1 ? "`n" : "") l
    f := FileOpen(outPath, "w", "UTF-8-RAW")
    f.Write(out "`n")
    f.Close()

    MsgBox("Found " matches " matching object(s).`nSaved to: " outPath, "Scan Hunts")
}
