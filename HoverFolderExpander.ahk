#Requires AutoHotkey v2.0
#SingleInstance Off
Persistent

CoordMode "Mouse", "Screen"
CoordMode "Menu", "Screen"
SetWorkingDir A_ScriptDir

global HFE_CFG := {
    POLL_MS: 100,
    HOVER_MS: 220,
    POINTER_BLOCK_MS: 900,
    CONTEXT_BLOCK_MS: 900,
    MAX_ITEMS_PER_MENU: 45,
    MAX_DEPTH: 5,
    MENU_ICON_SIZE: 16,
    MENU_MOUSE_SUPPRESS_MS: 500,
    MENU_OPEN_CLICK_DEBOUNCE_MS: 300,
    OPEN_PATH_DEBOUNCE_MS: 700,
    DESKTOP_HIT_CACHE_MS: 280,
    DESKTOP_RESOLVE_CACHE_TTL_MS: 3000,
    DESKTOP_RESOLVE_CACHE_LIMIT: 256,
    DESKTOP_SCOPE_SIGNATURE_CACHE_MS: 500,
    WATCHER_CLOSE_REPEAT_MS: 300,
    WATCHER_OUTSIDE_HIT_TEST_THROTTLE_MS: 650,
    DESKTOP_REMOTE_BUFFER_BYTES: 4096,
    DESKTOP_LVITEM_TEXT_CHARS: 520,
    ICON_PATH_CACHE_LIMIT: 256,
    MENU_SHORTCUT_ICON_WARMUP_STEP_MS: 10,
    MENU_SHORTCUT_ICON_WARMUP_PAUSE_MS: 120,
    MENU_SHORTCUT_ICON_WARMUP_QUEUE_LIMIT: 512,
    SHORTCUT_ICON_PATH_CACHE_LIMIT: 512,
    SHORTCUT_ICON_PATH_CACHE_VERSION: "HFE_SHORTCUT_ICON_PATHS_V1",
    SHORTCUT_ICON_PATH_CACHE_WRITE_DELAY_MS: 1500,
    MENU_ENTRY_CACHE_LIMIT: 96,
    MENU_ENTRY_DISK_CACHE_VERSION: "HFE_MENU_CACHE_V2",
    MENU_ENTRY_DISK_CACHE_WRITE_DELAY_MS: 1200,
    STARTUP_MENU_WARMUP_STEP_MS: 80,
    STARTUP_MENU_WARMUP_LIMIT: 32,
    STARTUP_MENU_WARMUP_SHORTCUT_SCAN_LIMIT: 96,
    STARTUP_MENU_ICON_WARMUP_LIMIT: 45,
    SHFILEINFO_EXTRA_BYTES: 688,
    EXPLORER_RESTART_DELAY_MS: 1200,
    SINGLE_INSTANCE_CLOSE_WAIT_MS: 250,
    SINGLE_INSTANCE_RETRY_MS: 100,
    SINGLE_INSTANCE_RETRY_COUNT: 10,
    STARTUP_WARMUP_DELAY_MS: 1000,
    STARTUP_ICON_WARMUP_STEP_MS: 75,
    OPEN_FOREGROUND_INITIAL_DELAY_MS: 80,
    OPEN_FOREGROUND_RETRY_MS: 120,
    OPEN_FOREGROUND_TIMEOUT_MS: 5000,
    PATH_SPECIFIC_ICON_EXTS: Map(".exe", true, ".lnk", true, ".ico", true, ".url", true),
    SHORTCUT_ICON_EXTS: Map(".lnk", true, ".url", true),
    MAIN_MUTEX_NAME: "Local\HoverFolderExpander.Main",
    WATCHER_ARG: "--watcher",
    PID_FILE: A_Temp "\HoverFolderExpander.main.pid",
    STATE_FILE: A_Temp "\HoverFolderExpander.menu.txt",
    STARTUP_SHORTCUT_NAME: "Hover Folder Expander.lnk",
    EXPLORER_ADVANCED_REG: "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
}

global HFE_WIN := {
    PROCESS_VM_OPERATION: 0x0008,
    PROCESS_VM_READ: 0x0010,
    PROCESS_VM_WRITE: 0x0020,
    PROCESS_QUERY_LIMITED_INFORMATION: 0x1000,
    MEM_COMMIT_RESERVE: 0x3000,
    MEM_RELEASE: 0x8000,
    PAGE_READWRITE: 0x04,
    SHGFI_ICON: 0x000000100,
    SHGFI_SMALLICON: 0x000000001,
    SHGFI_USEFILEATTRIBUTES: 0x000000010,
    FILE_ATTRIBUTE_DIRECTORY: 0x00000010,
    FILE_ATTRIBUTE_NORMAL: 0x00000080,
    GWL_EXSTYLE: -20,
    WS_EX_TOOLWINDOW: 0x00000080,
    SW_RESTORE: 9,
    SW_SHOWNORMAL: 1
}

global HFE_STATE := {
    Enabled: true,
    LastCandidateKey: "",
    HoverStartedAt: 0,
    LastShownKey: "",
    LastPointerActionTick: 0,
    LastContextActionTick: 0,
    MainMutexHandle: 0,
    QuickLookExePath: "",
    LastOpenPathKey: "",
    LastOpenPathTick: 0
}

global HFE_MENU := {
    MenuShowing: false,
    ActiveMenus: [],
    CurrentPreviewPath: "",
    CurrentMenuHandle: 0,
    CurrentMenuPosition: -1,
    LazyMenuByHandle: Map(),
    MenuPreviewByKey: Map(),
    MenuOpenOnClickByKey: Map(),
    MenuMouseHookHandle: 0,
    MenuMouseHookCallback: 0,
    MenuMouseSuppressClickUntil: 0,
    PendingMenuOpenClickPath: "",
    PendingMenuOpenClickTick: 0
}

global HFE_WATCHER := {
    WatcherMainPid: 0,
    WatcherStateFile: "",
    WatcherLastClosePath: "",
    WatcherLastCloseTick: 0,
    WatcherNextHitTestTick: 0
}

global HFE_DESKTOP := {
    DesktopRemoteListHwnd: 0,
    DesktopRemotePid: 0,
    DesktopRemoteProcessHandle: 0,
    DesktopRemotePtr: 0,
    DesktopRemoteSize: 0
}

global HFE_ICON := {
    IconHandleCache: Map(),
    IconPathCacheKeys: [],
    PendingShortcutIconWarmup: [],
    PendingShortcutIconWarmupKeys: Map(),
    ShortcutIconWarmupScheduled: false
}

global HFE_CACHE := {
    ShortcutIconPathCache: Map(),
    ShortcutIconPathCacheKeys: [],
    ShortcutIconPathDiskCacheLoaded: false,
    ShortcutIconPathDiskCacheDirty: false,
    MenuEntryCache: Map(),
    MenuEntryCacheKeys: [],
    MenuEntryDiskCacheLoaded: false,
    MenuEntryDiskCacheDirty: false,
    DesktopResolveCache: Map(),
    DesktopResolveCacheKeys: []
}

global HFE_OPEN := {
    ForegroundPidSet: Map(),
    ForegroundResultHwnd: 0,
    PendingForegroundPath: "",
    PendingForegroundExeName: "",
    PendingForegroundInitialPidSet: Map(),
    PendingForegroundUntilTick: 0
}

global HFE_PERF := {
    PERF_ENABLED: IsEnvFlagEnabled("HFE_PROFILE"),
    PERF_FLUSH_DELAY_MS: 2500,
    PERF_SLOW_CALL_MS: 16,
    PERF_LOG_FILE: A_Temp "\HoverFolderExpander.perf.log",
    PerfStats: Map(),
    PerfFlushScheduled: false
}

if (IsValidateMode())
    ExitApp

if (IsWatcherMode()) {
    StartWatcherMode()
    return
}

StartMain()
return

IsWatcherMode() {
    return A_Args.Length >= 1 && A_Args[1] = HFE_CFG.WATCHER_ARG
}

IsValidateMode() {
    return A_Args.Length >= 1 && A_Args[1] = "--validate"
}

IsEnvFlagEnabled(name) {
    value := StrLower(Trim(EnvGet(name)))
    return value != "" && value != "0" && value != "false" && value != "off" && value != "no"
}

ProfileStart() {
    return HFE_PERF.PERF_ENABLED ? A_TickCount : 0
}

ProfileReturn(metric, startTick, result, detail := "") {
    ProfileEnd(metric, startTick, detail)
    return result
}

ProfileEnd(metric, startTick, detail := "") {

    if (!HFE_PERF.PERF_ENABLED || !startTick)
        return

    ProfileRecord(metric, A_TickCount - startTick, detail)
}

ProfileRecord(metric, elapsedMs, detail := "") {

    if (!HFE_PERF.PerfStats.Has(metric))
        HFE_PERF.PerfStats[metric] := { Count: 0, Total: 0, Max: 0, Slow: 0, MaxDetail: "" }

    stat := HFE_PERF.PerfStats[metric]
    stat.Count += 1
    stat.Total += elapsedMs
    if (elapsedMs > stat.Max) {
        stat.Max := elapsedMs
        stat.MaxDetail := detail
    }
    if (elapsedMs >= HFE_PERF.PERF_SLOW_CALL_MS)
        stat.Slow += 1
    HFE_PERF.PerfStats[metric] := stat

    if (!HFE_PERF.PerfFlushScheduled) {
        HFE_PERF.PerfFlushScheduled := true
        SetTimer FlushPerformanceProfile, -HFE_PERF.PERF_FLUSH_DELAY_MS
    }
}

FlushPerformanceProfile(*) {

    HFE_PERF.PerfFlushScheduled := false
    if (!HFE_PERF.PERF_ENABLED || HFE_PERF.PerfStats.Count = 0)
        return

    text := FormatTime(, "yyyy-MM-dd HH:mm:ss") "`n"
    for metric, stat in HFE_PERF.PerfStats {
        avg := stat.Count ? Round(stat.Total / stat.Count, 2) : 0
        text .= metric
            . "`tcount=" stat.Count
            . "`ttotal_ms=" stat.Total
            . "`tavg_ms=" avg
            . "`tmax_ms=" stat.Max
            . "`tslow=" stat.Slow
        if (stat.MaxDetail)
            text .= "`tmax_detail=" stat.MaxDetail
        text .= "`n"
    }
    text .= "`n"
    HFE_PERF.PerfStats := Map()

    try FileAppend text, HFE_PERF.PERF_LOG_FILE, "UTF-8"
}

