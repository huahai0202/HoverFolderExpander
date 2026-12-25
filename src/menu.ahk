SetupPointerActionHooks() {
    try Hotkey "~LButton", RecordPointerAction, "On"
}


WatcherRecordPointerAction(*) {
    previous := UseMonitorDpi()
    try {
        state := ReadWatcherState()
        if (state && state.Rect && MouseInsideRect(state.Rect, 8))
            DismissWatchedMenu(state)
    } finally RestoreDpi(previous)
}

PreviewCurrentMenuItemWithQuickLook(*) {

    if (!HFE_STATE.QuickLookEnabled || !HFE_MENU.CurrentPreviewPath)
        return false

    PreviewPathWithQuickLook(HFE_MENU.CurrentPreviewPath)
    return true
}

RecordPointerAction(*) {

    if (!HFE_STATE.Enabled || HFE_STATE.Paused)
        return
    if !HFE_MENU.MenuShowing
        SetTimer WatchMouse, -HFE_CFG.TRACK_MS
    if (HFE_MENU.MenuShowing && QueueOpenFolderFromCurrentMenuClick())
        return

    previous := UseMonitorDpi()
    try {
        if GetDesktopFolderUnderMouse()
            HFE_STATE.LastPointerActionTick := A_TickCount
    } finally RestoreDpi(previous)
}

SetupMenuMouseHook() {
    static WH_MSGFILTER := -1

    if (HFE_MENU.MenuMouseHookHandle)
        return true

    HFE_MENU.MenuMouseHookCallback := CallbackCreate(MenuMouseHookProc, "Fast", 3)
    threadId := DllCall("GetCurrentThreadId", "UInt")
    HFE_MENU.MenuMouseHookHandle := DllCall("SetWindowsHookExW",
        "Int", WH_MSGFILTER,
        "Ptr", HFE_MENU.MenuMouseHookCallback,
        "Ptr", 0,
        "UInt", threadId,
        "Ptr")

    if (!HFE_MENU.MenuMouseHookHandle) {
        CallbackFree(HFE_MENU.MenuMouseHookCallback)
        HFE_MENU.MenuMouseHookCallback := 0
        return false
    }

    return true
}

CleanupMenuMouseHook() {

    if (HFE_MENU.MenuMouseHookHandle) {
        try DllCall("UnhookWindowsHookEx", "Ptr", HFE_MENU.MenuMouseHookHandle, "Int")
        HFE_MENU.MenuMouseHookHandle := 0
    }

    if (HFE_MENU.MenuMouseHookCallback) {
        try CallbackFree(HFE_MENU.MenuMouseHookCallback)
        HFE_MENU.MenuMouseHookCallback := 0
    }

    HFE_MENU.MenuMouseSuppressClickUntil := 0
}

MenuMouseHookProc(nCode, wParam, lParam) {
    static MSGF_MENU := 2
    static WM_LBUTTONDOWN := 0x0201
    static WM_LBUTTONUP := 0x0202

    if (nCode = MSGF_MENU && lParam) {
        message := NumGet(lParam, A_PtrSize, "UInt")
        if (HFE_MENU.MenuShowing && HandleBrowseInput(message, lParam))
            return 1

        if (message = WM_LBUTTONUP && A_TickCount <= HFE_MENU.MenuMouseSuppressClickUntil) {
            HFE_MENU.MenuMouseSuppressClickUntil := 0
            return 1
        }

        if (HFE_MENU.MenuShowing && message = WM_LBUTTONDOWN && QueueOpenFolderFromCurrentMenuClick()) {
            HFE_MENU.MenuMouseSuppressClickUntil := A_TickCount + HFE_CFG.MENU_MOUSE_SUPPRESS_MS
            return 1
        }
    }

    return DllCall("CallNextHookEx",
        "Ptr", HFE_MENU.MenuMouseHookHandle,
        "Int", nCode,
        "UPtr", wParam,
        "Ptr", lParam,
        "Ptr")
}

QueueOpenFolderFromCurrentMenuClick() {
    path := GetFolderPathFromMenuPoint()
    if (!path)
        return false

    QueueMenuFolderOpen(path)
    return true
}

