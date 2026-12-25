T(zh, en) {
    return IsChineseSystemLanguage() ? zh : en
}

PreferenceFields() {
    return [
        ["HOVER_MS", T("悬停延迟  ·  ms", "Hover delay  ·  ms"), 100, 2000, 220],
        ["MENU_LABEL_MAX_WIDTH", T("名称宽度上限", "Label width limit"), 16, 100, 28],
        ["MAX_ITEMS_PER_MENU", T("每页项目上限", "Items per page"), 5, 80, 45],
        ["MENU_ENTRY_CACHE_LIMIT", T("目录缓存上限", "Cached folders"), 16, 512, 96],
        ["ICON_PATH_CACHE_LIMIT", T("图标缓存上限", "Cached icons"), 64, 1024, 256]
    ]
}

PreferenceFlags() {
    return [
        ["SMART", T("鼠标停稳后展开，斜向移动时保持子菜单打开", "Wait for a steady pointer and protect diagonal moves"), 1],
        ["SHIFT_PAUSE", T("按住 Shift 暂停展开", "Hold Shift to suspend hover"), 1],
        ["FULLSCREEN", T("全屏游戏或演示时暂停", "Suspend in full-screen apps"), 1],
        ["HISTORY", T("记录最近访问的 8 个文件夹", "Remember the last 8 folders"), 1],
        ["AUTO_HEIGHT", T("根据屏幕高度分页", "Fit pages to display"), 1],
        ["AUTO_WIDTH", T("自动调整菜单宽度", "Fit label width"), 1],
        ["SHOW_EXT", T("显示全部扩展名", "Show all extensions"), 0],
        ["SHOW_ICONS", T("显示系统图标", "Show system icons"), 1],
        ["INFO", T("提示文件大小和修改时间", "Show size and date"), 1]
    ]
}

ReadList(section) {
    items := []
    for line in StrSplit(IniRead(HFE_CFG.PREF_FILE, section,, ""), "`n", "`r")
        if (pos := InStr(line, "=")) && pos < StrLen(line)
            items.Push(SubStr(line, pos+1))
    return items
}

LoadPreferences() {
    file := HFE_CFG.PREF_FILE
    HFE_STATE.QuickLookEnabled := IniRead(file, "General", "QuickLook", "1") != "0"
    HFE_STATE.Enabled := IniRead(file, "General", "Enabled", "1") != "0"
    for field in PreferenceFields() {
        value := IniRead(file, "General", field[1], "")
        HFE_CFG.%field[1]% := (IsInteger(value) && value >= field[3] && value <= field[4]) ? Integer(value) : field[5]
    }
    for flag in PreferenceFlags()
        HFE_CFG.%flag[1]% := IniRead(file,"General",flag[1],flag[3]) != "0"
    mode := IniRead(file,"General","SORT",1)
    HFE_CFG.SORT := IsInteger(mode) && mode >= 1 && mode <= 4 ? Integer(mode) : 1
    HFE_STATE.Excluded := Map()
    for path in ReadList("Excluded")
        HFE_STATE.Excluded[NormalizePathForCompare(path)] := path
    HFE_STATE.Recent := HFE_CFG.HISTORY ? ReadList("Recent") : []
    while (HFE_STATE.Recent.Length > HFE_CFG.RECENT_LIMIT)
        HFE_STATE.Recent.Pop()
    HFE_STATE.Rules := Map()
    for line in ReadList("Rules") {
        parts := StrSplit(line,"|")
        if (parts.Length = 3 && IsInteger(parts[1]) && parts[1] >= 100 && parts[1] <= 2000
            && IsInteger(parts[2]) && parts[2] >= 1 && parts[2] <= 4)
            HFE_STATE.Rules[NormalizePathForCompare(parts[3])] := {Delay:Integer(parts[1]), Sort:Integer(parts[2]), Path:parts[3]}
    }
}

SaveTrayPreferences() {
    SaveLists()
}

SaveLists() {
    try WritePreferences(HFE_CFG,HFE_STATE.Excluded,HFE_STATE.Rules)
    catch as err
        TrayTip err.Message, "Hover Folder Expander"
}

