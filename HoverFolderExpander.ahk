#Requires AutoHotkey v2.0
#SingleInstance Off
Persistent

CoordMode "Mouse", "Screen"
CoordMode "Menu", "Screen"
SetWorkingDir A_ScriptDir

global POLL_MS := 100 ; 鼠标位置轮询间隔，单位毫秒
global HOVER_MS := 220 ; 鼠标停在同一个桌面文件夹上多久后展开菜单，单位毫秒（已修复回收站触发问题）
global POINTER_BLOCK_MS := 900 ; 左键点击桌面文件夹后暂停触发多久，避免双击打开时误弹菜单
global CONTEXT_BLOCK_MS := 900 ; 右键菜单/原生菜单出现后暂停触发多久，避免覆盖系统菜单
global MAX_ITEMS_PER_MENU := 45 ; 每一页菜单最多显示多少个条目，超出后分页
global MAX_DEPTH := 5 ; 子文件夹级联菜单的最大递归层数
global MENU_ICON_SIZE := 16 ; 菜单项图标大小，单位像素
global DESKTOP_HIT_CACHE_MS := 180 ; 鼠标仍在同一桌面图标矩形内时复用命中结果，减少频繁跨进程查询
global ICON_PATH_CACHE_LIMIT := 128 ; exe/lnk/ico/url 这类按路径取图标的缓存上限
global WATCHER_ARG := "--watcher" ; 启动守护进程时使用的命令行标记
global PID_FILE := A_Temp "\HoverFolderExpander.main.pid" ; 主进程 PID 临时文件，用于避免重复运行
global STATE_FILE := A_Temp "\HoverFolderExpander.menu.txt" ; 主进程和守护进程共享的当前菜单状态文件

global Enabled := true
global LastCandidateKey := ""
global HoverStartedAt := 0
global LastShownKey := ""
global MenuShowing := false
global ActiveMenus := []
global CurrentPreviewPath := ""
global CurrentMenuHandle := 0
global CurrentMenuPosition := -1
global LastPointerActionTick := 0
global LastContextActionTick := 0
global WatcherMainPid := 0
global WatcherStateFile := ""
global WatcherLastClosePath := ""
global WatcherLastCloseTick := 0
global IconHandleCache := Map()
global IconPathCacheKeys := []
global LazyMenuByHandle := Map()
global MenuPreviewByKey := Map()
global MenuOpenOnClickByKey := Map()
global MenuMouseHookHandle := 0
global MenuMouseHookCallback := 0
global MenuMouseSuppressClickUntil := 0
global PendingMenuOpenClickPath := ""
global PendingMenuOpenClickTick := 0
global QuickLookExePath := ""
global EXPLORER_ADVANCED_REG := "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
global EXPLORER_INFOTIPS_TRAY_LABEL := "Explorer InfoTips"

if (IsWatcherMode()) {
    StartWatcherMode()
    return
}

StartMain()
return

IsWatcherMode() {
    global WATCHER_ARG
    return A_Args.Length >= 1 && A_Args[1] = WATCHER_ARG
}

StartMain() {
    global POLL_MS

    EnsureSingleMainInstance()
    ClearWatcherState()
    OnMessage(0x0117, HandleInitMenuPopup)
    OnMessage(0x011F, HandleMenuSelect)
    OnMessage(0x0120, HandleMenuChar)
    OnExit CleanupMain
    SetupTray()
    SetupPointerActionHooks()
    LaunchWatcher()
    SetTimer WatchMouse, POLL_MS
}

StartWatcherMode() {
    global POLL_MS, WatcherMainPid, WatcherStateFile, STATE_FILE

    A_IconHidden := true
    WatcherMainPid := A_Args.Length >= 2 ? Integer(A_Args[2]) : 0
    WatcherStateFile := A_Args.Length >= 3 ? A_Args[3] : STATE_FILE
    SetupWatcherPointerActionHooks()
    SetTimer WatchNativeMenuTarget, POLL_MS
}

EnsureSingleMainInstance() {
    global PID_FILE

    currentPid := GetOwnPid()
    KillPreviousMainInstances()

    oldPid := 0
    try oldPid := Integer(Trim(FileRead(PID_FILE)))
    if (oldPid && oldPid != currentPid && ProcessExist(oldPid)) {
        try ProcessClose oldPid
        Sleep 250
    }

    try FileDelete PID_FILE
    FileAppend currentPid, PID_FILE, "UTF-8-RAW"
}

KillPreviousMainInstances() {
    global WATCHER_ARG

    currentPid := GetOwnPid()
    try {
        query := "SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name='AutoHotkey64.exe' OR Name='AutoHotkey.exe' OR Name='AutoHotkey32.exe'"
        for proc in ComObjGet("winmgmts:").ExecQuery(query) {
            commandLine := proc.CommandLine
            if (!commandLine)
                continue
            if (proc.ProcessId != currentPid
                && InStr(commandLine, A_ScriptFullPath)
                && !InStr(commandLine, WATCHER_ARG)) {
                try ProcessClose proc.ProcessId
            }
        }
    }
}

LaunchWatcher() {
    global WATCHER_ARG, STATE_FILE

    command := '"' A_AhkPath '" "' A_ScriptFullPath '" ' WATCHER_ARG ' ' GetOwnPid() ' "' STATE_FILE '"'
    try Run command, , "Hide"
}

GetOwnPid() {
    return DllCall("GetCurrentProcessId", "UInt")
}

CleanupMain(*) {
    global PID_FILE

    ClearWatcherState()
    CleanupMenuMouseHook()
    DestroyIconHandleCache()
    try FileDelete PID_FILE
}

WatchNativeMenuTarget() {
    global WatcherMainPid, WatcherLastClosePath, WatcherLastCloseTick

    if (WatcherMainPid && !ProcessExist(WatcherMainPid))
        ExitApp

    state := ReadWatcherState()
    if (!state) {
        WatcherLastClosePath := ""
        WatcherLastCloseTick := 0
        return
    }
    rootPath := state.Path

    if (MouseOverNativeMenu()) {
        WatcherLastClosePath := ""
        WatcherLastCloseTick := 0
        return
    }

    if (state.Rect && MouseInsideRect(state.Rect, 8)) {
        WatcherLastClosePath := ""
        WatcherLastCloseTick := 0
        return
    }

    candidate := GetDesktopFolderUnderMouse()
    if (candidate && candidate.Path = rootPath) {
        WatcherLastClosePath := ""
        WatcherLastCloseTick := 0
        return
    }

    closeKey := candidate ? candidate.Path : "__outside__"
    if (closeKey != WatcherLastClosePath || A_TickCount - WatcherLastCloseTick > 300) {
        WatcherLastClosePath := closeKey
        WatcherLastCloseTick := A_TickCount
        Send "{Esc}"
    }
}

MouseOverNativeMenu() {
    return GetNativeMenuUnderMouse() != 0
}

GetNativeMenuUnderMouse() {
    MouseGetPos , , &windowHwnd, &controlHwnd, 2

    if (IsNativeMenuWindow(windowHwnd))
        return windowHwnd

    if (controlHwnd && controlHwnd != windowHwnd && IsNativeMenuWindow(controlHwnd))
        return controlHwnd

    return 0
}

