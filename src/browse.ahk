SortLabels() {
    return [T("名称", "Name"), T("修改时间 ↓", "Modified ↓"), T("类型", "Type"), T("大小 ↓", "Size ↓")]
}

OrderedItems(path, entries) {
    rule := HFE_STATE.Rules.Get(NormalizePathForCompare(path), false)
    mode := rule ? rule.Sort : HFE_CFG.SORT
    if (mode = 1) {
        if !entries.HasOwnProp("Natural") {
            entries.Natural := []
            for group in [entries.Folders, entries.Files] {
                for entry in group {
                    entry.Folder := group = entries.Folders
                    entries.Natural.Push(entry)
                }
            }
        }
        return entries.Natural
    }
    items := []
    for group in [entries.Folders, entries.Files] {
        folder := group = entries.Folders
        for entry in group {
            value := ""
            switch mode {
                case 2:
                    try value := FileGetTime(entry.Path)
                case 3:
                    value := GetFileExtensionWithDot(entry.Name)
                case 4:
                    if !folder
                        try value := FileGetSize(entry.Path)
            }
            items.Push({Name:entry.Name, Path:entry.Path, Folder:folder, Value:value})
        }
    }
    if (items.Length > 1)
        SortItems(items, 1, items.Length, mode)
    return items
}

CompareItems(a, b, mode) {
    if (a.Folder != b.Folder)
        return b.Folder - a.Folder
    if (a.Value != b.Value)
        return mode = 3 ? CompareNames(a.Value, b.Value) : (a.Value > b.Value ? -1 : 1)
    return CompareNames(a.Name, b.Name)
}

SortItems(items, first, last, mode) {
    i := first, j := last, pivot := items[(first+last)//2]
    while (i <= j) {
        while (CompareItems(items[i], pivot, mode) < 0)
            i++
        while (CompareItems(items[j], pivot, mode) > 0)
            j--
        if (i <= j) {
            tmp := items[i], items[i] := items[j], items[j] := tmp
            i++, j--
        }
    }
    if (first < j)
        SortItems(items, first, j, mode)
    if (i < last)
        SortItems(items, i, last, mode)
}

MenuWidth(items, first, last, metrics) {
    cap := HFE_CFG.MENU_LABEL_MAX_WIDTH
    if !HFE_CFG.AUTO_WIDTH
        return cap
    space := Max(16, Floor(((metrics.Right-metrics.Left)/metrics.Scale * 0.42 - 64)/8))
    longest := 16
    Loop last-first+1
        longest := Max(longest, MenuLabelDisplayWidth(StripMenuLabelHiddenExt(items[first+A_Index-1].Name)))
    return Min(longest, cap, space)
}

ItemDetails(path, name) {
    tip := name
    if HFE_CFG.INFO {
        try {
            if !DirExist(path) {
                bytes := FileGetSize(path)
                tip .= "`n" (bytes >= 1048576 ? Round(bytes/1048576, 2) " MB" : (bytes >= 1024 ? Round(bytes/1024, 1) " KB" : bytes " B"))
            }
            tip .= "`n" FormatTime(FileGetTime(path), "yyyy-MM-dd HH:mm")
        }
    }
    return tip
}

RememberRecent(path) {
    for i, old in HFE_STATE.Recent {
        if (old = path) {
            HFE_STATE.Recent.RemoveAt(i)
            break
        }
    }
    HFE_STATE.Recent.InsertAt(1, path)
    if (HFE_STATE.Recent.Length > HFE_CFG.RECENT_LIMIT)
        HFE_STATE.Recent.Pop()
    SaveLists()
    RefreshRecent()
}

ClearRecent(*) {
    HFE_STATE.Recent := []
    RefreshRecent()
    SaveLists()
}

RefreshRecent() {
    m := HFE_STATE.RecentMenu
    if !m
        return
    m.Delete()
    if HFE_CFG.HISTORY {
        for i, path in HFE_STATE.Recent
            m.Add(i "   " EscapeMenuText(path), OpenRecent.Bind(path))
    }
    if !HFE_STATE.Recent.Length || !HFE_CFG.HISTORY
        AddDisabledItem(m, T("暂无记录", "No entries"))
    else {
        m.Add()
        m.Add(T("清空记录", "Clear history"), ClearRecent)
    }
}

OpenRecent(path, *) {
    if DirExist(path)
        OpenPath(path)
    else
        TrayTip T("目录已不存在", "Folder unavailable"), path
}

MenuPointTarget(msg, data) {
    pt := Buffer(8)
    if (msg = 0x20A) {
        x := NumGet(data,3*A_PtrSize,"Short")
        y := NumGet(data,3*A_PtrSize+2,"Short")
        NumPut("Int",x,"Int",y,pt)
    } else
        DllCall("GetCursorPos", "Ptr", pt)
    for h, page in HFE_MENU.Pages {
        pos := DllCall("MenuItemFromPoint", "Ptr", 0, "Ptr", h, "Int64", NumGet(pt,0,"Int64"), "Int")
        if (pos >= 0)
            return {Page:page, Path:HFE_MENU.MenuPreviewByKey.Get(MenuPreviewKey("pos", h, pos), "")}
    }
    return false
}

RunAfterMenu(action) {
    HFE_MENU.NextAction := action
    DllCall("EndMenu")
    return true
}

HandleBrowseInput(msg, data) {
    if (msg = 0x200 && HFE_CFG.SMART)
        return ProtectDiagonalMove()
    if (msg = 0x20A || msg = 0x207) {
        target := MenuPointTarget(msg,data)
        if !target
            return false
        if (msg = 0x207) {
            if !target.Path
                return false
            path := target.Path
            if !DirExist(path)
                SplitPath target.Path,, &path
            return RunAfterMenu(OpenPath.Bind(path))
        }
        page := target.Page
        delta := NumGet(data, 2*A_PtrSize+2, "Short")
        next := page.Number + (delta > 0 ? -1 : 1)
        if (next < 1 || next > page.Total)
            return true
        RememberPageOrigin(page.Handle)
        return RunAfterMenu(SwitchPage.Bind(page.Origin, page.Path, page.Depth, next))
    }
    return false
}

TowardEdge(x, y, old, edge, top, bottom) {
    if ((edge-x)*(edge-old.X) < 0 || Abs(edge-x) >= Abs(edge-old.X))
        return false
    hit := old.Y + (y-old.Y)*(edge-old.X)/(x-old.X)
    return hit >= top-10 && hit <= bottom+10
}

ProtectDiagonalMove() {
    MouseGetPos &x, &y
    old := HFE_MENU.Aim
    if (old && A_TickCount-old.Tick < HFE_CFG.AIM_MS && x != old.X && HFE_MENU.Pages.Count > 1) {
        for hwnd in WinGetList("ahk_class #32768 ahk_pid " GetOwnPid()) {
            try {
                WinGetPos &l,&t,&w,&h,hwnd
                if (old.X >= l && old.X <= l+w)
                    continue
                if (x >= l && x <= l+w && y >= t && y <= t+h)
                    break
                if TowardEdge(x,y,old,old.X < l ? l : l+w,t,t+h)
                    return true
            }
        }
    }
    HFE_MENU.Aim := {X:x,Y:y,Tick:A_TickCount}
    return false
}