WritePreferences(values, paths, rules) {
    file := HFE_CFG.PREF_FILE
    SplitPath file,, &dir
    DirCreate dir
    temp := file "." GetOwnPid() ".tmp"
    try {
        if FileExist(temp)
            FileDelete temp
        content := "[General]`r`nEnabled=" Integer(HFE_STATE.Enabled) "`r`nQuickLook=" Integer(HFE_STATE.QuickLookEnabled) "`r`n"
        for fields in [PreferenceFields(), PreferenceFlags(), [["SORT"]]]
            for field in fields
                content .= field[1] "=" Integer(values.%field[1]%) "`r`n"
        for group in [["Excluded",paths],["Rules",rules],["Recent",values.HISTORY ? HFE_STATE.Recent : []]] {
            content .= "[" group[1] "]`r`n"
            for key, item in group[2] {
                value := IsObject(item) ? item.Delay "|" item.Sort "|" item.Path : item
                content .= A_Index "=" value "`r`n"
            }
        }
        FileAppend content, temp, "UTF-16"
        FileMove temp, file, 1
    } finally {
        try FileDelete temp
    }
}

ShowPreferences(*) {
    OpenPreferences()
}

OpenPreferences(hidden := false) {
    if HFE_STATE.Settings {
        WinActivate HFE_STATE.Settings.Hwnd
        return
    }
    g := Gui(,T("偏好设置", "Preferences") " · Hover Folder Expander")
    g.Dark := !RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize","AppsUseLightTheme",1)
    g.DraftRules := HFE_STATE.Rules.Clone()
    g.DraftPaths := HFE_STATE.Excluded.Clone()
    g.BackColor := g.Dark ? "1E2025" : "F5F7FB"
    g.Ink := g.Dark ? "F1F4FA" : "17233B"
    g.Sub := g.Dark ? "B5C1D5" : "52647D"
    g.Accent := g.Dark ? "83BAFF" : "145BC3"
    g.SetFont("s10 c" g.Ink, "Segoe UI")
    g.AddPicture("x22 y20 w32 h32", A_ScriptDir "\assets\folder.ico")
    g.AddText("x66 y19 w440 h34 +0x200", "Hover Folder Expander").SetFont("s15 w600")
    g.AddText("x24 y69 w516 h1 Background" (g.Dark ? "373D49" : "DCE3EF"))
    g.Groups := [[],[],[],[]]
    g.Nav := []
    for i, title in [T("常规","General"),T("菜单外观","Menu"),T("目录规则","Folders"),T("高级","Advanced")] {
        btn := g.AddButton("x" (24+(i-1)*131) " y82 w123 h32",title)
        btn.OnEvent("Click", SelectPanel.Bind(g,i))
        g.Nav.Push(g.AddText("x" (32+(i-1)*131) " y115 w107 h3 Background" g.Accent))
    }
    fields := PreferenceFields()
    flags := PreferenceFlags()
    AddSetting(g,1,fields[1],142)
    g.Groups[1].Push(g.AddText("x26 y197 w180 h28 +0x200",T("默认排序","Sort by")))
    g.Groups[1].Push(g.AddDropDownList("x223 y197 w313 vSORT Choose" HFE_CFG.SORT,SortLabels()))
    Loop 4
        AddOption(g,1,flags[A_Index],26,249+(A_Index-1)*37,510)
    g.Groups[1].Push(g.AddText("x26 y414 w514 h48 c" g.Sub,T("关闭记录并保存后，最近访问列表会清空。","Saving with history disabled clears recent folders.")))
    AddSetting(g,2,fields[2],137)
    AddSetting(g,2,fields[3],185)
    Loop 5
        AddOption(g,2,flags[A_Index+4],26+Mod(A_Index-1,2)*260,240+Floor((A_Index-1)/2)*34,258)
    g.Groups[2].Push(g.AddText("x26 y350 w510 h25 c" g.Accent,T("名称预览","Label preview")))
    g.Groups[2].Push(g.AddText("x26 y378 w510 h64 vPreview", ""))
    page := g.Groups[3]
    page.Push(g.AddText("x26 y137 w512 h26 c" g.Sub,T("拖入文件夹即可添加规则。勾选“排除”可阻止自动展开。","Drop a folder or select a row. Excluded paths never expand.")))
    lv := g.AddListView("x25 y167 w512 h165 vFolders -Multi NoSortHdr", [T("目录","Folder"), T("延迟","Delay"), T("排序","Order")])
    page.Push(lv)
    lv.ModifyCol(1,285), lv.ModifyCol(2,85), lv.ModifyCol(3,127)
    lv.OnEvent("ItemSelect", LoadRuleRow.Bind(g))
    page.Push(g.AddCheckbox("x26 y349 w107 h28 vSkip", T("排除","Exclude")))
    page.Push(g.AddEdit("x135 y349 w70 h27 Number vDelay",HFE_CFG.HOVER_MS))
    page.Push(g.AddText("x211 y349 w35 h28 +0x200","ms"))
    page.Push(g.AddDropDownList("x247 y349 w161 vOrder Choose" HFE_CFG.SORT,SortLabels()))
    page.Push(g.AddButton("x420 y347 w116 h31",T("更新选中项","Update row")))
    page[page.Length].OnEvent("Click", UpdateRule.Bind(g))
    for i, label in [T("添加文件夹…","Add folder…"),T("移除选中项","Remove row")] {
        b := g.AddButton("x" (25+154*(i-1)) " y396 w144 h32", label)
        b.OnEvent("Click", i=1 ? PickRule.Bind(g) : RemoveRule.Bind(g))
        page.Push(b)
    }
    FillRules(g)
    AddSetting(g,4,fields[4],144)
    AddSetting(g,4,fields[5],202)
    for i, line in [T("快捷操作","Shortcuts"), T("滚轮翻页    ·    中键打开目录","Wheel to page    ·    Middle-click to open folder"),
        T("空格用 QuickLook 预览    ·    Esc 关闭","Space for QuickLook    ·    Esc to close")] {
        g.Groups[4].Push(g.AddText("x26 y" (240+i*37) " w514 h30 c" (i=1 ? g.Accent : g.Sub),line))
    }
    g.AddText("x24 y460 w516 h1 Background" (g.Dark ? "373D49" : "DCE3EF"))
    g.AddButton("x24 y478 w142 h34",T("恢复默认设置","Reset defaults")).OnEvent("Click", ResetDraft.Bind(g))
    g.AddButton("x322 y478 w100 h34",T("取消","Cancel")).OnEvent("Click", ClosePreferences.Bind(g))
    g.AddButton("x436 y478 w102 h34 Default",T("保存","Save")).OnEvent("Click", SavePreferences.Bind(g))
    g.OnEvent("DropFiles", DropRules)
    g.OnEvent("Close", ClosePreferences.Bind(g))
    g.OnEvent("Escape", ClosePreferences.Bind(g))
    ApplyPalette(g)
    HFE_STATE.Settings := g
    UpdatePreview(g)
    SelectPanel(g,1)
    g.Show((hidden ? "Hide " : "") "w562 h532")
}