MakeMenuGuardRect(menuX, menuY) {
    return {
        Left: menuX - 16,
        Top: menuY - 16,
        Right: menuX + 640,
        Bottom: menuY + 1200
    }
}

IsNativeMenuWindow(hwnd) {
    if (!hwnd)
        return false

    try return WinGetClass("ahk_id " hwnd) = "#32768"
    return false
}

MouseInsideRect(rect, margin := 0) {
    MouseGetPos &mouseX, &mouseY
    return (mouseX >= rect.Left - margin
        && mouseX <= rect.Right + margin
        && mouseY >= rect.Top - margin
        && mouseY <= rect.Bottom + margin)
}

MakeFallbackIconRect(mouseX, mouseY) {
    return {
        Left: mouseX - 48,
        Top: mouseY - 48,
        Right: mouseX + 48,
        Bottom: mouseY + 48
    }
}

MakeRootMenuPointAwayFromIcon(iconRect, fallbackX, fallbackY) {
    gap := 10
    menuX := iconRect.Right + gap
    menuY := iconRect.Top

    if (menuX >= A_ScreenWidth - 40)
        menuX := iconRect.Left - 360 - gap
    if (menuX < 0)
        menuX := fallbackX
    if (menuY < 0)
        menuY := fallbackY
    else if (menuY > A_ScreenHeight - 80)
        menuY := A_ScreenHeight - 80

    return { X: menuX, Y: menuY }
}

WriteWatcherState(folderPath, rect := false) {
    global STATE_FILE

    rectLine := ""
    if (rect)
        rectLine := rect.Left "|" rect.Top "|" rect.Right "|" rect.Bottom

    stateText := folderPath "`n" rectLine
    tempFile := STATE_FILE "." GetOwnPid() ".tmp"
    try FileDelete tempFile
    try {
        FileAppend stateText, tempFile, "UTF-16"
        FileMove tempFile, STATE_FILE, 1
    } catch {
        try FileDelete STATE_FILE
        try FileAppend stateText, STATE_FILE, "UTF-16"
        try FileDelete tempFile
    }
}

ReadWatcherState() {
    global WatcherStateFile
    static cachedSignature := ""
    static cachedState := false

    try {
        signature := GetFileSignature(WatcherStateFile)
        if (!signature) {
            cachedSignature := ""
            cachedState := false
            return false
        }
        if (signature = cachedSignature)
            return cachedState

        text := FileRead(WatcherStateFile)
        cachedSignature := signature

        lines := StrSplit(text, "`n", "`r")
        path := Trim(lines.Length >= 1 ? lines[1] : "", "`r`n`t ")
        path := StrReplace(path, Chr(0xFEFF))
        if (!path) {
            cachedState := false
            return false
        }

        rect := false
        rectLine := lines.Length >= 2 ? Trim(lines[2], "`r`n`t ") : ""
        if (rectLine) {
            parts := StrSplit(rectLine, "|")
            if (parts.Length = 4) {
                rect := {
                    Left: Integer(parts[1]),
                    Top: Integer(parts[2]),
                    Right: Integer(parts[3]),
                    Bottom: Integer(parts[4])
                }
            }
        }

        cachedState := { Path: path, Rect: rect }
        return cachedState
    } catch {
        cachedSignature := ""
        cachedState := false
    }
    return false
}

GetFileSignature(path) {
    data := Buffer(36, 0)
    if (!DllCall("GetFileAttributesExW", "Str", path, "Int", 0, "Ptr", data.Ptr, "Int"))
        return ""

    writeLow := NumGet(data, 20, "UInt")
    writeHigh := NumGet(data, 24, "UInt")
    sizeHigh := NumGet(data, 28, "UInt")
    sizeLow := NumGet(data, 32, "UInt")
    return writeHigh ":" writeLow ":" sizeHigh ":" sizeLow
}

ClearWatcherState() {
    global STATE_FILE

    try FileDelete STATE_FILE
}

WatchMouse() {
    global Enabled, LastCandidateKey, HoverStartedAt, LastShownKey

    if (!Enabled)
        return

    if (ShouldBlockHoverForPointerAction()) {
        LastCandidateKey := ""
        HoverStartedAt := 0
        return
    }

    if (ShouldBlockHoverForContextMenu()) {
        ResetHoverState()
        return
    }

    candidate := GetDesktopFolderUnderMouse()
    if (!candidate) {
        ResetHoverState()
        return
    }

    key := candidate.Path
    if (key != LastCandidateKey) {
        LastCandidateKey := key
        HoverStartedAt := A_TickCount
        return
    }

    if (key = LastShownKey)
        return

    if (A_TickCount - HoverStartedAt >= HOVER_MS) {
        ShowFolderMenu(candidate.Path, candidate.Rect)
        LastShownKey := key
    }
}

SetupPointerActionHooks() {
    try Hotkey "~LButton", RecordPointerAction, "On"
}

SetupWatcherPointerActionHooks() {
    try Hotkey "~LButton", WatcherRecordPointerAction, "On"
}

WatcherRecordPointerAction(*) {
    state := ReadWatcherState()
    if (state && state.Rect && MouseInsideRect(state.Rect, 8)) {
        ; The hook is pass-through (~LButton), so let Explorer handle the real double-click.
        ; We only dismiss our menu; opening here would duplicate Explorer's native open.
        Send "{Esc}"
    }
}

PreviewCurrentMenuItemWithQuickLook(*) {
    global CurrentPreviewPath

    if (!CurrentPreviewPath)
        return false

    PreviewPathWithQuickLook(CurrentPreviewPath)
    return true
}

PreviewPathWithQuickLook(path) {
    global QuickLookExePath

    if (!FileExist(path) && !DirExist(path))
        return false

    if (!QuickLookExePath)
        QuickLookExePath := FindQuickLookExePath()

    if (!QuickLookExePath)
        return false

    try Run QuoteCommandArg(QuickLookExePath) " " QuoteCommandArg(path), , "Hide"
    return true
}

FindQuickLookExePath() {
    runningPath := GetRunningQuickLookPath()
    if (runningPath)
        return runningPath

    localAppData := EnvGet("LOCALAPPDATA")
    programFilesX86 := EnvGet("ProgramFiles(x86)")
    candidates := [
        localAppData "\Programs\QuickLook\QuickLook.exe",
        localAppData "\Microsoft\WindowsApps\QuickLook.exe",
        A_ProgramFiles "\QuickLook\QuickLook.exe",
        programFilesX86 "\QuickLook\QuickLook.exe",
        "QuickLook.exe"
    ]

    for candidate in candidates {
        if (candidate = "QuickLook.exe" || FileExist(candidate))
            return candidate
    }

    return ""
}

GetRunningQuickLookPath() {
    try {
        for proc in ComObjGet("winmgmts:").ExecQuery("SELECT ExecutablePath FROM Win32_Process WHERE Name='QuickLook.exe'") {
            exePath := proc.ExecutablePath
            if (exePath && FileExist(exePath))
                return exePath
        }
    }

    return ""
}