QueueMenuFolderOpen(path) {

    if (!path)
        return false

    if (path = HFE_MENU.PendingMenuOpenClickPath && A_TickCount - HFE_MENU.PendingMenuOpenClickTick < HFE_CFG.MENU_OPEN_CLICK_DEBOUNCE_MS) {
        DismissActiveMenu()
        return true
    }

    HFE_MENU.PendingMenuOpenClickPath := path
    HFE_MENU.PendingMenuOpenClickTick := A_TickCount
    PrepareShellForegroundOpen()
    DismissActiveMenu()
    OpenPath(path)

    return true
}

DismissActiveMenu() {
    ended := false
    try ended := DllCall("User32\EndMenu", "Int")
    if (!ended) {
        try Send "{Esc}"
    }
}

DestroyActiveMenuHandles() {

    for menuObj in HFE_MENU.ActiveMenus {
        hMenu := 0
        try hMenu := menuObj.Handle
        if (hMenu)
            try DllCall("User32\DestroyMenu", "Ptr", hMenu, "Int")
    }
}

GetFolderPathFromMenuPoint() {

    pt := Buffer(8, 0)
    if (!DllCall("User32\GetCursorPos", "Ptr", pt.Ptr, "Int"))
        return ""

    point := NumGet(pt, 0, "Int64")
    for menuObj in HFE_MENU.ActiveMenus {
        hMenu := menuObj.Handle
        if (!hMenu)
            continue

        position := DllCall("User32\MenuItemFromPoint", "Ptr", 0, "Ptr", hMenu, "Int64", point, "Int")
        if (position < 0 || !MenuItemCanOpenFolderOnClick(hMenu, position))
            continue

        key := MenuPreviewKey("pos", hMenu, position)
        if (!HFE_MENU.MenuPreviewByKey.Has(key))
            continue

        path := HFE_MENU.MenuPreviewByKey[key]
        if (!path || !DirExist(path))
            continue

        HFE_MENU.CurrentMenuHandle := hMenu
        HFE_MENU.CurrentMenuPosition := position
        HFE_MENU.CurrentPreviewPath := path
        return path
    }

    return ""
}

MenuItemCanOpenFolderOnClick(hMenu, position) {

    if (!hMenu || position < 0)
        return false

    key := MenuPreviewKey("pos", hMenu, position)
    return HFE_MENU.MenuOpenOnClickByKey.Has(key) ? HFE_MENU.MenuOpenOnClickByKey[key] : false
}

ShouldBlockHoverForPointerAction() {

    if (GetKeyState("LButton", "P"))
        return true

    return A_TickCount - HFE_STATE.LastPointerActionTick < HFE_CFG.POINTER_BLOCK_MS
}

ShouldBlockHoverForContextMenu() {

    if (GetKeyState("RButton", "P") || GetKeyState("AppsKey", "P")) {
        HFE_STATE.LastContextActionTick := A_TickCount
        return true
    }

    if (GetKeyState("Shift", "P") && GetKeyState("F10", "P")) {
        HFE_STATE.LastContextActionTick := A_TickCount
        return true
    }

    if (A_TickCount - HFE_STATE.LastContextActionTick < HFE_CFG.CONTEXT_BLOCK_MS)
        return true

    if (NativeMenuVisible())
        return true

    return false
}

NativeMenuVisible() {
    return DllCall("User32\FindWindowExW", "Ptr", 0, "Ptr", 0, "Str", "#32768", "Ptr", 0, "Ptr") != 0
}

ResetHoverState() {

    HFE_STATE.LastCandidateKey := ""
    HFE_STATE.HoverStartedAt := 0
    HFE_STATE.LastShownKey := ""
}

ResetMenuSelectionState() {
    HideMenuTip()

    HFE_MENU.CurrentPreviewPath := ""
    HFE_MENU.CurrentMenuHandle := 0
    HFE_MENU.CurrentMenuPosition := -1
}

ShowFolderMenu(folderPath, iconRect := false, page := 1, depth := 1, origin := false) {

    if (HFE_MENU.MenuShowing || !folderPath || !DirExist(folderPath))
        return

    previous := UseMonitorDpi()
    try DisplayFolderMenu(folderPath, iconRect, page, depth, origin)
    finally RestoreDpi(previous)
}

