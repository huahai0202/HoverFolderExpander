SetupPointerActionHooks() {
    try Hotkey "~LButton", RecordPointerAction, "On"
}

SetupWatcherPointerActionHooks() {
    try Hotkey "~LButton", WatcherRecordPointerAction, "On"
}

WatcherRecordPointerAction(*) {
    state := ReadWatcherState()
    if (state && state.Rect && MouseInsideRect(state.Rect, 8)) {
        Send "{Esc}"
    }
}

PreviewCurrentMenuItemWithQuickLook(*) {

    if (!HFE_MENU.CurrentPreviewPath)
        return false

    PreviewPathWithQuickLook(HFE_MENU.CurrentPreviewPath)
    return true
}

RecordPointerAction(*) {

    if (HFE_MENU.MenuShowing && QueueOpenFolderFromCurrentMenuClick())
        return

    if (GetDesktopFolderUnderMouse())
        HFE_STATE.LastPointerActionTick := A_TickCount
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
    path := GetFolderPathFromCurrentMenuClick()
    if (!path)
        return false

    QueueMenuFolderOpen(path)
    return true
}

GetFolderPathFromCurrentMenuClick() {

    if (!HFE_MENU.MenuShowing)
        return ""

    return GetFolderPathFromMenuPoint()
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
    try return WinGetList("ahk_class #32768").Length > 0
    return false
}

ResetHoverState() {

    HFE_STATE.LastCandidateKey := ""
    HFE_STATE.HoverStartedAt := 0
    HFE_STATE.LastShownKey := ""
}

ResetMenuSelectionState() {

    HFE_MENU.CurrentPreviewPath := ""
    HFE_MENU.CurrentMenuHandle := 0
    HFE_MENU.CurrentMenuPosition := -1
}