QuoteCommandArg(text) {
    quote := Chr(34)
    return quote StrReplace(text, quote, quote quote) quote
}

RecordPointerAction(*) {
    global LastPointerActionTick, MenuShowing

    if (MenuShowing && QueueOpenFolderFromCurrentMenuClick())
        return

    if (GetDesktopFolderUnderMouse())
        LastPointerActionTick := A_TickCount
}

SetupMenuMouseHook() {
    global MenuMouseHookHandle, MenuMouseHookCallback
    static WH_MSGFILTER := -1

    if (MenuMouseHookHandle)
        return true

    MenuMouseHookCallback := CallbackCreate(MenuMouseHookProc, "Fast", 3)
    threadId := DllCall("GetCurrentThreadId", "UInt")
    MenuMouseHookHandle := DllCall("SetWindowsHookExW",
        "Int", WH_MSGFILTER,
        "Ptr", MenuMouseHookCallback,
        "Ptr", 0,
        "UInt", threadId,
        "Ptr")

    if (!MenuMouseHookHandle) {
        CallbackFree(MenuMouseHookCallback)
        MenuMouseHookCallback := 0
        return false
    }

    return true
}

CleanupMenuMouseHook() {
    global MenuMouseHookHandle, MenuMouseHookCallback, MenuMouseSuppressClickUntil

    if (MenuMouseHookHandle) {
        try DllCall("UnhookWindowsHookEx", "Ptr", MenuMouseHookHandle, "Int")
        MenuMouseHookHandle := 0
    }

    if (MenuMouseHookCallback) {
        try CallbackFree(MenuMouseHookCallback)
        MenuMouseHookCallback := 0
    }

    MenuMouseSuppressClickUntil := 0
}