DisplayFolderMenu(folderPath, iconRect, page, depth, origin) {
    profileTick := ProfileStart()
    visibleTick := 0
    HFE_MENU.Layout := MenuMetrics()
    HFE_MENU.MenuShowing := true
    HFE_MENU.Aim := 0
    ResetMenuSelectionState()
    HFE_MENU.ActiveMenus := []
    HFE_MENU.LazyMenuByHandle := Map()
    HFE_MENU.MenuPreviewByKey := Map()
    HFE_MENU.MenuOpenOnClickByKey := Map()
    HFE_MENU.MenuFolderByHandle := Map()

    try {
        rootMenu := CreateFolderMenu(folderPath, depth, true, page)
        MouseGetPos &mouseX, &mouseY
        if origin {
            mouseX := origin.X
            mouseY := origin.Y
        } else if (iconRect) {
            menuPoint := MakeRootMenuPointAwayFromIcon(iconRect, mouseX, mouseY)
            mouseX := menuPoint.X
            mouseY := menuPoint.Y
        }

        WriteWatcherState(folderPath, iconRect)
        EnsureWatcherAlive()
        SetupMenuMouseHook()
        ProfileEnd("menu.create", profileTick, folderPath)
        profileTick := 0
        visibleTick := ProfileStart()
        rootMenu.Show(mouseX, mouseY)
    } catch as err {
        ProfileEnd("menu.error", visibleTick ? visibleTick : profileTick, err.Message)
    } finally {
        HideMenuTip()
        HFE_MENU.Tips := Map()
        HFE_MENU.PageOrigins := Map()
        HFE_MENU.Pages := Map()
        CleanupMenuMouseHook()
        DestroyActiveMenuHandles()
        HFE_MENU.ActiveMenus := []
        HFE_MENU.LazyMenuByHandle := Map()
        HFE_MENU.MenuPreviewByKey := Map()
        HFE_MENU.MenuOpenOnClickByKey := Map()
        HFE_MENU.MenuFolderByHandle := Map()
        ResetMenuSelectionState()
        TrimPathIconCache()
        HFE_MENU.MenuShowing := false
        ClearWatcherState()
        if (profileTick)
            ProfileEnd("menu.create", profileTick, folderPath)
        if (visibleTick)
            ProfileEnd("menu.visible", visibleTick, folderPath)
    }
    if HFE_MENU.NextAction {
        action := HFE_MENU.NextAction
        HFE_MENU.NextAction := 0
        SetTimer action, -1
    }
}

CreateFolderMenu(folderPath, depth, populateNow := false, page := 1) {

    folderMenu := Menu()
    HFE_MENU.ActiveMenus.Push(folderMenu)
    HFE_MENU.MenuFolderByHandle[folderMenu.Handle] := folderPath

    if (populateNow)
        PopulateFolderMenu(folderMenu, folderPath, depth, page)
    else
        AddLazyMenuPlaceholder(folderMenu, folderPath, depth, page)

    return folderMenu
}

AddLazyMenuPlaceholder(folderMenu, folderPath, depth, page := 1) {

    loadingLabel := MenuText("loading")
    folderMenu.Add(loadingLabel, NoOpCallback)
    folderMenu.Disable(loadingLabel)
    HFE_MENU.LazyMenuByHandle[folderMenu.Handle] := { Menu: folderMenu, Path: folderPath, Depth: depth, Page: page, Populated: false }
}

HandleInitMenuPopup(wParam, lParam, msg, hwnd) {

    hMenu := wParam
    if (!HFE_MENU.LazyMenuByHandle.Has(hMenu))
        return

    info := HFE_MENU.LazyMenuByHandle[hMenu]
    if (info.Populated)
        return

    info.Menu.Delete()
    PopulateFolderMenu(info.Menu, info.Path, info.Depth, info.Page)
    info.Populated := true
    HFE_MENU.LazyMenuByHandle[hMenu] := info
}