ShowFolderMenu(folderPath, iconRect := false) {

    if (HFE_MENU.MenuShowing || !folderPath || !DirExist(folderPath))
        return

    profileTick := ProfileStart()
    visibleTick := 0
    HFE_MENU.MenuShowing := true
    ResetMenuSelectionState()
    HFE_MENU.ActiveMenus := []
    HFE_MENU.LazyMenuByHandle := Map()
    HFE_MENU.MenuPreviewByKey := Map()
    HFE_MENU.MenuOpenOnClickByKey := Map()
    HFE_MENU.MenuJumpTextByKey := Map()
    HFE_MENU.MenuMnemonicPositionByKey := Map()
    HFE_MENU.MenuFolderByHandle := Map()
    ResetMenuCharBuffer()

    try {
        rootMenu := CreateFolderMenu(folderPath, 1, true)
        MouseGetPos &mouseX, &mouseY
        if (iconRect) {
            menuPoint := MakeRootMenuPointAwayFromIcon(iconRect, mouseX, mouseY)
            mouseX := menuPoint.X
            mouseY := menuPoint.Y
        }

        WriteWatcherState(folderPath, iconRect)
        SetupMenuMouseHook()
        ProfileEnd("menu.create", profileTick, folderPath)
        profileTick := 0
        visibleTick := ProfileStart()
        rootMenu.Show(mouseX, mouseY)
    } catch {
    } finally {
        CleanupMenuMouseHook()
        HFE_MENU.ActiveMenus := []
        HFE_MENU.LazyMenuByHandle := Map()
        HFE_MENU.MenuPreviewByKey := Map()
        HFE_MENU.MenuOpenOnClickByKey := Map()
        HFE_MENU.MenuJumpTextByKey := Map()
        HFE_MENU.MenuMnemonicPositionByKey := Map()
        HFE_MENU.MenuFolderByHandle := Map()
        ResetMenuCharBuffer()
        ResetMenuSelectionState()
        TrimPathIconCache()
        HFE_MENU.MenuShowing := false
        ClearWatcherState()
        if (profileTick)
            ProfileEnd("menu.create", profileTick, folderPath)
        if (visibleTick)
            ProfileEnd("menu.visible", visibleTick, folderPath)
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
    searchLabel := MenuText("search")
    folderMenu.Add(searchLabel, OpenSearchFromMenuCallback.Bind(folderPath))
    folderMenu.Add()

    openLabel := MenuText("openFolder")
    AddPathMenuItem(folderMenu, openLabel, OpenRegisteredMenuPath, folderPath, true)
    folderMenu.Add()

    entries := CollectMenuEntries(folderPath)
    if (entries.ReadError) {
        AddDisabledItem(folderMenu, MenuText("readError"))
        return ProfileReturn("menu.populate", profileTick, folderMenu, "read_error")
    }

    totalItems := entries.Folders.Length + entries.Files.Length
    totalPages := Max(1, Ceil(totalItems / HFE_CFG.MAX_ITEMS_PER_MENU))
    page := Min(Max(page, 1), totalPages)
    pageStart := (page - 1) * HFE_CFG.MAX_ITEMS_PER_MENU + 1
    pageEnd := Min(totalItems, pageStart + HFE_CFG.MAX_ITEMS_PER_MENU - 1)

    if (totalPages > 1) {
        AddDisabledItem(folderMenu, MenuText("page", page, totalPages))
        if (page < totalPages)
            AddPageNavigationItem(folderMenu, MenuText("nextPage"), folderPath, depth, page + 1)
        folderMenu.Add()
    }

    added := false
    Loop pageEnd - pageStart + 1 {
        itemNumber := pageStart + A_Index - 1
        visibleIndex := itemNumber - pageStart + 1
        folderCount := entries.Folders.Length
        isFolder := itemNumber <= folderCount
        entry := isFolder ? entries.Folders[itemNumber] : entries.Files[itemNumber - folderCount]
        label := EscapeMenuTextWithMnemonic(entry.Name, visibleIndex)
        mnemonicChar := visibleIndex >= 1 && visibleIndex <= 9 ? visibleIndex "" : ""

        if (isFolder) {
            if (depth < HFE_CFG.MAX_DEPTH) {
                submenu := CreateFolderMenu(entry.Path, depth + 1)
                AddPathMenuItem(folderMenu, label, submenu, entry.Path, true, true, mnemonicChar)
            } else {
                AddPathMenuItem(folderMenu, label, OpenRegisteredMenuPath, entry.Path, true, false, mnemonicChar)
            }
        } else {
            AddPathMenuItem(folderMenu, label, OpenRegisteredMenuPath, entry.Path, false, false, mnemonicChar)
        }

        added := true
    }

    if (!added)
        AddDisabledItem(folderMenu, MenuText("empty"))

    ProfileEnd("menu.populate", profileTick, "items=" totalItems)
    return
}

AddPageNavigationItem(folderMenu, label, folderPath, depth, page) {
    submenu := CreateFolderMenu(folderPath, depth, false, page)
    folderMenu.Add(label, submenu)
}

AddPathMenuItem(folderMenu, label, action, itemPath, isFolder, openOnClick := false, mnemonicChar := "") {
    position := DllCall("GetMenuItemCount", "Ptr", folderMenu.Handle, "Int")
    folderMenu.Add(label, action)
    RegisterMenuPreviewPath(folderMenu, position, itemPath, openOnClick, GetFileNameForMenuJump(itemPath), mnemonicChar)
    SetMenuItemShellIcon(folderMenu, label, itemPath, isFolder)
}

RegisterMenuPreviewPath(folderMenu, position, itemPath, openOnClick := false, jumpText := "", mnemonicChar := "") {

    hMenu := folderMenu.Handle
    if (!hMenu || position < 0)
        return

    posKey := MenuPreviewKey("pos", hMenu, position)
    HFE_MENU.MenuPreviewByKey[posKey] := itemPath
    HFE_MENU.MenuOpenOnClickByKey[posKey] := openOnClick
    HFE_MENU.MenuJumpTextByKey[posKey] := jumpText
    if (mnemonicChar)
        HFE_MENU.MenuMnemonicPositionByKey[MenuPreviewKey("mnemonic", hMenu, mnemonicChar)] := position

    itemId := DllCall("GetMenuItemID", "Ptr", hMenu, "Int", position, "UInt")
    if (itemId != 0xFFFFFFFF) {
        idKey := MenuPreviewKey("id", hMenu, itemId)
        shortIdKey := MenuPreviewKey("id", hMenu, itemId & 0xFFFF)
        HFE_MENU.MenuPreviewByKey[idKey] := itemPath
        HFE_MENU.MenuPreviewByKey[shortIdKey] := itemPath
        HFE_MENU.MenuOpenOnClickByKey[idKey] := openOnClick
        HFE_MENU.MenuOpenOnClickByKey[shortIdKey] := openOnClick
        HFE_MENU.MenuJumpTextByKey[idKey] := jumpText
        HFE_MENU.MenuJumpTextByKey[shortIdKey] := jumpText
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
    key := MenuPreviewKey(keyKind, lParam, itemValue)
    if (HFE_MENU.MenuPreviewByKey.Has(key)) {
        HFE_MENU.CurrentPreviewPath := HFE_MENU.MenuPreviewByKey[key]
        return
    }

    fallbackKey := MenuPreviewKey("pos", lParam, itemValue)
    HFE_MENU.CurrentPreviewPath := HFE_MENU.MenuPreviewByKey.Has(fallbackKey) ? HFE_MENU.MenuPreviewByKey[fallbackKey] : ""
}

HandleMenuChar(wParam, lParam, msg, hwnd) {
    static VK_SPACE := 0x20
    static VK_SLASH := 0x2F
    static MNC_IGNORE := 0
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

    if (charCode = VK_SLASH) {
        QueueOpenSearchFromMenu(lParam)
        position := HFE_MENU.CurrentMenuPosition >= 0 ? HFE_MENU.CurrentMenuPosition : 0
        return (MNC_SELECT << 16) | (position & 0xFFFF)
    }

    char := Chr(charCode)
    mnemonicPosition := FindMenuMnemonicPosition(lParam, char)
    if (mnemonicPosition >= 0) {
        SetMenuSelectionFromPosition(lParam, mnemonicPosition)
        return (MNC_SELECT << 16) | (mnemonicPosition & 0xFFFF)
    }

    position := MatchMenuCharBuffer(lParam, char)
    if (position >= 0)
        return (MNC_SELECT << 16) | (position & 0xFFFF)

    if (IsMenuJumpCharacter(char))
        return (MNC_IGNORE << 16)

    return
}

ResetMenuCharBuffer() {
    HFE_MENU.MenuCharBuffer := ""
    HFE_MENU.MenuCharTick := 0
    HFE_MENU.MenuCharHandle := 0
}

IsMenuJumpCharacter(char) {
    return RegExMatch(char, "i)^[a-z0-9]$")
}

FindMenuMnemonicPosition(hMenu, char) {
    if (!hMenu || !RegExMatch(char, "^[1-9]$"))
        return -1

    key := MenuPreviewKey("mnemonic", hMenu, char)
    if (!HFE_MENU.MenuMnemonicPositionByKey.Has(key))
        return -1

    return HFE_MENU.MenuMnemonicPositionByKey[key]
}

MatchMenuCharBuffer(hMenu, char) {

    if (!hMenu || !IsMenuJumpCharacter(char))
        return -1

    now := A_TickCount
    if (hMenu != HFE_MENU.MenuCharHandle || now - HFE_MENU.MenuCharTick > HFE_CFG.MENU_CHAR_BUFFER_MS)
        HFE_MENU.MenuCharBuffer := ""

    HFE_MENU.MenuCharHandle := hMenu
    HFE_MENU.MenuCharTick := now
    HFE_MENU.MenuCharBuffer .= StrLower(char)

    position := FindMenuJumpMatch(hMenu, HFE_MENU.MenuCharBuffer, true)
    if (position < 0)
        position := FindMenuJumpMatch(hMenu, HFE_MENU.MenuCharBuffer, false)
    if (position < 0 && StrLen(HFE_MENU.MenuCharBuffer) > 1) {
        HFE_MENU.MenuCharBuffer := StrLower(char)
        position := FindMenuJumpMatch(hMenu, HFE_MENU.MenuCharBuffer, true)
        if (position < 0)
            position := FindMenuJumpMatch(hMenu, HFE_MENU.MenuCharBuffer, false)
    }

    if (position >= 0)
        SetMenuSelectionFromPosition(hMenu, position)

    return position
}

FindMenuJumpMatch(hMenu, query, prefixOnly) {

    if (!query)
        return -1

    count := DllCall("GetMenuItemCount", "Ptr", hMenu, "Int")
    if (count <= 0)
        return -1

    start := HFE_MENU.CurrentMenuHandle = hMenu && HFE_MENU.CurrentMenuPosition >= 0 ? HFE_MENU.CurrentMenuPosition + 1 : 0
    Loop count {
        position := Mod(start + A_Index - 1, count)
        key := MenuPreviewKey("pos", hMenu, position)
        if (!HFE_MENU.MenuJumpTextByKey.Has(key))
            continue

        text := StrLower(HFE_MENU.MenuJumpTextByKey[key])
        if (!text)
            continue

        if (prefixOnly && SubStr(text, 1, StrLen(query)) = query)
            return position
        if (!prefixOnly && InStr(text, query))
            return position
    }

    return -1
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

QueueOpenSearchFromMenu(hMenu := 0) {

    rootPath := GetSearchRootPathFromMenu(hMenu)
    QueueOpenSearchFromPath(rootPath)
}

QueueOpenSearchFromPath(rootPath) {

    if (!rootPath)
        return

    HFE_SEARCH.PendingRootPath := rootPath
    DismissActiveMenu()
    SetTimer OpenPendingSearchWindow, -10
}

OpenSearchFromMenuCallback(rootPath, *) {
    QueueOpenSearchFromPath(rootPath)
}

GetSearchRootPathFromMenu(hMenu := 0) {

    if (hMenu && HFE_MENU.MenuFolderByHandle.Has(hMenu))
        return HFE_MENU.MenuFolderByHandle[hMenu]
    if (HFE_MENU.CurrentMenuHandle && HFE_MENU.MenuFolderByHandle.Has(HFE_MENU.CurrentMenuHandle))
        return HFE_MENU.MenuFolderByHandle[HFE_MENU.CurrentMenuHandle]
    if (HFE_MENU.ActiveMenus.Length) {
        try {
            rootHandle := HFE_MENU.ActiveMenus[1].Handle
            if (HFE_MENU.MenuFolderByHandle.Has(rootHandle))
                return HFE_MENU.MenuFolderByHandle[rootHandle]
        }
    }

    return ""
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

EscapeMenuText(text) {
    return StrReplace(text, "&", "&&")
}

EscapeMenuTextWithMnemonic(text, visibleIndex) {
    escaped := EscapeMenuText(text)
    if (visibleIndex >= 1 && visibleIndex <= 9)
        return "&" visibleIndex " " escaped
    return escaped
}

GetFileNameForMenuJump(path) {
    SplitPath(path, &name)
    return name
}

AddDisabledItem(folderMenu, label) {
    itemName := EscapeMenuText(label)
    folderMenu.Add(itemName, NoOpCallback)
    folderMenu.Disable(itemName)
}

NoOpCallback(*) {
    return 0
}