ApplyPalette(g) {
    if !g.Dark
        return
    try DllCall("dwmapi\DwmSetWindowAttribute","Ptr",g.Hwnd,"UInt",20,"Int*", &dark:=1,"UInt",4)
    for c in g {
        if (c.Type = "Edit" || c.Type = "ListView")
            c.Opt("Background292E36 cF1F4FA")
        if (c.Type = "Button" || c.Type = "Edit" || c.Type = "ListView" || c.Type = "DropDownList")
            try DllCall("uxtheme\SetWindowTheme","Ptr",c.Hwnd,"Str","DarkMode_Explorer","Ptr",0)
        if (c.Type = "ListView") {
            header := SendMessage(0x101F,0,0,,c.Hwnd)
            try DllCall("uxtheme\SetWindowTheme","Ptr",header,"Str","DarkMode_ItemsView","Ptr",0)
        }
        if (c.Type = "CheckBox")
            c.Opt("-Theme cF1F4FA")
    }
}

SelectPanel(g, index, *) {
    for i, controls in g.Groups {
        g.Nav[i].Visible := i=index
        for c in controls
            c.Visible := i=index
    }
}

AddSetting(g,index,field,y) {
    key := field[1]
    label := g.AddText("x26 y" y " w161 h30 +0x200",field[2])
    slider := g.AddSlider("x188 y" y " w258 h30 NoTicks vS" key " Range" field[3] "-" field[4], HFE_CFG.%key%)
    box := g.AddEdit("x459 y" y " w78 h28 Center Number v" key,HFE_CFG.%key%)
    slider.OnEvent("Change",SyncField.Bind(g,key,true))
    box.OnEvent("Change",SyncField.Bind(g,key,false))
    g.Groups[index].Push(label,slider,box)
}

SyncField(g,key,fromSlider,*) {
    if fromSlider
        g[key].Value := g["S" key].Value
    else if IsInteger(g[key].Value)
        g["S" key].Value := g[key].Value
    UpdatePreview(g)
}

AddOption(g,index,field,x,y,w) {
    c := g.AddCheckbox("x" x " y" y " w" w " h28 v" field[1] " Checked" HFE_CFG.%field[1]%,field[2])
    c.OnEvent("Click",UpdatePreview.Bind(g))
    g.Groups[index].Push(c)
}