PopulateFolderMenu(folderMenu, folderPath, depth, page := 1) {

    profileTick := ProfileStart()
    openLabel := MenuText("openFolder")
    AddPathMenuItem(folderMenu, openLabel, OpenRegisteredMenuPath, folderPath, true)
    folderMenu.Add()

    entries := CollectMenuEntries(folderPath)
    if (entries.ReadError) {
        AddDisabledItem(folderMenu, MenuText("readError"))
        return ProfileReturn("menu.populate", profileTick, folderMenu, "read_error")
    }

    layout := HFE_MENU.Layout ? HFE_MENU.Layout : MenuMetrics()
    items := OrderedItems(folderPath, entries)
    totalItems := items.Length
    cap := PageCapacity(layout)
    totalPages := Max(1, Ceil(totalItems / cap))
    page := Min(Max(page, 1), totalPages)
    pageStart := (page - 1) * cap + 1
    pageEnd := Min(totalItems, pageStart + cap - 1)
    width := MenuWidth(items, pageStart, pageEnd, layout)
    origin := {}
    HFE_MENU.Pages[folderMenu.Handle] := {Handle:folderMenu.Handle, Path:folderPath, Depth:depth,
        Number:page, Total:totalPages, Origin:origin}
    if (totalPages > 1) {
        HFE_MENU.PageOrigins[folderMenu.Handle] := origin
        AddDisabledItem(folderMenu, MenuText("page", page, totalPages))
        if (page > 1)
            folderMenu.Add(T("上一页(&P)", "&Previous page"), SwitchPage.Bind(origin, folderPath, depth, page - 1))
        if (page < totalPages)
            folderMenu.Add(MenuText("nextPage"), SwitchPage.Bind(origin, folderPath, depth, page + 1))
        folderMenu.Add()
    }

    used := Map()
    used.CaseSense := "Off"
    for reserved in [openLabel, MenuText("nextPage"), T("上一页(&P)", "&Previous page"), MenuText("page", page, totalPages)]
        used[reserved] := true
    labels := []
    counts := Map()
    counts.CaseSense := "Off"
    Loop pageEnd - pageStart + 1 {
        n := pageStart + A_Index - 1
        item := items[n]
        base := MakeMenuLabel(item.Name, width)
        labels.Push(base)
        counts[base] := counts.Get(base, 0) + 1
    }
    added := false
    Loop pageEnd - pageStart + 1 {
        itemNumber := pageStart + A_Index - 1
        entry := items[itemNumber]
        isFolder := entry.Folder
        base := labels[A_Index]
        label := UniqueMenuLabel(entry.Name, base, counts[base], used)
        if ((HFE_CFG.INFO && !isFolder) || MenuLabelDisplayWidth(StripMenuLabelHiddenExt(entry.Name)) > width) {
            pos := DllCall("GetMenuItemCount", "Ptr", folderMenu.Handle, "Int")
            HFE_MENU.Tips[MenuPreviewKey("pos", folderMenu.Handle, pos)] := entry
        }

        if (isFolder) {
            if (depth < HFE_CFG.MAX_DEPTH) {
                submenu := CreateFolderMenu(entry.Path, depth + 1)
                AddPathMenuItem(folderMenu, label, submenu, entry.Path, true, true)
            } else {
                AddPathMenuItem(folderMenu, label, OpenRegisteredMenuPath, entry.Path, true)
            }
        } else {
            AddPathMenuItem(folderMenu, label, OpenRegisteredMenuPath, entry.Path, false)
        }

        added := true
    }

    if (!added)
        AddDisabledItem(folderMenu, MenuText("empty"))

    ProfileEnd("menu.populate", profileTick, "items=" totalItems)
    return
}

UniqueMenuLabel(name, base, count, used) {
    if (count > 1 && StripMenuLabelHiddenExt(name) != name)
        base .= GetFileExtensionWithDot(name)
    label := base
    index := 1
    while (used.Has(label) || RegExMatch(label, "^\d+&$")) {
        index += 1
        label := base " (" index ")"
    }
    used[label] := true
    return label
}

SwitchPage(origin, path, depth, page, *) {
    SetTimer ShowFolderMenu.Bind(path, false, page, depth, origin.HasOwnProp("X") ? origin : false), -1
}

RememberPageOrigin(hMenu) {
    if !HFE_MENU.PageOrigins.Has(hMenu)
        return
    origin := HFE_MENU.PageOrigins[hMenu]
    if origin.HasOwnProp("X")
        return
    rect := Buffer(16)
    if DllCall("User32\GetMenuItemRect", "Ptr", 0, "Ptr", hMenu, "UInt", 0, "Ptr", rect, "Int") {
        origin.X := NumGet(rect, 0, "Int")
        origin.Y := NumGet(rect, 4, "Int")
    }
}