StartMain() {

    EnsureSingleMainInstance()
    ClearWatcherState()
    OnMessage(0x0117, HandleInitMenuPopup)
    OnMessage(0x011F, HandleMenuSelect)
    OnMessage(0x0120, HandleMenuChar)
    OnExit CleanupMain
    SetupTray()
    SetupPointerActionHooks()
    LaunchWatcher()
    SetTimer WarmStartupCaches, -HFE_CFG.STARTUP_WARMUP_DELAY_MS
    SetTimer WatchMouse, HFE_CFG.POLL_MS
}

StartWatcherMode() {

    A_IconHidden := true
    HFE_WATCHER.WatcherMainPid := A_Args.Length >= 2 ? Integer(A_Args[2]) : 0
    HFE_WATCHER.WatcherStateFile := A_Args.Length >= 3 ? A_Args[3] : HFE_CFG.STATE_FILE
    OnExit CleanupWatcher
    SetupWatcherPointerActionHooks()
    SetTimer WatchNativeMenuTarget, HFE_CFG.POLL_MS
}

WarmStartupCaches(*) {
    try WarmDesktopListViewCache()
    try EnsureMenuEntryDiskCacheLoaded()
    try QueueCachedShortcutIconWarmups()
    try WarmNextShellIconCacheEntry(true)
    try WarmNextDesktopMenuCacheEntry(true)
}

WarmDesktopListViewCache() {

    listHwnd := GetDesktopListViewHwnd()
    if (!listHwnd)
        return false

    return GetDesktopListViewRemoteContext(listHwnd, HFE_CFG.DESKTOP_REMOTE_BUFFER_BYTES) ? true : false
}

WarmNextShellIconCacheEntry(reset := false) {
    static warmupItems := false
    static nextIndex := 1

    if (reset || !warmupItems) {
        warmupItems := [
            ["Folder", true],
            ["warmup.txt", false],
            ["warmup.md", false],
            ["warmup.ahk", false],
            ["warmup.ini", false],
            ["warmup.json", false],
            ["warmup.html", false],
            ["warmup.css", false],
            ["warmup.js", false],
            ["warmup.pdf", false],
            ["warmup.docx", false],
            ["warmup.xlsx", false],
            ["warmup.pptx", false],
            ["warmup.png", false],
            ["warmup.jpg", false],
            ["warmup.zip", false],
            ["warmup.7z", false],
            ["warmup.rar", false]
        ]
        nextIndex := 1
    }

    if (nextIndex > warmupItems.Length)
        return

    item := warmupItems[nextIndex]
    nextIndex += 1
    try GetShellIconHandle(item[1], item[2])

    if (nextIndex <= warmupItems.Length)
        SetTimer WarmNextShellIconCacheEntry, -HFE_CFG.STARTUP_ICON_WARMUP_STEP_MS
}

WarmNextDesktopMenuCacheEntry(reset := false) {
    static warmupPaths := false
    static nextIndex := 1

    if (reset || !warmupPaths) {
        warmupPaths := GetDesktopMenuWarmupPaths()
        nextIndex := 1
    }

    if (HFE_MENU.MenuShowing) {
        SetTimer WarmNextDesktopMenuCacheEntry, -HFE_CFG.STARTUP_MENU_WARMUP_STEP_MS
        return
    }

    if (nextIndex > warmupPaths.Length)
        return

    folderPath := warmupPaths[nextIndex]
    nextIndex += 1

    try {
        entries := CollectMenuEntries(folderPath)
        WarmMenuEntryIcons(entries)
    } catch {
    }

    if (nextIndex <= warmupPaths.Length)
        SetTimer WarmNextDesktopMenuCacheEntry, -HFE_CFG.STARTUP_MENU_WARMUP_STEP_MS
}

GetDesktopMenuWarmupPaths() {

    paths := []
    seen := Map()
    scannedShortcuts := 0
    for desktopDir in GetDesktopDirs() {
        try {
            Loop Files desktopDir "\*", "D" {
                if (HasHiddenOrSystemAttrib(A_LoopFileAttrib))
                    continue
                AddUniqueMenuWarmupPath(paths, seen, A_LoopFileFullPath)
                if (paths.Length >= HFE_CFG.STARTUP_MENU_WARMUP_LIMIT)
                    return paths
            }
        } catch {
        }

        try {
            Loop Files desktopDir "\*.lnk", "F" {
                scannedShortcuts += 1
                if (scannedShortcuts > HFE_CFG.STARTUP_MENU_WARMUP_SHORTCUT_SCAN_LIMIT)
                    return paths
                if (HasHiddenOrSystemAttrib(A_LoopFileAttrib))
                    continue
                targetPath := GetShortcutTarget(A_LoopFileFullPath)
                if (targetPath && DirExist(targetPath) && !IsHiddenOrSystem(targetPath))
                    AddUniqueMenuWarmupPath(paths, seen, targetPath)
                if (paths.Length >= HFE_CFG.STARTUP_MENU_WARMUP_LIMIT)
                    return paths
            }
        } catch {
        }
    }

    return paths
}

AddUniqueMenuWarmupPath(paths, seen, folderPath) {
    key := NormalizePathForCompare(folderPath)
    if (!key || seen.Has(key))
        return

    seen[key] := true
    paths.Push(folderPath)
}

WarmMenuEntryIcons(entries) {

    if (!entries || entries.ReadError)
        return

    warmed := 0
    for entry in entries.Folders {
        if (HFE_MENU.MenuShowing)
            return
        try GetShellIconHandle(entry.Path, true)
        warmed += 1
        if (warmed >= HFE_CFG.STARTUP_MENU_ICON_WARMUP_LIMIT)
            return
    }

    for entry in entries.Files {
        if (HFE_MENU.MenuShowing)
            return
        ext := GetFileExtensionWithDot(entry.Path)
        if (IsShortcutIconExt(ext))
            QueueShortcutIconWarmup(entry.Path)
        else
            try GetShellIconHandle(entry.Path, false)
        warmed += 1
        if (warmed >= HFE_CFG.STARTUP_MENU_ICON_WARMUP_LIMIT)
            return
    }
}

EnsureSingleMainInstance() {

    currentPid := GetOwnPid()
    if (AcquireMainMutex()) {
        ClosePreviousPidFileMainInstance(currentPid)
        WriteMainPid(currentPid)
        return
    }

    oldPid := 0
    try oldPid := Integer(Trim(FileRead(HFE_CFG.PID_FILE)))
    if (oldPid && oldPid != currentPid && ProcessExist(oldPid)) {
        try ProcessClose oldPid
        Sleep HFE_CFG.SINGLE_INSTANCE_CLOSE_WAIT_MS
    }

    Loop HFE_CFG.SINGLE_INSTANCE_RETRY_COUNT {
        if (AcquireMainMutex()) {
            WriteMainPid(currentPid)
            return
        }
        Sleep HFE_CFG.SINGLE_INSTANCE_RETRY_MS
    }

    ExitApp
}

ClosePreviousPidFileMainInstance(currentPid) {

    oldPid := 0
    try oldPid := Integer(Trim(FileRead(HFE_CFG.PID_FILE)))
    if (!oldPid || oldPid = currentPid || !ProcessExist(oldPid))
        return

    try {
        procName := ProcessGetName(oldPid)
        if (!IsAutoHotkeyProcessName(procName))
            return
    } catch {
        return
    }

    try ProcessClose oldPid
    Sleep HFE_CFG.SINGLE_INSTANCE_CLOSE_WAIT_MS
}

IsAutoHotkeyProcessName(procName) {
    lowered := StrLower(procName)
    return lowered = "autohotkey.exe"
        || lowered = "autohotkey64.exe"
        || lowered = "autohotkey32.exe"
}

AcquireMainMutex() {

    mutexHandle := DllCall("CreateMutexW", "Ptr", 0, "Int", true, "Str", HFE_CFG.MAIN_MUTEX_NAME, "Ptr")
    if (!mutexHandle)
        ExitApp

    if (A_LastError = 183) {
        DllCall("CloseHandle", "Ptr", mutexHandle, "Int")
        return false
    }

    HFE_STATE.MainMutexHandle := mutexHandle
    return true
}

WriteMainPid(currentPid) {

    try FileDelete HFE_CFG.PID_FILE
    FileAppend currentPid, HFE_CFG.PID_FILE, "UTF-8-RAW"
}

LaunchWatcher() {

    command := '"' A_AhkPath '" "' A_ScriptFullPath '" ' HFE_CFG.WATCHER_ARG ' ' GetOwnPid() ' "' HFE_CFG.STATE_FILE '"'
    try Run command, , "Hide"
}

GetOwnPid() {
    return DllCall("GetCurrentProcessId", "UInt")
}

CleanupMain(*) {

    FlushMenuEntryDiskCache()
    FlushShortcutIconPathDiskCache()
    ClearWatcherState()
    CleanupMenuMouseHook()
    CleanupDesktopListViewRemoteBuffer()
    DestroyIconHandleCache()
    FlushPerformanceProfile()
    try FileDelete HFE_CFG.PID_FILE
    if (HFE_STATE.MainMutexHandle) {
        try DllCall("ReleaseMutex", "Ptr", HFE_STATE.MainMutexHandle, "Int")
        try DllCall("CloseHandle", "Ptr", HFE_STATE.MainMutexHandle, "Int")
        HFE_STATE.MainMutexHandle := 0
    }
}

CleanupWatcher(*) {
    CleanupDesktopListViewRemoteBuffer()
    FlushPerformanceProfile()
}