MenuMouseHookProc(nCode, wParam, lParam) {
    global MenuMouseHookHandle, MenuMouseSuppressClickUntil, MenuShowing
    static MSGF_MENU := 2
    static WM_LBUTTONDOWN := 0x0201
    static WM_LBUTTONUP := 0x0202

    if (nCode = MSGF_MENU && lParam) {
        message := NumGet(lParam, A_PtrSize, "UInt")

        if (message = WM_LBUTTONUP && A_TickCount <= MenuMouseSuppressClickUntil) {
            MenuMouseSuppressClickUntil := 0
            return 1
        }

        if (MenuShowing && message = WM_LBUTTONDOWN && QueueOpenFolderFromCurrentMenuClick()) {
            MenuMouseSuppressClickUntil := A_TickCount + 500
            return 1
        }
    }

    return DllCall("CallNextHookEx",
        "Ptr", MenuMouseHookHandle,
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
    global MenuShowing

    if (!MenuShowing)
        return ""

    return GetFolderPathFromMenuPoint()
}

QueueMenuFolderOpen(path) {
    global PendingMenuOpenClickPath, PendingMenuOpenClickTick

    if (!path)
        return false

    if (path = PendingMenuOpenClickPath && A_TickCount - PendingMenuOpenClickTick < 300) {
        DismissActiveMenu()
        return true
    }

    PendingMenuOpenClickPath := path
    PendingMenuOpenClickTick := A_TickCount
    DismissActiveMenu()
    SetTimer HandleMenuFolderOpenMessage, -10

    return true
}

HandleMenuFolderOpenMessage(wParam := 0, lParam := 0, msg := 0, hwnd := 0) {
    global PendingMenuOpenClickPath

    path := PendingMenuOpenClickPath
    PendingMenuOpenClickPath := ""
    if (!path || !DirExist(path))
        return

    DismissActiveMenu()
    OpenPath(path)
}

DismissActiveMenu() {
    ended := false
    try ended := DllCall("User32\EndMenu", "Int")
    if (!ended) {
        try Send "{Esc}"
    }
}

GetFolderPathFromMenuPoint() {
    global ActiveMenus, CurrentMenuHandle, CurrentMenuPosition, CurrentPreviewPath, MenuPreviewByKey

    pt := Buffer(8, 0)
    if (!DllCall("User32\GetCursorPos", "Ptr", pt.Ptr, "Int"))
        return ""

    point := NumGet(pt, 0, "Int64")
    for menuObj in ActiveMenus {
        hMenu := menuObj.Handle
        if (!hMenu)
            continue

        position := DllCall("User32\MenuItemFromPoint", "Ptr", 0, "Ptr", hMenu, "Int64", point, "Int")
        if (position < 0 || !MenuItemCanOpenFolderOnClick(hMenu, position))
            continue

        key := MenuPreviewKey("pos", hMenu, position)
        if (!MenuPreviewByKey.Has(key))
            continue

        path := MenuPreviewByKey[key]
        if (!path || !DirExist(path))
            continue

        CurrentMenuHandle := hMenu
        CurrentMenuPosition := position
        CurrentPreviewPath := path
        return path
    }

    return ""
}

MenuItemCanOpenFolderOnClick(hMenu, position) {
    global MenuOpenOnClickByKey

    if (!hMenu || position < 0)
        return false

    key := MenuPreviewKey("pos", hMenu, position)
    return MenuOpenOnClickByKey.Has(key) ? MenuOpenOnClickByKey[key] : false
}

ShouldBlockHoverForPointerAction() {
    global LastPointerActionTick, POINTER_BLOCK_MS

    if (GetKeyState("LButton", "P"))
        return true

    return A_TickCount - LastPointerActionTick < POINTER_BLOCK_MS
}

ShouldBlockHoverForContextMenu() {
    global LastContextActionTick, CONTEXT_BLOCK_MS

    if (GetKeyState("RButton", "P") || GetKeyState("AppsKey", "P")) {
        LastContextActionTick := A_TickCount
        return true
    }

    if (GetKeyState("Shift", "P") && GetKeyState("F10", "P")) {
        LastContextActionTick := A_TickCount
        return true
    }

    if (A_TickCount - LastContextActionTick < CONTEXT_BLOCK_MS)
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
    global LastCandidateKey, HoverStartedAt, LastShownKey

    LastCandidateKey := ""
    HoverStartedAt := 0
    LastShownKey := ""
}

GetDesktopFolderUnderMouse(useCache := true) {
    global DESKTOP_HIT_CACHE_MS
    static lastListHwnd := 0
    static lastMouseX := ""
    static lastMouseY := ""
    static lastWindowHwnd := 0
    static lastControlHwnd := 0
    static lastTick := 0
    static lastResult := false

    listHwnd := GetDesktopListViewHwnd()
    if (!listHwnd) {
        lastResult := false
        return false
    }

    MouseGetPos &mouseX, &mouseY, &windowHwnd, &controlHwnd, 2
    canUseCachedHit := (useCache
        && lastTick
        && listHwnd = lastListHwnd
        && windowHwnd = lastWindowHwnd
        && controlHwnd = lastControlHwnd
        && A_TickCount - lastTick <= DESKTOP_HIT_CACHE_MS
        && IsSameDesktopHit(mouseX, mouseY, lastMouseX, lastMouseY, lastResult))

    if (canUseCachedHit) {
        return lastResult
    }

    lastListHwnd := listHwnd
    lastMouseX := mouseX
    lastMouseY := mouseY
    lastWindowHwnd := windowHwnd
    lastControlHwnd := controlHwnd
    lastTick := A_TickCount

    if (!IsDesktopMouseContext(listHwnd, windowHwnd, controlHwnd)) {
        lastResult := false
        return false
    }

    itemIndex := DesktopListViewHitTest(listHwnd, mouseX, mouseY)
    if (itemIndex < 0) {
        lastResult := false
        return false
    }

    itemName := GetDesktopItemName(listHwnd, itemIndex)
    
    ; 去除首尾空格后检查
    trimmedName := Trim(itemName)
    if (!trimmedName) {
        lastResult := false
        return false
    }

    resolved := ResolveDesktopFolder(trimmedName)
    if (!resolved) {
        lastResult := false
        return false
    }

    resolved.Rect := DesktopListViewGetItemRect(listHwnd, itemIndex)
    if (!resolved.Rect)
        resolved.Rect := MakeFallbackIconRect(mouseX, mouseY)
    lastResult := resolved
    return resolved
}

IsSameDesktopHit(mouseX, mouseY, lastMouseX, lastMouseY, lastResult) {
    if (mouseX = lastMouseX && mouseY = lastMouseY)
        return true

    if (!lastResult || !lastResult.HasOwnProp("Rect") || !lastResult.Rect)
        return false

    rect := lastResult.Rect
    return (mouseX >= rect.Left
        && mouseX <= rect.Right
        && mouseY >= rect.Top
        && mouseY <= rect.Bottom)
}

GetDesktopListViewHwnd() {
    static cachedHwnd := 0

    if (cachedHwnd && DllCall("IsWindow", "Ptr", cachedHwnd, "Int"))
        return cachedHwnd

    progman := WinExist("ahk_class Progman")
    if (progman) {
        listHwnd := FindDesktopListViewInWindow(progman)
        if (listHwnd) {
            cachedHwnd := listHwnd
            return cachedHwnd
        }
    }

    for workerHwnd in WinGetList("ahk_class WorkerW") {
        listHwnd := FindDesktopListViewInWindow(workerHwnd)
        if (listHwnd) {
            cachedHwnd := listHwnd
            return cachedHwnd
        }
    }

    return 0
}

FindDesktopListViewInWindow(parentHwnd) {
    defView := DllCall("FindWindowExW", "Ptr", parentHwnd, "Ptr", 0, "Str", "SHELLDLL_DefView", "Ptr", 0, "Ptr")
    if (!defView)
        return 0

    return DllCall("FindWindowExW", "Ptr", defView, "Ptr", 0, "Str", "SysListView32", "Ptr", 0, "Ptr")
}

IsDesktopMouseContext(listHwnd, windowHwnd, controlHwnd) {
    if (controlHwnd = listHwnd || windowHwnd = listHwnd)
        return true

    listRoot := DllCall("GetAncestor", "Ptr", listHwnd, "UInt", 2, "Ptr")
    if (!listRoot)
        return false

    if (windowHwnd && (windowHwnd = listRoot || DllCall("GetAncestor", "Ptr", windowHwnd, "UInt", 2, "Ptr") = listRoot))
        return true

    if (controlHwnd && DllCall("GetAncestor", "Ptr", controlHwnd, "UInt", 2, "Ptr") = listRoot)
        return true

    return false
}

DesktopListViewHitTest(listHwnd, screenX, screenY) {
    static LVM_HITTEST := 0x1012
    static LVHT_ONITEM := 0x000E
    static PROCESS_VM_OPERATION := 0x0008
    static PROCESS_VM_READ := 0x0010
    static PROCESS_VM_WRITE := 0x0020
    static PROCESS_QUERY_LIMITED_INFORMATION := 0x1000
    static MEM_COMMIT_RESERVE := 0x3000
    static MEM_RELEASE := 0x8000
    static PAGE_READWRITE := 0x04

    pt := Buffer(8, 0)
    NumPut("Int", screenX, pt, 0)
    NumPut("Int", screenY, pt, 4)
    if (!DllCall("ScreenToClient", "Ptr", listHwnd, "Ptr", pt.Ptr, "Int"))
        return -1

    hitInfo := Buffer(24, 0)
    NumPut("Int", NumGet(pt, 0, "Int"), hitInfo, 0)
    NumPut("Int", NumGet(pt, 4, "Int"), hitInfo, 4)

    pid := 0
    DllCall("GetWindowThreadProcessId", "Ptr", listHwnd, "UInt*", &pid)
    if (!pid)
        return -1

    desiredAccess := PROCESS_VM_OPERATION | PROCESS_VM_READ | PROCESS_VM_WRITE | PROCESS_QUERY_LIMITED_INFORMATION
    processHandle := DllCall("OpenProcess", "UInt", desiredAccess, "Int", false, "UInt", pid, "Ptr")
    if (!processHandle)
        return -1

    remotePtr := 0
    try {
        remotePtr := DllCall("VirtualAllocEx", "Ptr", processHandle, "Ptr", 0, "UPtr", hitInfo.Size, "UInt", MEM_COMMIT_RESERVE, "UInt", PAGE_READWRITE, "Ptr")
        if (!remotePtr)
            return -1

        bytesDone := 0
        if (!DllCall("WriteProcessMemory", "Ptr", processHandle, "Ptr", remotePtr, "Ptr", hitInfo.Ptr, "UPtr", hitInfo.Size, "UPtr*", &bytesDone))
            return -1

        result := DllCall("SendMessageW", "Ptr", listHwnd, "UInt", LVM_HITTEST, "Ptr", 0, "Ptr", remotePtr, "Ptr")
        if (result < 0)
            return -1

        bytesDone := 0
        if (!DllCall("ReadProcessMemory", "Ptr", processHandle, "Ptr", remotePtr, "Ptr", hitInfo.Ptr, "UPtr", hitInfo.Size, "UPtr*", &bytesDone))
            return -1

        flags := NumGet(hitInfo, 8, "UInt")
        item := NumGet(hitInfo, 12, "Int")
        if (item < 0 || !(flags & LVHT_ONITEM))
            return -1

        return item
    } finally {
        if (remotePtr)
            DllCall("VirtualFreeEx", "Ptr", processHandle, "Ptr", remotePtr, "UPtr", 0, "UInt", MEM_RELEASE, "Int")
        DllCall("CloseHandle", "Ptr", processHandle, "Int")
    }
}

DesktopListViewGetItemRect(listHwnd, itemIndex) {
    static LVM_GETITEMRECT := 0x100E
    static LVIR_BOUNDS := 0
    static PROCESS_VM_OPERATION := 0x0008
    static PROCESS_VM_READ := 0x0010
    static PROCESS_VM_WRITE := 0x0020
    static PROCESS_QUERY_LIMITED_INFORMATION := 0x1000
    static MEM_COMMIT_RESERVE := 0x3000
    static MEM_RELEASE := 0x8000
    static PAGE_READWRITE := 0x04

    rect := Buffer(16, 0)
    NumPut("Int", LVIR_BOUNDS, rect, 0)

    pid := 0
    DllCall("GetWindowThreadProcessId", "Ptr", listHwnd, "UInt*", &pid)
    if (!pid)
        return false

    desiredAccess := PROCESS_VM_OPERATION | PROCESS_VM_READ | PROCESS_VM_WRITE | PROCESS_QUERY_LIMITED_INFORMATION
    processHandle := DllCall("OpenProcess", "UInt", desiredAccess, "Int", false, "UInt", pid, "Ptr")
    if (!processHandle)
        return false

    remotePtr := 0
    try {
        remotePtr := DllCall("VirtualAllocEx", "Ptr", processHandle, "Ptr", 0, "UPtr", rect.Size, "UInt", MEM_COMMIT_RESERVE, "UInt", PAGE_READWRITE, "Ptr")
        if (!remotePtr)
            return false

        bytesDone := 0
        if (!DllCall("WriteProcessMemory", "Ptr", processHandle, "Ptr", remotePtr, "Ptr", rect.Ptr, "UPtr", rect.Size, "UPtr*", &bytesDone))
            return false

        result := DllCall("SendMessageW", "Ptr", listHwnd, "UInt", LVM_GETITEMRECT, "Ptr", itemIndex, "Ptr", remotePtr, "Ptr")
        if (!result)
            return false

        bytesDone := 0
        if (!DllCall("ReadProcessMemory", "Ptr", processHandle, "Ptr", remotePtr, "Ptr", rect.Ptr, "UPtr", rect.Size, "UPtr*", &bytesDone))
            return false

        topLeft := Buffer(8, 0)
        bottomRight := Buffer(8, 0)
        NumPut("Int", NumGet(rect, 0, "Int"), topLeft, 0)
        NumPut("Int", NumGet(rect, 4, "Int"), topLeft, 4)
        NumPut("Int", NumGet(rect, 8, "Int"), bottomRight, 0)
        NumPut("Int", NumGet(rect, 12, "Int"), bottomRight, 4)

        if (!DllCall("ClientToScreen", "Ptr", listHwnd, "Ptr", topLeft.Ptr, "Int"))
            return false
        if (!DllCall("ClientToScreen", "Ptr", listHwnd, "Ptr", bottomRight.Ptr, "Int"))
            return false

        return {
            Left: NumGet(topLeft, 0, "Int"),
            Top: NumGet(topLeft, 4, "Int"),
            Right: NumGet(bottomRight, 0, "Int"),
            Bottom: NumGet(bottomRight, 4, "Int")
        }
    } finally {
        if (remotePtr)
            DllCall("VirtualFreeEx", "Ptr", processHandle, "Ptr", remotePtr, "UPtr", 0, "UInt", MEM_RELEASE, "Int")
        DllCall("CloseHandle", "Ptr", processHandle, "Int")
    }
}

GetDesktopItemName(listHwnd, itemIndex) {
    ownerHwnd := DllCall("GetAncestor", "Ptr", listHwnd, "UInt", 2, "Ptr")
    if (!ownerHwnd)
        ownerHwnd := listHwnd

    try {
        rowsText := ListViewGetContent("Col1", listHwnd, "ahk_id " ownerHwnd)
    } catch {
        return ""
    }

    if (!rowsText)
        return ""

    rows := StrSplit(RTrim(rowsText, "`r`n"), "`n")
    rowNumber := itemIndex + 1
    if (rowNumber < 1 || rowNumber > rows.Length)
        return ""

    return RTrim(rows[rowNumber], "`r")
}

ResolveDesktopFolder(itemName) {
    if (!itemName)
        return false

    for desktopDir in GetDesktopDirs() {
        folderPath := desktopDir "\" itemName
        if (DirExist(folderPath) && !IsHiddenOrSystem(folderPath))
            return { Path: folderPath, Source: "folder" }

        linkCandidates := []
        linkCandidates.Push(desktopDir "\" itemName)
        if (!RegExMatch(itemName, "i)\.lnk$"))
            linkCandidates.Push(desktopDir "\" itemName ".lnk")

        for linkPath in linkCandidates {
            if (!FileExist(linkPath) || !RegExMatch(linkPath, "i)\.lnk$"))
                continue

            targetPath := GetShortcutTarget(linkPath)
            if (targetPath && DirExist(targetPath) && !IsHiddenOrSystem(targetPath))
                return { Path: targetPath, Source: "shortcut" }
        }
    }

    return false
}

GetDesktopDirs() {
    static cachedDesktop := ""
    static cachedCommon := ""
    static cachedDirs := false

    if (cachedDirs && cachedDesktop = A_Desktop && cachedCommon = A_DesktopCommon)
        return cachedDirs

    dirs := []
    if (A_Desktop && DirExist(A_Desktop))
        dirs.Push(A_Desktop)
    if (A_DesktopCommon && DirExist(A_DesktopCommon) && A_DesktopCommon != A_Desktop)
        dirs.Push(A_DesktopCommon)
    cachedDesktop := A_Desktop
    cachedCommon := A_DesktopCommon
    cachedDirs := dirs
    return cachedDirs
}

GetShortcutTarget(linkPath) {
    try {
        shortcut := ComObject("WScript.Shell").CreateShortcut(linkPath)
        return shortcut.TargetPath
    } catch {
        return ""
    }
}

ShowFolderMenu(folderPath, iconRect := false, page := 1, showX := "", showY := "") {
    global MenuShowing, ActiveMenus, CurrentPreviewPath, CurrentMenuHandle, CurrentMenuPosition, LazyMenuByHandle, MenuPreviewByKey, MenuOpenOnClickByKey

    MenuShowing := true
    CurrentPreviewPath := ""
    CurrentMenuHandle := 0
    CurrentMenuPosition := -1
    ActiveMenus := []
    LazyMenuByHandle := Map()
    MenuPreviewByKey := Map()
    MenuOpenOnClickByKey := Map()
    rootMenu := CreateFolderMenu(folderPath, 1, true, page)

    try {
        if (showX = "" || showY = "") {
            MouseGetPos &mouseX, &mouseY
            if (iconRect) {
                menuPoint := MakeRootMenuPointAwayFromIcon(iconRect, mouseX, mouseY)
                mouseX := menuPoint.X
                mouseY := menuPoint.Y
            }
        } else {
            mouseX := showX
            mouseY := showY
        }

        WriteWatcherState(folderPath, iconRect)
        SetupMenuMouseHook()
        rootMenu.Show(mouseX, mouseY)
    } catch {
    } finally {
        CleanupMenuMouseHook()
        ActiveMenus := []
        LazyMenuByHandle := Map()
        MenuPreviewByKey := Map()
        MenuOpenOnClickByKey := Map()
        CurrentPreviewPath := ""
        CurrentMenuHandle := 0
        CurrentMenuPosition := -1
        TrimPathIconCache()
        MenuShowing := false
        ClearWatcherState()
    }
}

CreateFolderMenu(folderPath, depth, populateNow := false, page := 1) {
    global ActiveMenus

    folderMenu := Menu()
    ActiveMenus.Push(folderMenu)

    if (populateNow)
        PopulateFolderMenu(folderMenu, folderPath, depth, page)
    else
        AddLazyMenuPlaceholder(folderMenu, folderPath, depth, page)

    return folderMenu
}

AddLazyMenuPlaceholder(folderMenu, folderPath, depth, page := 1) {
    global LazyMenuByHandle

    loadingLabel := "Loading..."
    folderMenu.Add(loadingLabel, (*) => 0)
    folderMenu.Disable(loadingLabel)
    LazyMenuByHandle[folderMenu.Handle] := { Menu: folderMenu, Path: folderPath, Depth: depth, Page: page, Populated: false }
}

HandleInitMenuPopup(wParam, lParam, msg, hwnd) {
    global LazyMenuByHandle

    hMenu := wParam
    if (!LazyMenuByHandle.Has(hMenu))
        return

    info := LazyMenuByHandle[hMenu]
    if (info.Populated)
        return

    info.Menu.Delete()
    PopulateFolderMenu(info.Menu, info.Path, info.Depth, info.Page)
    info.Populated := true
    LazyMenuByHandle[hMenu] := info
}

PopulateFolderMenu(folderMenu, folderPath, depth, page := 1) {
    global MAX_DEPTH, MAX_ITEMS_PER_MENU

    openLabel := "Open this folder"
    AddPathMenuItem(folderMenu, openLabel, OpenPathCallback(folderPath), folderPath, true)
    folderMenu.Add()

    entries := CollectMenuEntries(folderPath)
    if (entries.ReadError) {
        AddDisabledItem(folderMenu, "Unable to read this folder")
        return folderMenu
    }

    totalItems := entries.Folders.Length + entries.Files.Length
    totalPages := Max(1, Ceil(totalItems / MAX_ITEMS_PER_MENU))
    page := Min(Max(page, 1), totalPages)
    pageStart := (page - 1) * MAX_ITEMS_PER_MENU + 1
    pageEnd := Min(totalItems, pageStart + MAX_ITEMS_PER_MENU - 1)

    if (totalPages > 1) {
        AddDisabledItem(folderMenu, "Page " page " / " totalPages)
        if (page < totalPages)
            AddPageNavigationItem(folderMenu, "&Next page", folderPath, depth, page + 1)
        folderMenu.Add()
    }

    added := false
    Loop pageEnd - pageStart + 1 {
        itemNumber := pageStart + A_Index - 1
        folderCount := entries.Folders.Length
        isFolder := itemNumber <= folderCount
        entry := isFolder ? entries.Folders[itemNumber] : entries.Files[itemNumber - folderCount]
        label := EscapeMenuText(entry.Name)

        if (isFolder) {
            if (depth < MAX_DEPTH) {
                submenu := CreateFolderMenu(entry.Path, depth + 1)
                AddPathMenuItem(folderMenu, label, submenu, entry.Path, true, true)
            } else {
                AddPathMenuItem(folderMenu, label, OpenPathCallback(entry.Path), entry.Path, true)
            }
        } else {
            AddPathMenuItem(folderMenu, label, OpenPathCallback(entry.Path), entry.Path, false)
        }

        added := true
    }

    if (!added)
        AddDisabledItem(folderMenu, "Empty")

    return
}

AddPageNavigationItem(folderMenu, label, folderPath, depth, page) {
    submenu := CreateFolderMenu(folderPath, depth, false, page)
    folderMenu.Add(label, submenu)
}

AddPathMenuItem(folderMenu, label, action, itemPath, isFolder, openOnClick := false) {
    position := DllCall("GetMenuItemCount", "Ptr", folderMenu.Handle, "Int")
    folderMenu.Add(label, action)
    RegisterMenuPreviewPath(folderMenu, position, itemPath, openOnClick)
    SetMenuItemShellIcon(folderMenu, label, itemPath, isFolder)
}

RegisterMenuPreviewPath(folderMenu, position, itemPath, openOnClick := false) {
    global MenuPreviewByKey, MenuOpenOnClickByKey

    hMenu := folderMenu.Handle
    if (!hMenu || position < 0)
        return

    posKey := MenuPreviewKey("pos", hMenu, position)
    MenuPreviewByKey[posKey] := itemPath
    MenuOpenOnClickByKey[posKey] := openOnClick

    itemId := DllCall("GetMenuItemID", "Ptr", hMenu, "Int", position, "UInt")
    if (itemId != 0xFFFFFFFF) {
        idKey := MenuPreviewKey("id", hMenu, itemId)
        shortIdKey := MenuPreviewKey("id", hMenu, itemId & 0xFFFF)
        MenuPreviewByKey[idKey] := itemPath
        MenuPreviewByKey[shortIdKey] := itemPath
        MenuOpenOnClickByKey[idKey] := openOnClick
        MenuOpenOnClickByKey[shortIdKey] := openOnClick
    }
}

MenuPreviewKey(kind, hMenu, value) {
    return kind ":" hMenu ":" value
}

HandleMenuSelect(wParam, lParam, msg, hwnd) {
    global MenuShowing, CurrentPreviewPath, CurrentMenuHandle, CurrentMenuPosition, MenuPreviewByKey
    static MF_POPUP := 0x0010
    static MF_SEPARATOR := 0x0800

    if (!MenuShowing)
        return

    if (!lParam) {
        CurrentPreviewPath := ""
        CurrentMenuHandle := 0
        CurrentMenuPosition := -1
        return
    }

    flags := (wParam >> 16) & 0xFFFF
    if (flags & MF_SEPARATOR) {
        CurrentPreviewPath := ""
        CurrentMenuHandle := 0
        CurrentMenuPosition := -1
        return
    }

    itemValue := wParam & 0xFFFF
    keyKind := (flags & MF_POPUP) ? "pos" : "id"
    CurrentMenuHandle := lParam
    CurrentMenuPosition := (flags & MF_POPUP) ? itemValue : GetMenuPositionByItemId(lParam, itemValue)
    key := MenuPreviewKey(keyKind, lParam, itemValue)
    if (MenuPreviewByKey.Has(key)) {
        CurrentPreviewPath := MenuPreviewByKey[key]
        return
    }

    fallbackKey := MenuPreviewKey("pos", lParam, itemValue)
    CurrentPreviewPath := MenuPreviewByKey.Has(fallbackKey) ? MenuPreviewByKey[fallbackKey] : ""
}

HandleMenuChar(wParam, lParam, msg, hwnd) {
    global MenuShowing, CurrentMenuHandle, CurrentMenuPosition
    static VK_SPACE := 0x20
    static MNC_SELECT := 3

    if (!MenuShowing)
        return

    charCode := wParam & 0xFFFF
    if (charCode != VK_SPACE)
        return

    position := TryUpdatePreviewPathFromMenuPoint(lParam, hwnd)
    if (position < 0 && lParam = CurrentMenuHandle)
        position := CurrentMenuPosition

    PreviewCurrentMenuItemWithQuickLook()
    if (position < 0)
        position := 0

    return (MNC_SELECT << 16) | (position & 0xFFFF)
}

TryUpdatePreviewPathFromMenuPoint(hMenu, hwnd) {
    global CurrentPreviewPath, CurrentMenuHandle, CurrentMenuPosition, MenuPreviewByKey

    if (!hMenu)
        return -1

    pt := Buffer(8, 0)
    if (!DllCall("User32\GetCursorPos", "Ptr", pt.Ptr, "Int"))
        return -1

    position := DllCall("User32\MenuItemFromPoint", "Ptr", 0, "Ptr", hMenu, "Int64", NumGet(pt, 0, "Int64"), "Int")
    if (position < 0)
        return -1

    CurrentMenuHandle := hMenu
    CurrentMenuPosition := position
    key := MenuPreviewKey("pos", hMenu, position)
    if (MenuPreviewByKey.Has(key))
        CurrentPreviewPath := MenuPreviewByKey[key]
    else
        CurrentPreviewPath := ""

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

CollectMenuEntries(folderPath) {
    folders := []
    files := []
    readError := false

    try {
        Loop Files folderPath "\*", "D" {
            if (HasHiddenOrSystemAttrib(A_LoopFileAttrib))
                continue
            folders.Push({ Name: A_LoopFileName, Path: A_LoopFileFullPath })
        }

        Loop Files folderPath "\*", "F" {
            if (HasHiddenOrSystemAttrib(A_LoopFileAttrib))
                continue
            files.Push({ Name: A_LoopFileName, Path: A_LoopFileFullPath })
        }
    } catch {
        readError := true
    }

    SortEntriesByName(folders)
    SortEntriesByName(files)
    return { Folders: folders, Files: files, ReadError: readError }
}

SortEntriesByName(entries) {
    if (entries.Length < 2)
        return

    QuickSortEntries(entries, 1, entries.Length)
}

QuickSortEntries(entries, left, right) {
    i := left
    j := right
    pivot := entries[(left + right) // 2].Name

    while (i <= j) {
        while (CompareNames(entries[i].Name, pivot) < 0)
            i += 1

        while (CompareNames(entries[j].Name, pivot) > 0)
            j -= 1

        if (i <= j) {
            temp := entries[i]
            entries[i] := entries[j]
            entries[j] := temp
            i += 1
            j -= 1
        }
    }

    if (left < j)
        QuickSortEntries(entries, left, j)
    if (i < right)
        QuickSortEntries(entries, i, right)
}

CompareNames(left, right) {
    return DllCall("Shlwapi\StrCmpLogicalW", "Str", left, "Str", right, "Int")
}

EscapeMenuText(text) {
    return StrReplace(text, "&", "&&")
}

SetMenuItemShellIcon(folderMenu, itemName, itemPath, isFolder) {
    global MENU_ICON_SIZE

    hIcon := GetShellIconHandle(itemPath, isFolder)
    if (!hIcon)
        return

    try {
        folderMenu.SetIcon(itemName, "HICON:*" hIcon, , MENU_ICON_SIZE)
    } catch {
    }
}

GetShellIconHandle(itemPath, isFolder) {
    global IconHandleCache
    static SHGFI_ICON := 0x000000100
    static SHGFI_SMALLICON := 0x000000001
    static SHGFI_USEFILEATTRIBUTES := 0x000000010
    static FILE_ATTRIBUTE_DIRECTORY := 0x00000010
    static FILE_ATTRIBUTE_NORMAL := 0x00000080

    cacheKey := GetShellIconCacheKey(itemPath, isFolder)
    if (IconHandleCache.Has(cacheKey))
        return IconHandleCache[cacheKey]

    flags := SHGFI_ICON | SHGFI_SMALLICON
    if (isFolder) {
        hIcon := TryGetShellIconHandle("Folder", FILE_ATTRIBUTE_DIRECTORY, flags | SHGFI_USEFILEATTRIBUTES)
        return RememberShellIconHandle(cacheKey, hIcon)
    }

    ext := GetFileExtensionWithDot(itemPath)
    if (ShouldUsePathSpecificIcon(ext)) {
        hIcon := TryGetShellIconHandle(itemPath, 0, flags)
        return RememberShellIconHandle(cacheKey, hIcon)
    }

    if (ext) {
        hIcon := TryGetShellIconHandle(ext, FILE_ATTRIBUTE_NORMAL, flags | SHGFI_USEFILEATTRIBUTES)
        return RememberShellIconHandle(cacheKey, hIcon)
    }

    return 0
}

RememberShellIconHandle(cacheKey, hIcon) {
    global IconHandleCache, IconPathCacheKeys

    if (!hIcon)
        return 0

    IconHandleCache[cacheKey] := hIcon
    if (SubStr(cacheKey, 1, 5) = "path:")
        IconPathCacheKeys.Push(cacheKey)

    return hIcon
}

ShouldUsePathSpecificIcon(ext) {
    lowered := StrLower(ext)
    return lowered = ".exe" || lowered = ".lnk" || lowered = ".ico" || lowered = ".url"
}

GetShellIconCacheKey(itemPath, isFolder) {
    if (isFolder)
        return "folder"

    ext := StrLower(GetFileExtensionWithDot(itemPath))
    if (ShouldUsePathSpecificIcon(ext))
        return "path:" StrLower(itemPath)

    if (ext)
        return "ext:" ext

    return "file"
}

DestroyIconHandleCache() {
    global IconHandleCache, IconPathCacheKeys

    for cacheKey, hIcon in IconHandleCache {
        try DllCall("DestroyIcon", "Ptr", hIcon)
    }
    IconHandleCache := Map()
    IconPathCacheKeys := []
}

TrimPathIconCache() {
    global ICON_PATH_CACHE_LIMIT, IconHandleCache, IconPathCacheKeys

    while (IconPathCacheKeys.Length > ICON_PATH_CACHE_LIMIT) {
        cacheKey := IconPathCacheKeys.RemoveAt(1)
        if (!IconHandleCache.Has(cacheKey))
            continue

        hIcon := IconHandleCache[cacheKey]
        IconHandleCache.Delete(cacheKey)
        try DllCall("DestroyIcon", "Ptr", hIcon)
    }
}

TryGetShellIconHandle(itemPath, attributes, flags) {
    shFileInfo := Buffer(A_PtrSize + 688, 0)
    result := DllCall("Shell32\SHGetFileInfoW",
        "Str", itemPath,
        "UInt", attributes,
        "Ptr", shFileInfo.Ptr,
        "UInt", shFileInfo.Size,
        "UInt", flags,
        "UPtr")

    if (!result)
        return 0

    return NumGet(shFileInfo, 0, "Ptr")
}

GetFileExtensionWithDot(itemPath) {
    if (RegExMatch(itemPath, "\.([^\\/:.]+)$", &match))
        return "." match[1]

    return ""
}

AddDisabledItem(folderMenu, label) {
    itemName := EscapeMenuText(label)
    folderMenu.Add(itemName, (*) => 0)
    folderMenu.Disable(itemName)
}

OpenPathCallback(path) {
    return (*) => OpenPath(path)
}

OpenPath(path) {
    try {
        openStartedAt := A_TickCount
        if (DirExist(path)) {
            DllCall("User32\AllowSetForegroundWindow", "Int", -1, "Int")
            Run "explorer.exe " QuoteCommandArg(path)
            SetTimer(() => ActivateWindowByPath(path, openStartedAt), -120)
        } else {
            Run path
            SetTimer(() => ActivateWindowByPath(path, openStartedAt), -300)
        }
    }
}

ActivateWindowByPath(path, startedAt := 0) {
    if (!startedAt)
        startedAt := A_TickCount

    try {
        if (DirExist(path)) {
            if (ActivateFolderWindow(path))
                return true

            if (A_TickCount - startedAt < 2500) {
                SetTimer(() => ActivateWindowByPath(path, startedAt), -120)
                return false
            }

            return ActivateAnyExplorerWindow()
        } else {
            fileName := ""
            SplitPath path, &fileName
            if (fileName) {
                if (hwnd := WinExist(fileName))
                    return ActivateWindowHwnd(hwnd)
            }
        }
    }

    return false
}

ActivateFolderWindow(path) {
    hwnd := GetExplorerWindowByPath(path)
    return hwnd ? ActivateWindowHwnd(hwnd) : false
}

GetExplorerWindowByPath(path) {
    targetPath := NormalizePathForCompare(path)
    if (!targetPath)
        return 0

    try {
        windows := ComObject("Shell.Application").Windows
        for window in windows {
            hwnd := 0
            try hwnd := Integer(window.HWND)
            if (!hwnd || !IsExplorerFolderWindow(hwnd))
                continue

            windowPath := ""
            try windowPath := window.Document.Folder.Self.Path
            if (NormalizePathForCompare(windowPath) = targetPath)
                return hwnd
        }
    }

    return 0
}

NormalizePathForCompare(path) {
    if (!path)
        return ""

    normalized := StrReplace(path, "/", "\")
    while (StrLen(normalized) > 3 && SubStr(normalized, StrLen(normalized), 1) = "\")
        normalized := SubStr(normalized, 1, StrLen(normalized) - 1)

    return StrLower(normalized)
}

IsExplorerFolderWindow(hwnd) {
    try {
        className := WinGetClass("ahk_id " hwnd)
        return className = "CabinetWClass" || className = "ExploreWClass"
    }

    return false
}

ActivateAnyExplorerWindow() {
    for className in ["CabinetWClass", "ExploreWClass"] {
        try {
            for hwnd in WinGetList("ahk_class " className) {
                if (ActivateWindowHwnd(hwnd))
                    return true
            }
        }
    }

    return false
}

ActivateWindowHwnd(hwnd) {
    if (!hwnd || !WinExist("ahk_id " hwnd))
        return false

    static SW_RESTORE := 9
    currentThread := DllCall("Kernel32\GetCurrentThreadId", "UInt")
    foregroundHwnd := DllCall("User32\GetForegroundWindow", "Ptr")
    foregroundThread := foregroundHwnd ? DllCall("User32\GetWindowThreadProcessId", "Ptr", foregroundHwnd, "Ptr", 0, "UInt") : 0
    targetThread := DllCall("User32\GetWindowThreadProcessId", "Ptr", hwnd, "Ptr", 0, "UInt")
    attachedForeground := false
    attachedTarget := false

    if (foregroundThread && foregroundThread != currentThread)
        attachedForeground := DllCall("User32\AttachThreadInput", "UInt", currentThread, "UInt", foregroundThread, "Int", true, "Int")
    if (targetThread && targetThread != currentThread)
        attachedTarget := DllCall("User32\AttachThreadInput", "UInt", currentThread, "UInt", targetThread, "Int", true, "Int")

    try {
        try WinShow "ahk_id " hwnd
        try WinRestore "ahk_id " hwnd
        DllCall("User32\ShowWindow", "Ptr", hwnd, "Int", SW_RESTORE, "Int")
        DllCall("User32\BringWindowToTop", "Ptr", hwnd, "Int")
        DllCall("User32\SetForegroundWindow", "Ptr", hwnd, "Int")
        DllCall("User32\SetActiveWindow", "Ptr", hwnd, "Ptr")
        DllCall("User32\SwitchToThisWindow", "Ptr", hwnd, "Int", true)
        try WinMoveTop "ahk_id " hwnd
        try WinActivate "ahk_id " hwnd
    } finally {
        if (attachedTarget)
            DllCall("User32\AttachThreadInput", "UInt", currentThread, "UInt", targetThread, "Int", false, "Int")
        if (attachedForeground)
            DllCall("User32\AttachThreadInput", "UInt", currentThread, "UInt", foregroundThread, "Int", false, "Int")
    }

    return WinWaitActive("ahk_id " hwnd, , 0.2) ? true : WinActive("ahk_id " hwnd)
}

IsHiddenOrSystem(path) {
    try {
        attrib := FileGetAttrib(path)
        return HasHiddenOrSystemAttrib(attrib)
    } catch {
        return true
    }
}

HasHiddenOrSystemAttrib(attrib) {
    return InStr(attrib, "H") || InStr(attrib, "S")
}

SetupTray() {
    global EXPLORER_INFOTIPS_TRAY_LABEL

    A_TrayMenu.Delete()
    A_TrayMenu.Add("Enabled", ToggleEnabled)
    A_TrayMenu.Check("Enabled")
    A_TrayMenu.Add(EXPLORER_INFOTIPS_TRAY_LABEL, ToggleExplorerInfoTips)
    UpdateExplorerInfoTipsTrayCheck()
    A_TrayMenu.Add()
    A_TrayMenu.Add("Reload", (*) => Reload())
    A_TrayMenu.Add("Exit", (*) => ExitApp())
    A_TrayMenu.Default := "Enabled"
    A_IconTip := "Hover Folder Expander"
}

ToggleEnabled(*) {
    global Enabled, LastCandidateKey, HoverStartedAt, LastShownKey

    Enabled := !Enabled
    LastCandidateKey := ""
    HoverStartedAt := 0
    LastShownKey := ""
    ClearWatcherState()

    if (Enabled)
        A_TrayMenu.Check("Enabled")
    else
        A_TrayMenu.Uncheck("Enabled")
}

ToggleExplorerInfoTips(*) {
    enabled := !ExplorerInfoTipsEnabled()
    SetExplorerInfoTips(enabled)
    UpdateExplorerInfoTipsTrayCheck()
    RestartExplorer()
}

ExplorerInfoTipsEnabled() {
    global EXPLORER_ADVANCED_REG

    try return RegRead(EXPLORER_ADVANCED_REG, "ShowInfoTip", 1) != 0
    return true
}

SetExplorerInfoTips(enabled) {
    global EXPLORER_ADVANCED_REG

    try RegWrite enabled ? 1 : 0, "REG_DWORD", EXPLORER_ADVANCED_REG, "ShowInfoTip"
}

UpdateExplorerInfoTipsTrayCheck() {
    global EXPLORER_INFOTIPS_TRAY_LABEL

    if (ExplorerInfoTipsEnabled())
        A_TrayMenu.Check(EXPLORER_INFOTIPS_TRAY_LABEL)
    else
        A_TrayMenu.Uncheck(EXPLORER_INFOTIPS_TRAY_LABEL)
}

RestartExplorer() {
    try ProcessClose "explorer.exe"
    Sleep 1200
    try Run "explorer.exe"
}