HideMenuTip() {
    if HFE_MENU.TipVisible {
        ToolTip()
        HFE_MENU.TipVisible := false
    }
}

ShowMenuTip(hMenu, position) {
    HideMenuTip()
    key := MenuPreviewKey("pos", hMenu, position)
    if !HFE_MENU.Tips.Has(key)
        return
    rect := Buffer(16)
    if DllCall("User32\GetMenuItemRect", "Ptr", 0, "Ptr", hMenu, "UInt", position, "Ptr", rect, "Int") {
        entry := HFE_MENU.Tips[key]
        ToolTip ItemDetails(entry.Path, entry.Name), NumGet(rect, 8, "Int") + 6, NumGet(rect, 4, "Int")
        HFE_MENU.TipVisible := true
    }
}

AddPathMenuItem(folderMenu, label, action, itemPath, isFolder, openOnClick := false) {
    position := DllCall("GetMenuItemCount", "Ptr", folderMenu.Handle, "Int")
    folderMenu.Add(label, action)
    RegisterMenuPreviewPath(folderMenu, position, itemPath, openOnClick)
    if HFE_CFG.SHOW_ICONS
        SetMenuItemShellIcon(folderMenu, label, itemPath, isFolder)
}

RegisterMenuPreviewPath(folderMenu, position, itemPath, openOnClick := false) {

    hMenu := folderMenu.Handle
    if (!hMenu || position < 0)
        return

    posKey := MenuPreviewKey("pos", hMenu, position)
    HFE_MENU.MenuPreviewByKey[posKey] := itemPath
    HFE_MENU.MenuOpenOnClickByKey[posKey] := openOnClick

    itemId := DllCall("GetMenuItemID", "Ptr", hMenu, "Int", position, "UInt")
    if (itemId != 0xFFFFFFFF) {
        idKey := MenuPreviewKey("id", hMenu, itemId)
        shortIdKey := MenuPreviewKey("id", hMenu, itemId & 0xFFFF)
        HFE_MENU.MenuPreviewByKey[idKey] := itemPath
        HFE_MENU.MenuPreviewByKey[shortIdKey] := itemPath
        HFE_MENU.MenuOpenOnClickByKey[idKey] := openOnClick
        HFE_MENU.MenuOpenOnClickByKey[shortIdKey] := openOnClick
    }
}

MenuPreviewKey(kind, hMenu, value) {
    return kind ":" hMenu ":" value
}

HandleMenuSelect(wParam, lParam, msg, hwnd) {
    static MF_POPUP := 0x0010
    static MF_SEPARATOR := 0x0800

    if (!HFE_MENU.MenuShowing)
        return

    if (!lParam) {
        ResetMenuSelectionState()
        return
    }

    flags := (wParam >> 16) & 0xFFFF
    if (flags & MF_SEPARATOR) {
        ResetMenuSelectionState()
        return
    }

    itemValue := wParam & 0xFFFF
    keyKind := (flags & MF_POPUP) ? "pos" : "id"
    HFE_MENU.CurrentMenuHandle := lParam
    HFE_MENU.CurrentMenuPosition := (flags & MF_POPUP) ? itemValue : GetMenuPositionByItemId(lParam, itemValue)
    RememberPageOrigin(lParam)
    ShowMenuTip(lParam, HFE_MENU.CurrentMenuPosition)
    key := MenuPreviewKey(keyKind, lParam, itemValue)
    if (HFE_MENU.MenuPreviewByKey.Has(key)) {
        HFE_MENU.CurrentPreviewPath := HFE_MENU.MenuPreviewByKey[key]
        return
    }

    HFE_MENU.CurrentPreviewPath := ""
}

HandleMenuChar(wParam, lParam, msg, hwnd) {
    static VK_SPACE := 0x20
    static MNC_SELECT := 3

    if (!HFE_MENU.MenuShowing)
        return

    charCode := wParam & 0xFFFF
    if (charCode = VK_SPACE) {
        position := TryUpdatePreviewPathFromMenuPoint(lParam, hwnd)
        if (position < 0 && lParam = HFE_MENU.CurrentMenuHandle)
            position := HFE_MENU.CurrentMenuPosition

        PreviewCurrentMenuItemWithQuickLook()
        if (position < 0)
            position := 0

        return (MNC_SELECT << 16) | (position & 0xFFFF)
    }

    return
}