WatchNativeMenuTarget() {

    if (HFE_WATCHER.WatcherMainPid && !ProcessExist(HFE_WATCHER.WatcherMainPid))
        ExitApp

    state := ReadWatcherState()
    if (!state) {
        HFE_WATCHER.WatcherLastClosePath := ""
        HFE_WATCHER.WatcherLastCloseTick := 0
        HFE_WATCHER.WatcherNextHitTestTick := 0
        return
    }
    rootPath := state.Path

    if (MouseOverNativeMenu()) {
        HFE_WATCHER.WatcherLastClosePath := ""
        HFE_WATCHER.WatcherLastCloseTick := 0
        HFE_WATCHER.WatcherNextHitTestTick := 0
        return
    }

    if (state.Rect && MouseInsideRect(state.Rect, 8)) {
        HFE_WATCHER.WatcherLastClosePath := ""
        HFE_WATCHER.WatcherLastCloseTick := 0
        HFE_WATCHER.WatcherNextHitTestTick := 0
        return
    }

    if (HFE_WATCHER.WatcherNextHitTestTick && A_TickCount < HFE_WATCHER.WatcherNextHitTestTick)
        return

    candidate := GetDesktopFolderUnderMouse()
    if (candidate && candidate.Path = rootPath) {
        HFE_WATCHER.WatcherLastClosePath := ""
        HFE_WATCHER.WatcherLastCloseTick := 0
        HFE_WATCHER.WatcherNextHitTestTick := 0
        return
    }

    closeKey := candidate ? candidate.Path : "__outside__"
    if (closeKey != HFE_WATCHER.WatcherLastClosePath || A_TickCount - HFE_WATCHER.WatcherLastCloseTick > HFE_CFG.WATCHER_CLOSE_REPEAT_MS) {
        HFE_WATCHER.WatcherLastClosePath := closeKey
        HFE_WATCHER.WatcherLastCloseTick := A_TickCount
        HFE_WATCHER.WatcherNextHitTestTick := A_TickCount + HFE_CFG.WATCHER_OUTSIDE_HIT_TEST_THROTTLE_MS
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

    rectLine := ""
    if (rect)
        rectLine := rect.Left "|" rect.Top "|" rect.Right "|" rect.Bottom

    stateText := folderPath "`n" rectLine
    tempFile := HFE_CFG.STATE_FILE "." GetOwnPid() ".tmp"
    try FileDelete tempFile
    try {
        FileAppend stateText, tempFile, "UTF-16"
        FileMove tempFile, HFE_CFG.STATE_FILE, 1
    } catch {
        try FileDelete HFE_CFG.STATE_FILE
        try FileAppend stateText, HFE_CFG.STATE_FILE, "UTF-16"
        try FileDelete tempFile
    }
}

ReadWatcherState() {
    static cachedSignature := ""
    static cachedState := false

    try {
        signature := GetFileSignature(HFE_WATCHER.WatcherStateFile)
        if (!signature) {
            cachedSignature := ""
            cachedState := false
            return false
        }
        if (signature = cachedSignature)
            return cachedState

        text := FileRead(HFE_WATCHER.WatcherStateFile)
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

    try FileDelete HFE_CFG.STATE_FILE
}

WatchMouse() {

    if (!HFE_STATE.Enabled)
        return

    if (ShouldBlockHoverForPointerAction()) {
        HFE_STATE.LastCandidateKey := ""
        HFE_STATE.HoverStartedAt := 0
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
    if (key != HFE_STATE.LastCandidateKey) {
        HFE_STATE.LastCandidateKey := key
        HFE_STATE.HoverStartedAt := A_TickCount
        return
    }

    if (key = HFE_STATE.LastShownKey)
        return

    if (A_TickCount - HFE_STATE.HoverStartedAt >= HFE_CFG.HOVER_MS) {
        ShowFolderMenu(candidate.Path, candidate.Rect)
        HFE_STATE.LastShownKey := key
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
        Send "{Esc}"
    }
}

PreviewCurrentMenuItemWithQuickLook(*) {

    if (!HFE_MENU.CurrentPreviewPath)
        return false

    PreviewPathWithQuickLook(HFE_MENU.CurrentPreviewPath)
    return true
}

PreviewPathWithQuickLook(path) {

    if (!FileExist(path) && !DirExist(path))
        return false

    if (!HFE_STATE.QuickLookExePath)
        HFE_STATE.QuickLookExePath := FindQuickLookExePath()

    if (!HFE_STATE.QuickLookExePath)
        return false

    try Run QuoteCommandArg(HFE_STATE.QuickLookExePath) " " QuoteCommandArg(path), , "Hide"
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

GetDesktopFolderUnderMouse() {
    static lastListHwnd := 0
    static lastMouseX := ""
    static lastMouseY := ""
    static lastWindowHwnd := 0
    static lastControlHwnd := 0
    static lastTick := 0
    static lastResult := false

    profileTick := ProfileStart()
    listHwnd := GetDesktopListViewHwnd()
    if (!listHwnd) {
        lastResult := false
        return ProfileReturn("desktop.hit", profileTick, false, "no_list")
    }

    MouseGetPos &mouseX, &mouseY, &windowHwnd, &controlHwnd, 2
    canUseCachedHit := (lastTick
        && listHwnd = lastListHwnd
        && windowHwnd = lastWindowHwnd
        && controlHwnd = lastControlHwnd
        && A_TickCount - lastTick <= HFE_CFG.DESKTOP_HIT_CACHE_MS
        && IsSameDesktopHit(mouseX, mouseY, lastMouseX, lastMouseY, lastResult))

    if (canUseCachedHit) {
        return ProfileReturn("desktop.hit", profileTick, lastResult, "cache")
    }

    lastListHwnd := listHwnd
    lastMouseX := mouseX
    lastMouseY := mouseY
    lastWindowHwnd := windowHwnd
    lastControlHwnd := controlHwnd
    lastTick := A_TickCount

    if (!IsDesktopMouseContext(listHwnd, windowHwnd, controlHwnd)) {
        lastResult := false
        return ProfileReturn("desktop.hit", profileTick, false, "context")
    }

    itemIndex := DesktopListViewHitTest(listHwnd, mouseX, mouseY)
    if (itemIndex < 0) {
        lastResult := false
        return ProfileReturn("desktop.hit", profileTick, false, "miss")
    }

    itemName := GetDesktopItemName(listHwnd, itemIndex)
    
    trimmedName := Trim(itemName)
    if (!trimmedName) {
        lastResult := false
        return ProfileReturn("desktop.hit", profileTick, false, "empty_name")
    }

    resolved := ResolveDesktopFolder(trimmedName)
    if (!resolved) {
        lastResult := false
        return ProfileReturn("desktop.hit", profileTick, false, "not_folder")
    }

    resolved.Rect := DesktopListViewGetItemRect(listHwnd, itemIndex)
    if (!resolved.Rect)
        resolved.Rect := MakeFallbackIconRect(mouseX, mouseY)
    lastResult := resolved
    return ProfileReturn("desktop.hit", profileTick, resolved, "resolve")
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

    pt := Buffer(8, 0)
    NumPut("Int", screenX, pt, 0)
    NumPut("Int", screenY, pt, 4)
    if (!DllCall("ScreenToClient", "Ptr", listHwnd, "Ptr", pt.Ptr, "Int"))
        return -1

    hitInfo := Buffer(24, 0)
    NumPut("Int", NumGet(pt, 0, "Int"), hitInfo, 0)
    NumPut("Int", NumGet(pt, 4, "Int"), hitInfo, 4)

    if (!SendListViewStructMessage(listHwnd, LVM_HITTEST, 0, hitInfo, &result))
        return -1
    if (result < 0)
        return -1

    flags := NumGet(hitInfo, 8, "UInt")
    item := NumGet(hitInfo, 12, "Int")
    if (item < 0 || !(flags & LVHT_ONITEM))
        return -1

    return item
}

DesktopListViewGetItemRect(listHwnd, itemIndex) {
    static LVM_GETITEMRECT := 0x100E
    static LVIR_BOUNDS := 0

    rect := Buffer(16, 0)
    NumPut("Int", LVIR_BOUNDS, rect, 0)

    if (!SendListViewStructMessage(listHwnd, LVM_GETITEMRECT, itemIndex, rect, &result))
        return false
    if (!result)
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
}

GetDesktopItemName(listHwnd, itemIndex) {
    static LVM_GETITEMTEXTW := 0x1073
    static LVIF_TEXT := 0x0001

    lvItemSize := GetLvItemStructBytes()
    textBytes := HFE_CFG.DESKTOP_LVITEM_TEXT_CHARS * 2
    requiredSize := lvItemSize + textBytes
    ctx := GetDesktopListViewRemoteContext(listHwnd, requiredSize)
    if (!ctx)
        return ""

    request := Buffer(requiredSize, 0)
    NumPut("UInt", LVIF_TEXT, request, 0)
    NumPut("Int", itemIndex, request, 4)
    NumPut("Int", 0, request, 8)
    NumPut("Ptr", ctx.RemotePtr + lvItemSize, request, GetLvItemTextPtrOffset())
    NumPut("Int", HFE_CFG.DESKTOP_LVITEM_TEXT_CHARS, request, GetLvItemTextMaxOffset())

    bytesDone := 0
    if (!DllCall("WriteProcessMemory", "Ptr", ctx.Process, "Ptr", ctx.RemotePtr, "Ptr", request.Ptr, "UPtr", request.Size, "UPtr*", &bytesDone))
        return ""

    charCount := DllCall("SendMessageW", "Ptr", listHwnd, "UInt", LVM_GETITEMTEXTW, "Ptr", itemIndex, "Ptr", ctx.RemotePtr, "Ptr")
    if (charCount <= 0)
        return ""

    textBuffer := Buffer(textBytes, 0)
    if (!DllCall("ReadProcessMemory", "Ptr", ctx.Process, "Ptr", ctx.RemotePtr + lvItemSize, "Ptr", textBuffer.Ptr, "UPtr", textBuffer.Size, "UPtr*", &bytesDone))
        return ""

    return StrGet(textBuffer.Ptr, HFE_CFG.DESKTOP_LVITEM_TEXT_CHARS, "UTF-16")
}

GetLvItemTextPtrOffset() {
    return A_PtrSize = 8 ? 24 : 20
}

GetLvItemTextMaxOffset() {
    return A_PtrSize = 8 ? 32 : 24
}

GetLvItemStructBytes() {
    return A_PtrSize = 8 ? 88 : 60
}

SendListViewStructMessage(listHwnd, msg, wParam, localBuffer, &result) {
    result := 0
    ctx := GetDesktopListViewRemoteContext(listHwnd, localBuffer.Size)
    if (!ctx)
        return false

    bytesDone := 0
    if (!DllCall("WriteProcessMemory", "Ptr", ctx.Process, "Ptr", ctx.RemotePtr, "Ptr", localBuffer.Ptr, "UPtr", localBuffer.Size, "UPtr*", &bytesDone))
        return false

    result := DllCall("SendMessageW", "Ptr", listHwnd, "UInt", msg, "Ptr", wParam, "Ptr", ctx.RemotePtr, "Ptr")

    if (!DllCall("ReadProcessMemory", "Ptr", ctx.Process, "Ptr", ctx.RemotePtr, "Ptr", localBuffer.Ptr, "UPtr", localBuffer.Size, "UPtr*", &bytesDone))
        return false

    return true
}

GetDesktopListViewRemoteContext(listHwnd, requiredSize) {

    pid := 0
    DllCall("GetWindowThreadProcessId", "Ptr", listHwnd, "UInt*", &pid)
    if (!pid)
        return false

    if (HFE_DESKTOP.DesktopRemoteListHwnd = listHwnd
        && HFE_DESKTOP.DesktopRemotePid = pid
        && HFE_DESKTOP.DesktopRemoteProcessHandle
        && HFE_DESKTOP.DesktopRemotePtr
        && HFE_DESKTOP.DesktopRemoteSize >= requiredSize) {
        return { Process: HFE_DESKTOP.DesktopRemoteProcessHandle, RemotePtr: HFE_DESKTOP.DesktopRemotePtr, Size: HFE_DESKTOP.DesktopRemoteSize }
    }

    CleanupDesktopListViewRemoteBuffer()

    desiredAccess := HFE_WIN.PROCESS_VM_OPERATION | HFE_WIN.PROCESS_VM_READ | HFE_WIN.PROCESS_VM_WRITE | HFE_WIN.PROCESS_QUERY_LIMITED_INFORMATION
    processHandle := DllCall("OpenProcess", "UInt", desiredAccess, "Int", false, "UInt", pid, "Ptr")
    if (!processHandle)
        return false

    remoteSize := Max(requiredSize, HFE_CFG.DESKTOP_REMOTE_BUFFER_BYTES)
    remotePtr := DllCall("VirtualAllocEx", "Ptr", processHandle, "Ptr", 0, "UPtr", remoteSize, "UInt", HFE_WIN.MEM_COMMIT_RESERVE, "UInt", HFE_WIN.PAGE_READWRITE, "Ptr")
    if (!remotePtr) {
        DllCall("CloseHandle", "Ptr", processHandle, "Int")
        return false
    }

    HFE_DESKTOP.DesktopRemoteListHwnd := listHwnd
    HFE_DESKTOP.DesktopRemotePid := pid
    HFE_DESKTOP.DesktopRemoteProcessHandle := processHandle
    HFE_DESKTOP.DesktopRemotePtr := remotePtr
    HFE_DESKTOP.DesktopRemoteSize := remoteSize
    return { Process: HFE_DESKTOP.DesktopRemoteProcessHandle, RemotePtr: HFE_DESKTOP.DesktopRemotePtr, Size: HFE_DESKTOP.DesktopRemoteSize }
}

CleanupDesktopListViewRemoteBuffer(*) {

    if (HFE_DESKTOP.DesktopRemotePtr && HFE_DESKTOP.DesktopRemoteProcessHandle)
        try DllCall("VirtualFreeEx", "Ptr", HFE_DESKTOP.DesktopRemoteProcessHandle, "Ptr", HFE_DESKTOP.DesktopRemotePtr, "UPtr", 0, "UInt", HFE_WIN.MEM_RELEASE, "Int")
    if (HFE_DESKTOP.DesktopRemoteProcessHandle)
        try DllCall("CloseHandle", "Ptr", HFE_DESKTOP.DesktopRemoteProcessHandle, "Int")

    HFE_DESKTOP.DesktopRemoteListHwnd := 0
    HFE_DESKTOP.DesktopRemotePid := 0
    HFE_DESKTOP.DesktopRemoteProcessHandle := 0
    HFE_DESKTOP.DesktopRemotePtr := 0
    HFE_DESKTOP.DesktopRemoteSize := 0
}

ResolveDesktopFolder(itemName) {
    if (!itemName)
        return false

    cacheKey := GetDesktopResolveCacheKey(itemName)
    if (TryGetDesktopResolveCache(cacheKey, &cachedResult))
        return cachedResult

    result := ResolveDesktopFolderUncached(itemName)
    RememberDesktopResolveCache(cacheKey, result)
    return result
}

ResolveDesktopFolderUncached(itemName) {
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

GetDesktopResolveCacheKey(itemName) {
    return StrLower(itemName) "|" GetDesktopResolveScopeSignature()
}

GetDesktopResolveScopeSignature() {
    static cachedSignature := ""
    static cachedTick := 0
    static cachedDesktop := ""
    static cachedCommon := ""

    if (cachedTick
        && A_TickCount - cachedTick <= HFE_CFG.DESKTOP_SCOPE_SIGNATURE_CACHE_MS
        && cachedDesktop = A_Desktop
        && cachedCommon = A_DesktopCommon) {
        return cachedSignature
    }

    signature := ""
    for desktopDir in GetDesktopDirs() {
        signature .= "|" NormalizePathForCompare(desktopDir) ":" GetFileSignature(desktopDir)
    }
    cachedSignature := signature
    cachedTick := A_TickCount
    cachedDesktop := A_Desktop
    cachedCommon := A_DesktopCommon
    return signature
}

TryGetDesktopResolveCache(cacheKey, &result) {

    result := false
    if (!cacheKey || !HFE_CACHE.DesktopResolveCache.Has(cacheKey))
        return false

    cached := HFE_CACHE.DesktopResolveCache[cacheKey]
    if (A_TickCount - cached.Tick > HFE_CFG.DESKTOP_RESOLVE_CACHE_TTL_MS)
        return false

    cached.Tick := A_TickCount
    result := CloneDesktopResolveResult(cached.Result)
    return true
}

RememberDesktopResolveCache(cacheKey, result) {

    if (!cacheKey)
        return

    if (!HFE_CACHE.DesktopResolveCache.Has(cacheKey))
        HFE_CACHE.DesktopResolveCacheKeys.Push(cacheKey)

    HFE_CACHE.DesktopResolveCache[cacheKey] := { Tick: A_TickCount, Result: CloneDesktopResolveResult(result) }
    TrimDesktopResolveCache()
}

CloneDesktopResolveResult(result) {
    if (!result)
        return false

    return { Path: result.Path, Source: result.Source }
}

TrimDesktopResolveCache() {

    TrimCacheToLimit(HFE_CACHE.DesktopResolveCacheKeys, HFE_CACHE.DesktopResolveCache, HFE_CFG.DESKTOP_RESOLVE_CACHE_LIMIT)
}

TrimCacheToLimit(cacheKeys, cacheMap, limit) {
    while (cacheKeys.Length > limit) {
        cacheKey := cacheKeys.RemoveAt(1)
        if (cacheMap.Has(cacheKey))
            cacheMap.Delete(cacheKey)
    }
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
        folderCount := entries.Folders.Length
        isFolder := itemNumber <= folderCount
        entry := isFolder ? entries.Folders[itemNumber] : entries.Files[itemNumber - folderCount]
        label := EscapeMenuText(entry.Name)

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
    static MNC_SELECT := 3

    if (!HFE_MENU.MenuShowing)
        return

    charCode := wParam & 0xFFFF
    if (charCode != VK_SPACE)
        return

    position := TryUpdatePreviewPathFromMenuPoint(lParam, hwnd)
    if (position < 0 && lParam = HFE_MENU.CurrentMenuHandle)
        position := HFE_MENU.CurrentMenuPosition

    PreviewCurrentMenuItemWithQuickLook()
    if (position < 0)
        position := 0

    return (MNC_SELECT << 16) | (position & 0xFFFF)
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

CollectMenuEntries(folderPath) {

    profileTick := ProfileStart()
    EnsureMenuEntryDiskCacheLoaded()
    cacheKey := GetMenuEntryCacheKey(folderPath)
    baseSignature := GetFileSignature(folderPath)
    scanned := ReadMenuEntriesWithSignature(folderPath)
    signature := BuildMenuEntrySignature(baseSignature, scanned.ContentSignature)
    if (signature && HFE_CACHE.MenuEntryCache.Has(cacheKey)) {
        cached := HFE_CACHE.MenuEntryCache[cacheKey]
        if (cached.Signature = signature)
            return ProfileReturn("menu.collect", profileTick, cached.Entries, "hit")
    }

    entries := scanned.Entries
    if (signature && !entries.ReadError)
        RememberMenuEntries(cacheKey, signature, entries)

    return ProfileReturn("menu.collect", profileTick, entries, entries.ReadError ? "read_error" : "miss")
}

BuildMenuEntrySignature(baseSignature, contentSignature) {
    if (!baseSignature || !contentSignature)
        return ""

    return "v2:" baseSignature ":" contentSignature
}

UpdateMenuEntrySignatureHash(hash, kind, name) {
    hash := hash ^ Ord(kind)
    hash := (hash * 16777619) & 0xFFFFFFFF
    hash := hash ^ 124
    hash := (hash * 16777619) & 0xFFFFFFFF
    Loop Parse name {
        hash := hash ^ Ord(A_LoopField)
        hash := (hash * 16777619) & 0xFFFFFFFF
    }
    hash := hash ^ 10
    return (hash * 16777619) & 0xFFFFFFFF
}

FormatMenuEntryContentSignature(folderCount, fileCount, hash) {
    return "d" folderCount ":f" fileCount ":h" Format("{:08X}", hash)
}

ReadMenuEntriesWithSignature(folderPath) {
    profileTick := ProfileStart()
    folders := []
    files := []
    folderCount := 0
    fileCount := 0
    hash := 2166136261
    readError := false

    try {
        Loop Files folderPath "\*", "D" {
            if (HasHiddenOrSystemAttrib(A_LoopFileAttrib))
                continue

            folderCount += 1
            hash := UpdateMenuEntrySignatureHash(hash, "D", A_LoopFileName)
            folders.Push({ Name: A_LoopFileName, Path: A_LoopFileFullPath })
        }

        Loop Files folderPath "\*", "F" {
            if (HasHiddenOrSystemAttrib(A_LoopFileAttrib))
                continue

            fileCount += 1
            hash := UpdateMenuEntrySignatureHash(hash, "F", A_LoopFileName)
            files.Push({ Name: A_LoopFileName, Path: A_LoopFileFullPath })
        }
    } catch {
        readError := true
    }

    SortEntriesByName(folders)
    SortEntriesByName(files)
    entries := { Folders: folders, Files: files, ReadError: readError }
    contentSignature := readError ? "" : FormatMenuEntryContentSignature(folderCount, fileCount, hash)
    ProfileEnd("menu.scan", profileTick, readError ? "read_error" : "items=" (folderCount + fileCount))
    return { Entries: entries, ContentSignature: contentSignature }
}

GetMenuEntryCacheKey(folderPath) {
    cacheKey := NormalizePathForCompare(folderPath)
    return cacheKey ? cacheKey : folderPath
}

RememberMenuEntries(cacheKey, signature, entries) {
    RememberMenuEntriesInMemory(cacheKey, signature, entries)
    ScheduleMenuEntryDiskCacheFlush()
}

RememberMenuEntriesInMemory(cacheKey, signature, entries) {

    if (!cacheKey)
        return

    if (!HFE_CACHE.MenuEntryCache.Has(cacheKey))
        HFE_CACHE.MenuEntryCacheKeys.Push(cacheKey)

    HFE_CACHE.MenuEntryCache[cacheKey] := { Signature: signature, Entries: entries }
    TrimMenuEntryCache()
}

TrimMenuEntryCache() {

    TrimCacheToLimit(HFE_CACHE.MenuEntryCacheKeys, HFE_CACHE.MenuEntryCache, HFE_CFG.MENU_ENTRY_CACHE_LIMIT)
}

EnsureMenuEntryDiskCacheLoaded() {

    if (HFE_CACHE.MenuEntryDiskCacheLoaded)
        return

    HFE_CACHE.MenuEntryDiskCacheLoaded := true
    LoadMenuEntryDiskCache()
}

LoadMenuEntryDiskCache() {

    cacheFile := GetMenuEntryDiskCachePath()
    if (!FileExist(cacheFile))
        return

    try {
        text := FileRead(cacheFile, "UTF-8")
    } catch {
        return
    }

    currentKey := ""
    currentSignature := ""
    currentEntries := false
    Loop Parse text, "`n", "`r" {
        line := A_LoopField
        if (A_Index = 1) {
            line := StrReplace(line, Chr(0xFEFF))
            if (line != HFE_CFG.MENU_ENTRY_DISK_CACHE_VERSION)
                return
            continue
        }

        if (!line)
            continue

        fields := StrSplit(line, "`t")
        marker := fields.Length >= 1 ? fields[1] : ""
        if (marker = "FOLDER") {
            RememberLoadedMenuEntryCacheRecord(currentKey, currentSignature, currentEntries)
            currentKey := fields.Length >= 2 ? DecodeCacheField(fields[2]) : ""
            currentSignature := fields.Length >= 3 ? DecodeCacheField(fields[3]) : ""
            currentEntries := { Folders: [], Files: [], ReadError: false }
            continue
        }

        if (marker = "END") {
            RememberLoadedMenuEntryCacheRecord(currentKey, currentSignature, currentEntries)
            currentKey := ""
            currentSignature := ""
            currentEntries := false
            continue
        }

        if (!currentEntries || fields.Length < 3)
            continue

        entry := { Name: DecodeCacheField(fields[2]), Path: DecodeCacheField(fields[3]) }
        if (marker = "D")
            currentEntries.Folders.Push(entry)
        else if (marker = "F")
            currentEntries.Files.Push(entry)
    }

    RememberLoadedMenuEntryCacheRecord(currentKey, currentSignature, currentEntries)
}

RememberLoadedMenuEntryCacheRecord(cacheKey, signature, entries) {
    if (!cacheKey || !signature || !entries || entries.ReadError)
        return

    RememberMenuEntriesInMemory(cacheKey, signature, entries)
}

ScheduleMenuEntryDiskCacheFlush() {

    HFE_CACHE.MenuEntryDiskCacheDirty := true
    SetTimer FlushMenuEntryDiskCache, -HFE_CFG.MENU_ENTRY_DISK_CACHE_WRITE_DELAY_MS
}

FlushMenuEntryDiskCache(*) {

    if (!HFE_CACHE.MenuEntryDiskCacheDirty)
        return

    cacheDir := GetMenuEntryDiskCacheDir()
    cacheFile := GetMenuEntryDiskCachePath()
    try DirCreate cacheDir

    cacheText := HFE_CFG.MENU_ENTRY_DISK_CACHE_VERSION "`n"
    for cacheKey in HFE_CACHE.MenuEntryCacheKeys {
        if (!HFE_CACHE.MenuEntryCache.Has(cacheKey))
            continue

        cached := HFE_CACHE.MenuEntryCache[cacheKey]
        if (!cached.HasOwnProp("Entries") || !cached.HasOwnProp("Signature") || !cached.Signature)
            continue
        if (cached.Entries.ReadError)
            continue

        cacheText .= "FOLDER`t" EncodeCacheField(cacheKey) "`t" EncodeCacheField(cached.Signature) "`n"
        for entry in cached.Entries.Folders
            cacheText .= "D`t" EncodeCacheField(entry.Name) "`t" EncodeCacheField(entry.Path) "`n"
        for entry in cached.Entries.Files
            cacheText .= "F`t" EncodeCacheField(entry.Name) "`t" EncodeCacheField(entry.Path) "`n"
        cacheText .= "END`n"
    }

    if (WriteAtomicCacheFile(cacheFile, cacheText))
        HFE_CACHE.MenuEntryDiskCacheDirty := false
}

WriteAtomicCacheFile(cacheFile, content, encoding := "UTF-8-RAW") {
    tempFile := cacheFile "." GetOwnPid() ".tmp"
    try FileDelete tempFile

    try {
        FileAppend content, tempFile, encoding
        FileMove tempFile, cacheFile, 1
        return true
    } catch {
        try FileDelete tempFile
        return false
    }
}

GetMenuEntryDiskCacheDir() {
    localAppData := EnvGet("LOCALAPPDATA")
    if (!localAppData)
        localAppData := A_Temp

    return localAppData "\HoverFolderExpander"
}

GetMenuEntryDiskCachePath() {
    return GetMenuEntryDiskCacheDir() "\menu-entry-cache.tsv"
}

EncodeCacheField(value) {
    value := StrReplace(value, "%", "%25")
    value := StrReplace(value, "`t", "%09")
    value := StrReplace(value, "`r", "%0D")
    value := StrReplace(value, "`n", "%0A")
    return value
}

DecodeCacheField(value) {
    value := StrReplace(value, "%0A", "`n")
    value := StrReplace(value, "%0D", "`r")
    value := StrReplace(value, "%09", "`t")
    value := StrReplace(value, "%25", "%")
    return value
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

    hIcon := GetMenuShellIconHandle(itemPath, isFolder)
    if (!hIcon)
        return

    try {
        folderMenu.SetIcon(itemName, "HICON:*" hIcon, , HFE_CFG.MENU_ICON_SIZE)
    } catch {
    }
}

GetMenuShellIconHandle(itemPath, isFolder) {

    profileTick := ProfileStart()
    if (isFolder)
        return ProfileReturn("icon.menu", profileTick, GetShellIconHandle(itemPath, isFolder), "folder")

    ext := GetFileExtensionWithDot(itemPath)
    if (!IsShortcutIconExt(ext))
        return ProfileReturn("icon.menu", profileTick, GetShellIconHandle(itemPath, isFolder), ext ? ext : "file")

    cacheKey := GetPathShellIconCacheKey(itemPath)
    if (HFE_ICON.IconHandleCache.Has(cacheKey))
        return ProfileReturn("icon.menu", profileTick, HFE_ICON.IconHandleCache[cacheKey], "shortcut_hit")

    if (ShouldResolveShortcutIconImmediately(itemPath)) {
        RememberShortcutIconPath(itemPath)
        hIcon := GetShellIconHandle(itemPath, false)
        if (hIcon)
            return ProfileReturn("icon.menu", profileTick, hIcon, "shortcut_direct")
    }

    QueueShortcutIconWarmup(itemPath)
    return ProfileReturn("icon.menu", profileTick, GetGenericShellIconHandle(ext), "shortcut_generic")
}

GetShellIconHandle(itemPath, isFolder) {

    profileTick := ProfileStart()
    cacheKey := GetShellIconCacheKey(itemPath, isFolder)
    if (HFE_ICON.IconHandleCache.Has(cacheKey))
        return ProfileReturn("icon.shell", profileTick, HFE_ICON.IconHandleCache[cacheKey], "hit")

    flags := HFE_WIN.SHGFI_ICON | HFE_WIN.SHGFI_SMALLICON
    if (isFolder) {
        hIcon := TryGetShellIconHandle("Folder", HFE_WIN.FILE_ATTRIBUTE_DIRECTORY, flags | HFE_WIN.SHGFI_USEFILEATTRIBUTES)
        return ProfileReturn("icon.shell", profileTick, RememberShellIconHandle(cacheKey, hIcon), "folder")
    }

    ext := GetFileExtensionWithDot(itemPath)
    if (ShouldUsePathSpecificIcon(ext)) {
        hIcon := TryGetShellIconHandle(itemPath, 0, flags)
        return ProfileReturn("icon.shell", profileTick, RememberShellIconHandle(cacheKey, hIcon), "path:" ext)
    }

    if (ext) {
        hIcon := TryGetShellIconHandle(ext, HFE_WIN.FILE_ATTRIBUTE_NORMAL, flags | HFE_WIN.SHGFI_USEFILEATTRIBUTES)
        return ProfileReturn("icon.shell", profileTick, RememberShellIconHandle(cacheKey, hIcon), "ext:" ext)
    }

    return ProfileReturn("icon.shell", profileTick, 0, "none")
}

GetGenericShellIconHandle(ext) {

    profileTick := ProfileStart()
    ext := StrLower(ext)
    if (!ext)
        return ProfileReturn("icon.generic", profileTick, 0, "none")

    cacheKey := "ext:" ext
    if (HFE_ICON.IconHandleCache.Has(cacheKey))
        return ProfileReturn("icon.generic", profileTick, HFE_ICON.IconHandleCache[cacheKey], "hit")

    flags := HFE_WIN.SHGFI_ICON | HFE_WIN.SHGFI_SMALLICON | HFE_WIN.SHGFI_USEFILEATTRIBUTES
    hIcon := TryGetShellIconHandle(ext, HFE_WIN.FILE_ATTRIBUTE_NORMAL, flags)
    return ProfileReturn("icon.generic", profileTick, RememberShellIconHandle(cacheKey, hIcon), ext)
}

RememberShellIconHandle(cacheKey, hIcon) {

    if (!hIcon)
        return 0

    HFE_ICON.IconHandleCache[cacheKey] := hIcon
    if (SubStr(cacheKey, 1, 5) = "path:")
        HFE_ICON.IconPathCacheKeys.Push(cacheKey)

    return hIcon
}

ShouldUsePathSpecificIcon(ext) {
    return HFE_CFG.PATH_SPECIFIC_ICON_EXTS.Has(StrLower(ext))
}

IsShortcutIconExt(ext) {
    return HFE_CFG.SHORTCUT_ICON_EXTS.Has(StrLower(ext))
}

ShouldResolveShortcutIconImmediately(itemPath) {
    static directIconByPath := Map()

    if (StrLower(GetFileExtensionWithDot(itemPath)) != ".lnk")
        return false

    cacheKey := GetShortcutIconPathCacheKey(itemPath)
    if (!cacheKey)
        return false
    if (directIconByPath.Has(cacheKey))
        return directIconByPath[cacheKey]

    targetPath := GetShortcutTarget(itemPath)
    directIconByPath[cacheKey] := !targetPath
    return directIconByPath[cacheKey]
}

GetPathShellIconCacheKey(itemPath) {
    return "path:" StrLower(itemPath)
}

QueueShortcutIconWarmup(itemPath, rememberPath := true) {

    cacheKey := GetPathShellIconCacheKey(itemPath)
    if (rememberPath)
        RememberShortcutIconPath(itemPath)

    if (!cacheKey || HFE_ICON.IconHandleCache.Has(cacheKey) || HFE_ICON.PendingShortcutIconWarmupKeys.Has(cacheKey))
        return

    while (HFE_ICON.PendingShortcutIconWarmup.Length >= HFE_CFG.MENU_SHORTCUT_ICON_WARMUP_QUEUE_LIMIT) {
        dropped := HFE_ICON.PendingShortcutIconWarmup.RemoveAt(1)
        if (HFE_ICON.PendingShortcutIconWarmupKeys.Has(dropped.Key))
            HFE_ICON.PendingShortcutIconWarmupKeys.Delete(dropped.Key)
    }

    HFE_ICON.PendingShortcutIconWarmup.Push({ Key: cacheKey, Path: itemPath })
    HFE_ICON.PendingShortcutIconWarmupKeys[cacheKey] := true

    if (!HFE_ICON.ShortcutIconWarmupScheduled) {
        HFE_ICON.ShortcutIconWarmupScheduled := true
        SetTimer WarmNextShortcutIconCacheEntry, -HFE_CFG.MENU_SHORTCUT_ICON_WARMUP_STEP_MS
    }
}

WarmNextShortcutIconCacheEntry(*) {

    if (HFE_MENU.MenuShowing) {
        SetTimer WarmNextShortcutIconCacheEntry, -HFE_CFG.MENU_SHORTCUT_ICON_WARMUP_PAUSE_MS
        return
    }

    if (!HFE_ICON.PendingShortcutIconWarmup.Length) {
        HFE_ICON.ShortcutIconWarmupScheduled := false
        return
    }

    item := HFE_ICON.PendingShortcutIconWarmup.RemoveAt(1)
    if (HFE_ICON.PendingShortcutIconWarmupKeys.Has(item.Key))
        HFE_ICON.PendingShortcutIconWarmupKeys.Delete(item.Key)

    try GetShellIconHandle(item.Path, false)

    if (HFE_ICON.PendingShortcutIconWarmup.Length) {
        SetTimer WarmNextShortcutIconCacheEntry, -HFE_CFG.MENU_SHORTCUT_ICON_WARMUP_STEP_MS
    } else {
        HFE_ICON.ShortcutIconWarmupScheduled := false
    }
}

QueueCachedShortcutIconWarmups() {

    EnsureShortcutIconPathDiskCacheLoaded()

    for cacheKey in HFE_CACHE.ShortcutIconPathCacheKeys {
        if (!HFE_CACHE.ShortcutIconPathCache.Has(cacheKey))
            continue

        path := HFE_CACHE.ShortcutIconPathCache[cacheKey].Path
        if (!IsShortcutIconPath(path))
            continue

        QueueShortcutIconWarmup(path, false)
    }
}

RememberShortcutIconPath(path) {
    EnsureShortcutIconPathDiskCacheLoaded()
    if (!IsShortcutIconPath(path))
        return

    if (RememberShortcutIconPathInMemory(path))
        ScheduleShortcutIconPathDiskCacheFlush()
}

RememberShortcutIconPathInMemory(path) {

    cacheKey := GetShortcutIconPathCacheKey(path)
    if (!cacheKey)
        return false

    changed := false
    if (!HFE_CACHE.ShortcutIconPathCache.Has(cacheKey)) {
        HFE_CACHE.ShortcutIconPathCacheKeys.Push(cacheKey)
        changed := true
    } else if (HFE_CACHE.ShortcutIconPathCache[cacheKey].Path != path) {
        changed := true
    }

    HFE_CACHE.ShortcutIconPathCache[cacheKey] := { Path: path }
    TrimShortcutIconPathCache()
    return changed
}

TrimShortcutIconPathCache() {

    TrimCacheToLimit(HFE_CACHE.ShortcutIconPathCacheKeys, HFE_CACHE.ShortcutIconPathCache, HFE_CFG.SHORTCUT_ICON_PATH_CACHE_LIMIT)
}

GetShortcutIconPathCacheKey(path) {
    cacheKey := NormalizePathForCompare(path)
    return cacheKey ? cacheKey : StrLower(path)
}

IsShortcutIconPath(path) {
    return path && IsShortcutIconExt(GetFileExtensionWithDot(path)) && FileExist(path)
}

EnsureShortcutIconPathDiskCacheLoaded() {

    if (HFE_CACHE.ShortcutIconPathDiskCacheLoaded)
        return

    HFE_CACHE.ShortcutIconPathDiskCacheLoaded := true
    LoadShortcutIconPathDiskCache()
}

LoadShortcutIconPathDiskCache() {

    cacheFile := GetShortcutIconPathDiskCachePath()
    if (!FileExist(cacheFile))
        return

    try {
        text := FileRead(cacheFile, "UTF-8")
    } catch {
        return
    }

    skipped := false
    Loop Parse text, "`n", "`r" {
        line := A_LoopField
        if (A_Index = 1) {
            line := StrReplace(line, Chr(0xFEFF))
            if (line != HFE_CFG.SHORTCUT_ICON_PATH_CACHE_VERSION)
                return
            continue
        }

        if (!line)
            continue

        fields := StrSplit(line, "`t")
        if (fields.Length < 2 || fields[1] != "PATH") {
            skipped := true
            continue
        }

        path := DecodeCacheField(fields[2])
        if (IsShortcutIconPath(path))
            RememberShortcutIconPathInMemory(path)
        else
            skipped := true
    }

    if (skipped)
        ScheduleShortcutIconPathDiskCacheFlush()
}

ScheduleShortcutIconPathDiskCacheFlush() {

    HFE_CACHE.ShortcutIconPathDiskCacheDirty := true
    SetTimer FlushShortcutIconPathDiskCache, -HFE_CFG.SHORTCUT_ICON_PATH_CACHE_WRITE_DELAY_MS
}

FlushShortcutIconPathDiskCache(*) {

    if (!HFE_CACHE.ShortcutIconPathDiskCacheDirty)
        return

    cacheDir := GetMenuEntryDiskCacheDir()
    cacheFile := GetShortcutIconPathDiskCachePath()
    try DirCreate cacheDir

    cacheText := HFE_CFG.SHORTCUT_ICON_PATH_CACHE_VERSION "`n"
    for cacheKey in HFE_CACHE.ShortcutIconPathCacheKeys {
        if (!HFE_CACHE.ShortcutIconPathCache.Has(cacheKey))
            continue

        path := HFE_CACHE.ShortcutIconPathCache[cacheKey].Path
        if (!IsShortcutIconPath(path))
            continue

        cacheText .= "PATH`t" EncodeCacheField(path) "`n"
    }

    if (WriteAtomicCacheFile(cacheFile, cacheText))
        HFE_CACHE.ShortcutIconPathDiskCacheDirty := false
}

GetShortcutIconPathDiskCachePath() {
    return GetMenuEntryDiskCacheDir() "\shortcut-icon-paths.tsv"
}

GetShellIconCacheKey(itemPath, isFolder) {
    if (isFolder)
        return "folder"

    ext := StrLower(GetFileExtensionWithDot(itemPath))
    if (ShouldUsePathSpecificIcon(ext))
        return GetPathShellIconCacheKey(itemPath)

    if (ext)
        return "ext:" ext

    return "file"
}

DestroyIconHandleCache() {

    for cacheKey, hIcon in HFE_ICON.IconHandleCache {
        try DllCall("DestroyIcon", "Ptr", hIcon)
    }
    HFE_ICON.IconHandleCache := Map()
    HFE_ICON.IconPathCacheKeys := []
}

TrimPathIconCache() {

    while (HFE_ICON.IconPathCacheKeys.Length > HFE_CFG.ICON_PATH_CACHE_LIMIT) {
        cacheKey := HFE_ICON.IconPathCacheKeys.RemoveAt(1)
        if (!HFE_ICON.IconHandleCache.Has(cacheKey))
            continue

        hIcon := HFE_ICON.IconHandleCache[cacheKey]
        HFE_ICON.IconHandleCache.Delete(cacheKey)
        try DllCall("DestroyIcon", "Ptr", hIcon)
    }
}

TryGetShellIconHandle(itemPath, attributes, flags) {
    profileTick := ProfileStart()
    shFileInfo := Buffer(A_PtrSize + HFE_CFG.SHFILEINFO_EXTRA_BYTES, 0)
    result := DllCall("Shell32\SHGetFileInfoW",
        "Str", itemPath,
        "UInt", attributes,
        "Ptr", shFileInfo.Ptr,
        "UInt", shFileInfo.Size,
        "UInt", flags,
        "UPtr")

    if (!result)
        return ProfileReturn("icon.shgetfileinfo", profileTick, 0, "fail")

    return ProfileReturn("icon.shgetfileinfo", profileTick, NumGet(shFileInfo, 0, "Ptr"), "ok")
}

GetFileExtensionWithDot(itemPath) {
    if (RegExMatch(itemPath, "\.([^\\/:.]+)$", &match))
        return "." match[1]

    return ""
}

AddDisabledItem(folderMenu, label) {
    itemName := EscapeMenuText(label)
    folderMenu.Add(itemName, NoOpCallback)
    folderMenu.Disable(itemName)
}

NoOpCallback(*) {
    return 0
}

OpenRegisteredMenuPath(itemName := "", itemPos := 0, menuObj := 0) {
    path := GetRegisteredMenuPathFromCallback(itemPos, menuObj)
    if (!path)
        return

    OpenPath(path)
}

GetRegisteredMenuPathFromCallback(itemPos, menuObj) {

    if (menuObj && itemPos) {
        try {
            hMenu := menuObj.Handle
        } catch {
            hMenu := 0
        }

        if (hMenu) {
            zeroBasedPosition := itemPos - 1
            key := MenuPreviewKey("pos", hMenu, zeroBasedPosition)
            if (HFE_MENU.MenuPreviewByKey.Has(key))
                return HFE_MENU.MenuPreviewByKey[key]

            fallbackKey := MenuPreviewKey("pos", hMenu, itemPos)
            if (HFE_MENU.MenuPreviewByKey.Has(fallbackKey))
                return HFE_MENU.MenuPreviewByKey[fallbackKey]
        }
    }

    if (HFE_MENU.CurrentMenuHandle && HFE_MENU.CurrentMenuPosition >= 0) {
        key := MenuPreviewKey("pos", HFE_MENU.CurrentMenuHandle, HFE_MENU.CurrentMenuPosition)
        if (HFE_MENU.MenuPreviewByKey.Has(key))
            return HFE_MENU.MenuPreviewByKey[key]
    }

    return HFE_MENU.CurrentPreviewPath
}

OpenPath(path) {
    if (ShouldSuppressDuplicateOpen(path))
        return

    try {
        foregroundExeName := ""
        foregroundInitialPidSet := Map()
        if (!DirExist(path)) {
            try {
                foregroundExeName := GetForegroundTargetExeNameForPath(path)
                if (foregroundExeName)
                    foregroundInitialPidSet := CollectProcessPidsByName(foregroundExeName)
            } catch {
                foregroundExeName := ""
                foregroundInitialPidSet := Map()
            }
        }

        PrepareShellForegroundOpen()
        opened := ShellExecuteOpen(path)
        if (opened && foregroundExeName)
            BringOpenedFileToFront(path, foregroundExeName, foregroundInitialPidSet)
    }
}

PrepareShellForegroundOpen() {
    DllCall("User32\AllowSetForegroundWindow", "Int", -1, "Int")
}

ShellExecuteOpen(target) {
    if (!target)
        return false

    result := DllCall("Shell32\ShellExecuteW",
        "Ptr", 0,
        "Str", "open",
        "Str", target,
        "Ptr", 0,
        "Ptr", 0,
        "Int", HFE_WIN.SW_SHOWNORMAL,
        "Ptr")
    return result > 32
}

BringOpenedFileToFront(targetPath, exeName, initialPidSet) {

    if (!targetPath || !exeName)
        return

    HFE_OPEN.PendingForegroundPath := targetPath
    HFE_OPEN.PendingForegroundExeName := exeName
    HFE_OPEN.PendingForegroundInitialPidSet := initialPidSet
    HFE_OPEN.PendingForegroundUntilTick := A_TickCount + HFE_CFG.OPEN_FOREGROUND_TIMEOUT_MS
    ScheduleOpenedFileForegroundRetry(HFE_CFG.OPEN_FOREGROUND_INITIAL_DELAY_MS)
}

ScheduleOpenedFileForegroundRetry(delayMs) {

    SetTimer TryBringPendingOpenedFileToFront, -delayMs
}

TryBringPendingOpenedFileToFront(*) {

    targetPath := HFE_OPEN.PendingForegroundPath
    exeName := HFE_OPEN.PendingForegroundExeName
    if (!targetPath || !exeName)
        return

    profileTick := ProfileStart()
    try {
        hwnd := FindTopWindowOfProcessName(exeName, HFE_OPEN.PendingForegroundInitialPidSet)
        if (hwnd) {
            ForceForegroundWindow(hwnd)
            ClearPendingOpenedFileForeground()
            return ProfileEnd("open.foreground", profileTick, targetPath)
        }
    }
    ProfileEnd("open.foreground", profileTick, targetPath)

    if (A_TickCount < HFE_OPEN.PendingForegroundUntilTick) {
        ScheduleOpenedFileForegroundRetry(HFE_CFG.OPEN_FOREGROUND_RETRY_MS)
    } else {
        ClearPendingOpenedFileForeground()
    }
}

ClearPendingOpenedFileForeground() {

    HFE_OPEN.PendingForegroundPath := ""
    HFE_OPEN.PendingForegroundExeName := ""
    HFE_OPEN.PendingForegroundInitialPidSet := Map()
    HFE_OPEN.PendingForegroundUntilTick := 0
}

GetForegroundTargetExeNameForPath(path) {

    if (!path)
        return ""

    probePath := path
    if (StrLower(GetFileExtensionWithDot(path)) = ".lnk") {
        targetPath := GetShortcutTarget(path)
        if (targetPath)
            probePath := targetPath
    }

    if (StrLower(GetFileExtensionWithDot(probePath)) = ".exe") {
        SplitPath(probePath, &exeName)
        return exeName
    }

    return GetAssociatedExeName(probePath)
}

GetAssociatedExeName(targetPath) {

    ext := GetFileExtensionWithDot(targetPath)
    if (!ext)
        return ""

    static ASSOCSTR_EXECUTABLE := 2
    buf := Buffer(260 * 2)
    exePath := ""

    for verb in ["open", ""] {
        cch := 260
        extraArg := verb ? "WStr" : "Ptr"
        extraVal := verb ? verb : 0
        hr := DllCall("shlwapi\AssocQueryStringW",
            "UInt", 0,
            "UInt", ASSOCSTR_EXECUTABLE,
            "WStr", ext,
            extraArg, extraVal,
            "Ptr", buf,
            "UInt*", &cch, "UInt")
        if (hr = 0) { ; S_OK == 0
            exePath := StrGet(buf, "UTF-16")
            break
        }
    }
    if (!exePath)
        return ""

    exePath := StripSurroundingQuotes(Trim(exePath))
    SplitPath(exePath, &exeName)
    return exeName
}

FindTopWindowOfProcessName(exeName, oldPidSet := 0) {

    if (!exeName)
        return 0

    pidSet := CollectProcessPidsByName(exeName)
    if (!pidSet.Count)
        return 0

    if (IsObject(oldPidSet)) {
        newPidSet := SubtractPidSet(pidSet, oldPidSet)
        if (newPidSet.Count) {
            hwnd := FindTopWindowOfPidSet(exeName, newPidSet)
            if (hwnd)
                return hwnd
        }
    }

    return FindTopWindowOfPidSet(exeName, pidSet)
}

SubtractPidSet(pidSet, oldPidSet) {

    result := Map()
    for pid, _ in pidSet {
        if (!oldPidSet.Has(pid))
            result[pid] := true
    }
    return result
}

FindTopWindowOfPidSet(exeName, pidSet) {

    if (!pidSet.Count)
        return 0

    HFE_OPEN.ForegroundPidSet := pidSet
    HFE_OPEN.ForegroundResultHwnd := 0

    enumProc := CallbackCreate(OpenForegroundEnumProc, "Fast", 2)
    try DllCall("User32\EnumWindows", "Ptr", enumProc, "Ptr", 0, "Int")
    CallbackFree(enumProc)

    hwnd := HFE_OPEN.ForegroundResultHwnd
    HFE_OPEN.ForegroundPidSet := Map()
    HFE_OPEN.ForegroundResultHwnd := 0
    return hwnd
}

CollectProcessPidsByName(exeName) {

    pidSet := Map()
    snap := 0
    try snap := DllCall("Kernel32\CreateToolhelp32Snapshot", "UInt", 0x2, "UInt", 0, "Ptr")
    if (!snap || snap = -1) ; -1 == INVALID_HANDLE_VALUE
        return pidSet

    pidOffset := 8
    heapOffset := (A_PtrSize = 8) ? 16 : 12
    exeNameOffset := heapOffset + A_PtrSize + 20
    entrySize := exeNameOffset + 260 * 2
    entrySize := (A_PtrSize = 8) ? 568 : 556
    entry := Buffer(entrySize)
    NumPut("UInt", entrySize, entry, 0)

    targetLower := StrLower(exeName)
    if (DllCall("Kernel32\Process32FirstW", "Ptr", snap, "Ptr", entry, "Int")) {
        loop {
            procName := StrGet(entry.Ptr + exeNameOffset, 260, "UTF-16")
            if (StrLower(procName) = targetLower)
                pidSet[NumGet(entry, pidOffset, "UInt")] := true
        } until !DllCall("Kernel32\Process32NextW", "Ptr", snap, "Ptr", entry, "Int")
    }

    DllCall("Kernel32\CloseHandle", "Ptr", snap, "Int")
    return pidSet
}

OpenForegroundEnumProc(hwnd, lParam) {

    if (!DllCall("User32\IsWindowVisible", "Ptr", hwnd, "Int"))
        return 1

    exStyle := DllCall("User32\GetWindowLongPtrW", "Ptr", hwnd, "Int", HFE_WIN.GWL_EXSTYLE, "Ptr")
    if (exStyle & HFE_WIN.WS_EX_TOOLWINDOW)
        return 1

    titleLen := DllCall("User32\GetWindowTextLengthW", "Ptr", hwnd, "Int")
    if (titleLen <= 0)
        return 1

    pid := 0
    DllCall("User32\GetWindowThreadProcessId", "Ptr", hwnd, "UInt*", &pid, "UInt")
    if (pid && HFE_OPEN.ForegroundPidSet.Has(pid)) {
        HFE_OPEN.ForegroundResultHwnd := hwnd
        return 0
    }

    return 1
}

ForceForegroundWindow(hwnd) {

    if (!hwnd || !DllCall("User32\IsWindow", "Ptr", hwnd, "Int"))
        return

    if (DllCall("User32\IsIconic", "Ptr", hwnd, "Int"))
        DllCall("User32\ShowWindow", "Ptr", hwnd, "Int", HFE_WIN.SW_RESTORE)

    if (DllCall("User32\GetForegroundWindow", "Ptr") = hwnd)
        return

    ourThread := DllCall("Kernel32\GetCurrentThreadId", "UInt")
    fgHwnd := DllCall("User32\GetForegroundWindow", "Ptr")
    fgThread := DllCall("User32\GetWindowThreadProcessId", "Ptr", fgHwnd, "Ptr", 0, "UInt")
    targetThread := DllCall("User32\GetWindowThreadProcessId", "Ptr", hwnd, "Ptr", 0, "UInt")

    attachedFg := false
    attachedTarget := false
    if (fgThread && fgThread != ourThread)
        attachedFg := DllCall("User32\AttachThreadInput", "UInt", ourThread, "UInt", fgThread, "Int", true, "Int")
    if (targetThread && targetThread != ourThread)
        attachedTarget := DllCall("User32\AttachThreadInput", "UInt", ourThread, "UInt", targetThread, "Int", true, "Int")

    try {
        DllCall("User32\SetForegroundWindow", "Ptr", hwnd, "Int")
        DllCall("User32\BringWindowToTop", "Ptr", hwnd, "Int")
    }

    if (attachedFg)
        DllCall("User32\AttachThreadInput", "UInt", ourThread, "UInt", fgThread, "Int", false, "Int")
    if (attachedTarget)
        DllCall("User32\AttachThreadInput", "UInt", ourThread, "UInt", targetThread, "Int", false, "Int")
}

ShouldSuppressDuplicateOpen(path) {

    if (!path)
        return true

    pathKey := NormalizePathForCompare(path)
    if (!pathKey)
        pathKey := path

    if (pathKey = HFE_STATE.LastOpenPathKey && A_TickCount - HFE_STATE.LastOpenPathTick < HFE_CFG.OPEN_PATH_DEBOUNCE_MS)
        return true

    HFE_STATE.LastOpenPathKey := pathKey
    HFE_STATE.LastOpenPathTick := A_TickCount
    return false
}

NormalizePathForCompare(path) {
    if (!path)
        return ""

    normalized := Trim(path, " `t`r`n")
    normalized := StripSurroundingQuotes(normalized)
    normalized := StrReplace(normalized, "/", "\")
    normalized := TrimTrailingPathSeparators(normalized)

    return StrLower(normalized)
}

StripSurroundingQuotes(text) {
    quote := Chr(34)
    length := StrLen(text)
    if (length >= 2 && SubStr(text, 1, 1) = quote && SubStr(text, length, 1) = quote)
        return SubStr(text, 2, length - 2)

    return text
}

TrimTrailingPathSeparators(path) {
    while (ShouldTrimTrailingPathSeparator(path))
        path := SubStr(path, 1, StrLen(path) - 1)

    return path
}

ShouldTrimTrailingPathSeparator(path) {
    length := StrLen(path)
    if (length <= 1 || SubStr(path, length, 1) != "\")
        return false

    if (path = "\\")
        return false

    if (RegExMatch(path, "i)^[a-z]:\\$"))
        return false

    if (RegExMatch(path, "i)^\\\\\?\\[a-z]:\\$"))
        return false

    return true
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
    enabledLabel := TrayText("enabled")

    A_TrayMenu.Delete()
    A_TrayMenu.Add(enabledLabel, ToggleEnabled)
    UpdateEnabledTrayCheck()
    A_TrayMenu.Add(TrayText("startup"), ToggleStartWithWindows)
    UpdateStartWithWindowsTrayCheck()
    A_TrayMenu.Add(TrayText("infotips"), ToggleExplorerInfoTips)
    UpdateExplorerInfoTipsTrayCheck()
    A_TrayMenu.Add(TrayText("openCache"), OpenMenuEntryCacheFile)
    A_TrayMenu.Add(TrayText("openIconPathCache"), OpenShortcutIconPathCacheFile)
    A_TrayMenu.Add()
    A_TrayMenu.Add(TrayText("reload"), (*) => Reload())
    A_TrayMenu.Add(TrayText("exit"), (*) => ExitApp())
    A_TrayMenu.Default := enabledLabel
    A_IconTip := "Hover Folder Expander"
}

ToggleEnabled(*) {

    HFE_STATE.Enabled := !HFE_STATE.Enabled
    HFE_STATE.LastCandidateKey := ""
    HFE_STATE.HoverStartedAt := 0
    HFE_STATE.LastShownKey := ""
    ClearWatcherState()

    UpdateEnabledTrayCheck()
}

UpdateEnabledTrayCheck() {

    if (HFE_STATE.Enabled)
        A_TrayMenu.Check(TrayText("enabled"))
    else
        A_TrayMenu.Uncheck(TrayText("enabled"))
}

TrayText(key) {
    chinese := IsChineseSystemLanguage()

    switch key {
        case "enabled":
            return chinese ? "启用" : "Enabled"
        case "startup":
            return chinese ? "开机自启" : "Start with Windows"
        case "infotips":
            return chinese ? "资源管理器提示" : "Explorer InfoTips"
        case "openCache":
            return chinese ? "打开菜单缓存文件" : "Open menu cache file"
        case "openIconPathCache":
            return chinese ? "打开图标路径缓存" : "Open icon path cache"
        case "reload":
            return chinese ? "重新加载" : "Reload"
        case "exit":
            return chinese ? "退出" : "Exit"
    }

    return key
}

MenuText(key, params*) {
    chinese := IsChineseSystemLanguage()

    switch key {
        case "openFolder":
            return chinese ? "打开此文件夹" : "Open this folder"
        case "readError":
            return chinese ? "无法读取此文件夹" : "Unable to read this folder"
        case "page":
            return chinese ? "第 " params[1] " / " params[2] " 页" : "Page " params[1] " / " params[2]
        case "nextPage":
            return chinese ? "下一页(&N)" : "&Next page"
        case "empty":
            return chinese ? "空" : "Empty"
        case "loading":
            return chinese ? "正在加载..." : "Loading..."
    }

    return key
}

IsChineseSystemLanguage() {
    static cached := ""
    if (cached = "")
        cached := RegExMatch(A_Language, "i)^(0004|0404|0804|0C04|1004|1404)$") ? "Y" : "N"
    return cached = "Y"
}

OpenMenuEntryCacheFile(*) {

    EnsureMenuEntryDiskCacheLoaded()
    HFE_CACHE.MenuEntryDiskCacheDirty := true
    FlushMenuEntryDiskCache()
    cacheFile := EnsureMenuEntryDiskCacheFile()
    if (cacheFile)
        OpenPath(cacheFile)
}

EnsureMenuEntryDiskCacheFile() {

    cacheDir := GetMenuEntryDiskCacheDir()
    cacheFile := GetMenuEntryDiskCachePath()
    try DirCreate cacheDir

    if (!FileExist(cacheFile)) {
        try FileAppend HFE_CFG.MENU_ENTRY_DISK_CACHE_VERSION "`n", cacheFile, "UTF-8-RAW"
    }

    return cacheFile
}

OpenShortcutIconPathCacheFile(*) {
    FlushShortcutIconPathDiskCache()
    cacheFile := EnsureShortcutIconPathCacheFile()
    if (cacheFile)
        OpenPath(cacheFile)
}

EnsureShortcutIconPathCacheFile() {

    cacheDir := GetMenuEntryDiskCacheDir()
    cacheFile := GetShortcutIconPathDiskCachePath()
    try DirCreate cacheDir

    if (!FileExist(cacheFile)) {
        try FileAppend HFE_CFG.SHORTCUT_ICON_PATH_CACHE_VERSION "`n", cacheFile, "UTF-8-RAW"
    }

    return cacheFile
}

ToggleStartWithWindows(*) {
    enabled := !StartWithWindowsEnabled()
    if (SetStartWithWindows(enabled))
        UpdateStartWithWindowsTrayCheck()
}

StartWithWindowsEnabled() {
    linkPath := GetStartupShortcutPath()
    if (!FileExist(linkPath))
        return false

    try {
        shortcut := ComObject("WScript.Shell").CreateShortcut(linkPath)
        targetPath := NormalizePathForCompare(shortcut.TargetPath)
        scriptPath := NormalizePathForCompare(A_ScriptFullPath)
        ahkPath := NormalizePathForCompare(A_AhkPath)
        args := NormalizePathForCompare(shortcut.Arguments)

        return targetPath = scriptPath || (targetPath = ahkPath && InStr(args, scriptPath))
    } catch {
        return false
    }
}

SetStartWithWindows(enabled) {
    linkPath := GetStartupShortcutPath()

    if (!enabled) {
        if (FileExist(linkPath))
            try FileDelete linkPath
        return !FileExist(linkPath)
    }

    return CreateStartupShortcut(linkPath)
}

CreateStartupShortcut(linkPath) {
    try {
        shortcut := ComObject("WScript.Shell").CreateShortcut(linkPath)
        if (A_IsCompiled) {
            shortcut.TargetPath := A_ScriptFullPath
            shortcut.Arguments := ""
            shortcut.IconLocation := A_ScriptFullPath ",0"
        } else {
            shortcut.TargetPath := A_AhkPath
            shortcut.Arguments := QuoteCommandArg(A_ScriptFullPath)
            shortcut.IconLocation := A_AhkPath ",0"
        }
        shortcut.WorkingDirectory := A_ScriptDir
        shortcut.Description := "Hover Folder Expander"
        shortcut.Save()
        return true
    } catch {
        return false
    }
}

GetStartupShortcutPath() {

    return A_Startup "\" HFE_CFG.STARTUP_SHORTCUT_NAME
}

UpdateStartWithWindowsTrayCheck() {
    if (StartWithWindowsEnabled())
        A_TrayMenu.Check(TrayText("startup"))
    else
        A_TrayMenu.Uncheck(TrayText("startup"))
}

ToggleExplorerInfoTips(*) {
    enabled := !ExplorerInfoTipsEnabled()
    SetExplorerInfoTips(enabled)
    UpdateExplorerInfoTipsTrayCheck()
    RestartExplorer()
}

ExplorerInfoTipsEnabled() {

    try return RegRead(HFE_CFG.EXPLORER_ADVANCED_REG, "ShowInfoTip", 1) != 0
    return true
}

SetExplorerInfoTips(enabled) {

    try RegWrite enabled ? 1 : 0, "REG_DWORD", HFE_CFG.EXPLORER_ADVANCED_REG, "ShowInfoTip"
}

UpdateExplorerInfoTipsTrayCheck() {
    if (ExplorerInfoTipsEnabled())
        A_TrayMenu.Check(TrayText("infotips"))
    else
        A_TrayMenu.Uncheck(TrayText("infotips"))
}

RestartExplorer() {
    try ProcessClose "explorer.exe"
    Sleep HFE_CFG.EXPLORER_RESTART_DELAY_MS
    try Run "explorer.exe"
}