UpdatePreview(g,*) {
    width := g["MENU_LABEL_MAX_WIDTH"].Value
    if !IsInteger(width) || width < 16 || width > 100
        return
    example := T("设计项目_年度工作报告_最终修订版_2026.pdf","Annual_design_report_final_revision_2026.pdf")
    if g["AUTO_WIDTH"].Value {
        metrics := MenuMetrics()
        width := Min(width,Max(16,Floor(((metrics.Right-metrics.Left)/metrics.Scale * 0.42 - 64)/8)))
    }
    g["Preview"].Text := (g["SHOW_ICONS"].Value ? "▣   " : "") MakeMenuLabel(example,width)
        . "`n" (g["SHOW_ICONS"].Value ? "▣   " : "") "QuickLook" (g["SHOW_EXT"].Value ? ".exe" : "")
}

FillRules(g, selected := "") {
    lv := g["Folders"]
    lv.Delete()
    for key, path in g.DraftPaths
        lv.Add(key=selected ? "Select Focus Vis" : "",path,T("排除","Excluded"),"—")
    for key, rule in g.DraftRules
        lv.Add(key=selected ? "Select Focus Vis" : "",rule.Path,rule.Delay " ms",SortLabels()[rule.Sort])
}

LoadRuleRow(g, lv, row, selected) {
    if !selected || row > lv.GetCount()
        return
    key := NormalizePathForCompare(lv.GetText(row))
    rule := g.DraftRules.Get(key,false)
    g["Skip"].Value := !rule
    g["Delay"].Value := rule ? rule.Delay : HFE_CFG.HOVER_MS
    g["Order"].Choose(rule ? rule.Sort : HFE_CFG.SORT)
}

PutRule(g,path) {
    key := NormalizePathForCompare(path)
    delay := g["Delay"].Value
    skip := g["Skip"].Value
    if (!skip && (!IsInteger(delay) || delay < 100 || delay > 2000)) {
        MsgBox T("延迟范围为 100–2000 毫秒","Delay must be 100–2000 ms")
        return
    }
    for m in [g.DraftRules, g.DraftPaths]
        if m.Has(key)
            m.Delete(key)
    if skip
        g.DraftPaths[key] := path
    else
        g.DraftRules[key] := {Path:path, Delay:Integer(delay), Sort:g["Order"].Value}
    FillRules(g,key)
}

PickRule(g,*) {
    g.Opt("+OwnDialogs")
    path := DirSelect()
    if path
        PutRule(g,path)
}

DropRules(g, ctrl, files, *) {
    SelectPanel(g,3)
    for path in files
        if DirExist(path)
            PutRule(g,path)
}

UpdateRule(g,*) {
    lv := g["Folders"]
    if row := lv.GetNext()
        PutRule(g,lv.GetText(row))
}

RemoveRule(g,*) {
    lv := g["Folders"]
    if row := lv.GetNext() {
        key := NormalizePathForCompare(lv.GetText(row))
        for m in [g.DraftPaths,g.DraftRules]
            if m.Has(key)
                m.Delete(key)
        FillRules(g)
    }
}

ResetDraft(g,*) {
    for field in PreferenceFields() {
        g[field[1]].Value := field[5]
        g["S" field[1]].Value := field[5]
    }
    for flag in PreferenceFlags()
        g[flag[1]].Value := flag[3]
    g["SORT"].Choose(1)
    g.DraftPaths.Clear()
    g.DraftRules.Clear()
    g["Skip"].Value := 0
    g["Delay"].Value := 220
    g["Order"].Choose(1)
    FillRules(g)
    UpdatePreview(g)
}

ClosePreferences(g, *) {
    HFE_STATE.Settings := 0
    g.Destroy()
    ResetHoverState()
}

SavePreferences(g, *) {
    g.Opt("+OwnDialogs")
    values := g.Submit(false)
    values.SORT := g["SORT"].Value
    for field in PreferenceFields() {
        value := values.%field[1]%
        if (!IsInteger(value) || value < field[3] || value > field[4]) {
            MsgBox field[2] "  " field[3] "–" field[4]
            return
        }
    }
    try {
        WritePreferences(values,g.DraftPaths,g.DraftRules)
        LoadPreferences()
        TrimMenuEntryCache()
        TrimPathIconCache()
        RefreshStatus()
        RefreshRecent()
        ClosePreferences(g)
    } catch as err {
        MsgBox err.Message, "Hover Folder Expander"
    }
}