SetMenuSelectionFromPosition(hMenu, position) {

    key := MenuPreviewKey("pos", hMenu, position)
    HFE_MENU.CurrentMenuHandle := hMenu
    HFE_MENU.CurrentMenuPosition := position
    if (HFE_MENU.MenuPreviewByKey.Has(key))
        HFE_MENU.CurrentPreviewPath := HFE_MENU.MenuPreviewByKey[key]
    else
        HFE_MENU.CurrentPreviewPath := ""
}

TryUpdatePreviewPathFromMenuPoint(hMenu, hwnd) {

    if (!hMenu)
        return -1

    pt := Buffer(8, 0)
    if (!DllCall("User32\GetCursorPos", "Ptr", pt.Ptr, "Int"))
        return -1

    position := DllCall("User32\MenuItemFromPoint", "Ptr", 0, "Ptr", hMenu, "Int64", NumGet(pt, 0, "Int64"), "Int")
    if (position < 0)
        return -1

    HFE_MENU.CurrentMenuHandle := hMenu
    HFE_MENU.CurrentMenuPosition := position
    key := MenuPreviewKey("pos", hMenu, position)
    if (HFE_MENU.MenuPreviewByKey.Has(key))
        HFE_MENU.CurrentPreviewPath := HFE_MENU.MenuPreviewByKey[key]
    else
        HFE_MENU.CurrentPreviewPath := ""

    return position
}

GetMenuPositionByItemId(hMenu, itemId) {
    count := DllCall("GetMenuItemCount", "Ptr", hMenu, "Int")
    if (count <= 0)
        return -1

    Loop count {
        position := A_Index - 1
        currentId := DllCall("GetMenuItemID", "Ptr", hMenu, "Int", position, "UInt")
        if (currentId = itemId || (currentId & 0xFFFF) = itemId)
            return position
    }

    return -1
}

MakeMenuLabel(name, limit := 0) {
    if !limit
        limit := HFE_CFG.MENU_LABEL_MAX_WIDTH
    name := StripMenuLabelHiddenExt(name)
    length := StrLen(name)
    if (limit <= 3 || MenuLabelDisplayWidth(name) <= limit)
        return EscapeMenuText(name)

    budget := limit - 2
    headBudget := Ceil(budget / 2)
    tailBudget := budget - headBudget

    used := 0
    i := 1
    while (i <= length) {
        w := Ord(SubStr(name, i, 1)) > 0xFF ? 2 : 1
        if (used + w > headBudget)
            break
        used += w
        i += 1
    }
    if (i > 1 && (NumGet(StrPtr(name), (i - 2) * 2, "UShort") >> 10) = 0x36)
        i -= 1
    head := SubStr(name, 1, i - 1)

    used := 0
    j := length
    while (j >= i) {
        w := Ord(SubStr(name, j, 1)) > 0xFF ? 2 : 1
        if (used + w > tailBudget)
            break
        used += w
        j -= 1
    }
    if (j < length && (NumGet(StrPtr(name), j * 2, "UShort") >> 10) = 0x37)
        j += 1
    tail := SubStr(name, j + 1)

    return EscapeMenuText(head "…" tail)
}

StripMenuLabelHiddenExt(name) {
    if HFE_CFG.SHOW_EXT
        return name

    ext := GetFileExtensionWithDot(name)
    if (!ext || !HFE_CFG.MENU_LABEL_HIDDEN_EXTS.Has(StrLower(ext)))
        return name

    stripped := SubStr(name, 1, StrLen(name) - StrLen(ext))
    return stripped != "" ? stripped : name
}

MenuLabelDisplayWidth(text) {
    width := 0
    Loop Parse text
        width += Ord(A_LoopField) > 0xFF ? 2 : 1
    return width
}

EscapeMenuText(text) {
    return StrReplace(text, "&", "&&")
}

AddDisabledItem(folderMenu, label) {
    itemName := EscapeMenuText(label)
    folderMenu.Add(itemName, NoOpCallback)
    folderMenu.Disable(itemName)
}

NoOpCallback(*) {
    return 0
}
