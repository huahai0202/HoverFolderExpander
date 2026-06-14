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
global MENU_MOUSE_SUPPRESS_MS := 500 ; 菜单文件夹点击被处理后吞掉鼠标抬起的时间
global MENU_OPEN_CLICK_DEBOUNCE_MS := 300 ; 防止一次点击重复触发打开文件夹
global OPEN_PATH_DEBOUNCE_MS := 700 ; 防止同一路径短时间内被多个回调重复打开
global DESKTOP_HIT_CACHE_MS := 280 ; 鼠标仍在同一桌面图标矩形内时复用命中结果，减少频繁跨进程查询
global DESKTOP_RESOLVE_CACHE_TTL_MS := 3000 ; 桌面图标名解析结果缓存多久，减少重复检查快捷方式和文件夹
global DESKTOP_RESOLVE_CACHE_LIMIT := 256 ; 桌面图标解析缓存上限
global DESKTOP_SCOPE_SIGNATURE_CACHE_MS := 500 ; 桌面目录签名的短缓存，减少轮询期间重复读取目录属性
global WATCHER_CLOSE_REPEAT_MS := 300 ; watcher 重复发送 Esc 的最短间隔
global WATCHER_OUTSIDE_HIT_TEST_THROTTLE_MS := 650 ; watcher 已关闭菜单后延后重做桌面命中检测
global DESKTOP_REMOTE_BUFFER_BYTES := 4096 ; 桌面 ListView 跨进程消息复用的远程缓冲区大小
global DESKTOP_LVITEM_TEXT_CHARS := 520 ; 单个桌面图标文本读取的最大字符数
global PROCESS_VM_OPERATION := 0x0008
global PROCESS_VM_READ := 0x0010
global PROCESS_VM_WRITE := 0x0020
global PROCESS_QUERY_LIMITED_INFORMATION := 0x1000
global MEM_COMMIT_RESERVE := 0x3000
global MEM_RELEASE := 0x8000
global PAGE_READWRITE := 0x04
global SHGFI_ICON := 0x000000100
global SHGFI_SMALLICON := 0x000000001
global SHGFI_USEFILEATTRIBUTES := 0x000000010
global FILE_ATTRIBUTE_DIRECTORY := 0x00000010
global FILE_ATTRIBUTE_NORMAL := 0x00000080
global ICON_PATH_CACHE_LIMIT := 256 ; exe/lnk/ico/url 这类按路径取图标的缓存上限
global MENU_SHORTCUT_ICON_WARMUP_STEP_MS := 10 ; 菜单关闭后快速后台缓存快捷方式/url 真实图标
global MENU_SHORTCUT_ICON_WARMUP_PAUSE_MS := 120 ; 菜单显示时放慢检查，避免打扰菜单交互
global MENU_SHORTCUT_ICON_WARMUP_QUEUE_LIMIT := 512 ; 待缓存快捷方式/url 图标队列上限
global SHORTCUT_ICON_PATH_CACHE_LIMIT := 512 ; 持久记录多少个需要开机后台缓存真实图标的快捷方式/url
global SHORTCUT_ICON_PATH_CACHE_VERSION := "HFE_SHORTCUT_ICON_PATHS_V1" ; 快捷方式图标路径列表版本
global SHORTCUT_ICON_PATH_CACHE_WRITE_DELAY_MS := 1500 ; 图标路径列表落盘延迟
global MENU_ENTRY_CACHE_LIMIT := 96 ; 文件夹菜单内容缓存上限
global MENU_ENTRY_DISK_CACHE_VERSION := "HFE_MENU_CACHE_V2" ; 持久菜单缓存版本，用于开机后第一次构建加速
global MENU_ENTRY_DISK_CACHE_WRITE_DELAY_MS := 1200 ; 菜单缓存落盘的延迟，避免频繁写文件
global STARTUP_MENU_WARMUP_STEP_MS := 80 ; 分段预热桌面文件夹菜单缓存，避免启动时集中卡顿
global STARTUP_MENU_WARMUP_LIMIT := 32 ; 启动后最多预热多少个桌面文件夹/文件夹快捷方式
global STARTUP_MENU_WARMUP_SHORTCUT_SCAN_LIMIT := 96 ; 启动预热最多解析多少个桌面快捷方式
global STARTUP_MENU_ICON_WARMUP_LIMIT := 45 ; 每个预热菜单最多提前取多少个首屏图标
global SHFILEINFO_EXTRA_BYTES := 688 ; SHFILEINFOW 里固定字符数组部分的字节数
global EXPLORER_RESTART_DELAY_MS := 1200 ; 切换 Explorer 设置后等待重启的时间
global SINGLE_INSTANCE_CLOSE_WAIT_MS := 250 ; 启动时等待旧主进程退出的时间
global SINGLE_INSTANCE_RETRY_MS := 100 ; 旧主进程释放互斥量后的重试间隔
global SINGLE_INSTANCE_RETRY_COUNT := 10 ; 等待旧主进程释放互斥量的重试次数
global STARTUP_WARMUP_DELAY_MS := 1000 ; 启动后延迟预热桌面读取和常用 Shell 图标缓存
global STARTUP_ICON_WARMUP_STEP_MS := 75 ; 分段预热图标，降低启动阶段 Shell 图标 API 的瞬时压力
global PERF_ENABLED := IsEnvFlagEnabled("HFE_PROFILE") ; 设置 HFE_PROFILE=1 时启用轻量性能统计
global PERF_FLUSH_DELAY_MS := 2500 ; 性能统计聚合写入间隔，避免频繁写日志
global PERF_SLOW_CALL_MS := 16 ; 超过一帧预算的调用计入 slow
global PERF_LOG_FILE := A_Temp "\HoverFolderExpander.perf.log"
global PATH_SPECIFIC_ICON_EXTS := Map(".exe", true, ".lnk", true, ".ico", true, ".url", true)
global SHORTCUT_ICON_EXTS := Map(".lnk", true, ".url", true)
global MAIN_MUTEX_NAME := "Local\HoverFolderExpander.Main" ; 主进程命名互斥量，替代 WMI 扫描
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
global WatcherNextHitTestTick := 0
global IconHandleCache := Map()
global IconPathCacheKeys := []
global PendingShortcutIconWarmup := []
global PendingShortcutIconWarmupKeys := Map()
global ShortcutIconWarmupScheduled := false
global ShortcutIconPathCache := Map()
global ShortcutIconPathCacheKeys := []
global ShortcutIconPathDiskCacheLoaded := false
global ShortcutIconPathDiskCacheDirty := false
global MenuEntryCache := Map()
global MenuEntryCacheKeys := []
global MenuEntryDiskCacheLoaded := false
global MenuEntryDiskCacheDirty := false
global DesktopResolveCache := Map()
global DesktopResolveCacheKeys := []
global DesktopRemoteListHwnd := 0
global DesktopRemotePid := 0
global DesktopRemoteProcessHandle := 0
global DesktopRemotePtr := 0
global DesktopRemoteSize := 0
global LazyMenuByHandle := Map()
global MenuPreviewByKey := Map()
global MenuOpenOnClickByKey := Map()
global MenuMouseHookHandle := 0
global MenuMouseHookCallback := 0
global MenuMouseSuppressClickUntil := 0
global PendingMenuOpenClickPath := ""
global PendingMenuOpenClickTick := 0
global LastOpenPathKey := ""
global LastOpenPathTick := 0
global MainMutexHandle := 0
global QuickLookExePath := ""
global PerfStats := Map()
global PerfFlushScheduled := false
global STARTUP_SHORTCUT_NAME := "Hover Folder Expander.lnk"
global EXPLORER_ADVANCED_REG := "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"

if (IsValidateMode())
    ExitApp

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

IsValidateMode() {
    return A_Args.Length >= 1 && A_Args[1] = "--validate"
}

IsEnvFlagEnabled(name) {
    value := StrLower(Trim(EnvGet(name)))
    return value != "" && value != "0" && value != "false" && value != "off" && value != "no"
}

ProfileStart() {
    global PERF_ENABLED
    return PERF_ENABLED ? A_TickCount : 0
}

ProfileReturn(metric, startTick, result, detail := "") {
    ProfileEnd(metric, startTick, detail)
    return result
}

ProfileEnd(metric, startTick, detail := "") {
    global PERF_ENABLED

    if (!PERF_ENABLED || !startTick)
        return

    ProfileRecord(metric, A_TickCount - startTick, detail)
}

ProfileRecord(metric, elapsedMs, detail := "") {
    global PerfStats, PerfFlushScheduled, PERF_FLUSH_DELAY_MS, PERF_SLOW_CALL_MS

    if (!PerfStats.Has(metric))
        PerfStats[metric] := { Count: 0, Total: 0, Max: 0, Slow: 0, MaxDetail: "" }

    stat := PerfStats[metric]
    stat.Count += 1
    stat.Total += elapsedMs
    if (elapsedMs > stat.Max) {
        stat.Max := elapsedMs
        stat.MaxDetail := detail
    }
    if (elapsedMs >= PERF_SLOW_CALL_MS)
        stat.Slow += 1
    PerfStats[metric] := stat

    if (!PerfFlushScheduled) {
        PerfFlushScheduled := true
        SetTimer FlushPerformanceProfile, -PERF_FLUSH_DELAY_MS
    }
}

FlushPerformanceProfile(*) {
    global PERF_ENABLED, PERF_LOG_FILE, PerfStats, PerfFlushScheduled

    PerfFlushScheduled := false
    if (!PERF_ENABLED || PerfStats.Count = 0)
        return

    text := FormatTime(, "yyyy-MM-dd HH:mm:ss") "`n"
    for metric, stat in PerfStats {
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
    PerfStats := Map()

    try FileAppend text, PERF_LOG_FILE, "UTF-8"
}

StartMain() {
    global POLL_MS, STARTUP_WARMUP_DELAY_MS

    EnsureSingleMainInstance()
    ClearWatcherState()
    OnMessage(0x0117, HandleInitMenuPopup)
    OnMessage(0x011F, HandleMenuSelect)
    OnMessage(0x0120, HandleMenuChar)
    OnExit CleanupMain
    SetupTray()
    SetupPointerActionHooks()
    LaunchWatcher()
    SetTimer WarmStartupCaches, -STARTUP_WARMUP_DELAY_MS
    SetTimer WatchMouse, POLL_MS
}

StartWatcherMode() {
    global POLL_MS, WatcherMainPid, WatcherStateFile, STATE_FILE

    A_IconHidden := true
    WatcherMainPid := A_Args.Length >= 2 ? Integer(A_Args[2]) : 0
    WatcherStateFile := A_Args.Length >= 3 ? A_Args[3] : STATE_FILE
    OnExit CleanupWatcher
    SetupWatcherPointerActionHooks()
    SetTimer WatchNativeMenuTarget, POLL_MS
}

WarmStartupCaches(*) {
    try WarmDesktopListViewCache()
    try EnsureMenuEntryDiskCacheLoaded()
    try QueueCachedShortcutIconWarmups()
    try WarmNextShellIconCacheEntry(true)
    try WarmNextDesktopMenuCacheEntry(true)
}

WarmDesktopListViewCache() {
    global DESKTOP_REMOTE_BUFFER_BYTES

    listHwnd := GetDesktopListViewHwnd()
    if (!listHwnd)
        return false

    return GetDesktopListViewRemoteContext(listHwnd, DESKTOP_REMOTE_BUFFER_BYTES) ? true : false
}

WarmNextShellIconCacheEntry(reset := false) {
    global STARTUP_ICON_WARMUP_STEP_MS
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
        SetTimer WarmNextShellIconCacheEntry, -STARTUP_ICON_WARMUP_STEP_MS
}

WarmNextDesktopMenuCacheEntry(reset := false) {
    global STARTUP_MENU_WARMUP_STEP_MS, MenuShowing
    static warmupPaths := false
    static nextIndex := 1

    if (reset || !warmupPaths) {
        warmupPaths := GetDesktopMenuWarmupPaths()
        nextIndex := 1
    }

    if (MenuShowing) {
        SetTimer WarmNextDesktopMenuCacheEntry, -STARTUP_MENU_WARMUP_STEP_MS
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
        ; Startup warmup is opportunistic; ignore folders that disappear or fail to enumerate.
    }

    if (nextIndex <= warmupPaths.Length)
        SetTimer WarmNextDesktopMenuCacheEntry, -STARTUP_MENU_WARMUP_STEP_MS
}

GetDesktopMenuWarmupPaths() {
    global STARTUP_MENU_WARMUP_LIMIT, STARTUP_MENU_WARMUP_SHORTCUT_SCAN_LIMIT

    paths := []
    seen := Map()
    scannedShortcuts := 0
    for desktopDir in GetDesktopDirs() {
        try {
            Loop Files desktopDir "\*", "D" {
                if (HasHiddenOrSystemAttrib(A_LoopFileAttrib))
                    continue
                AddUniqueMenuWarmupPath(paths, seen, A_LoopFileFullPath)
                if (paths.Length >= STARTUP_MENU_WARMUP_LIMIT)
                    return paths
            }
        } catch {
            ; Desktop warmup is best-effort; inaccessible desktop folders can be skipped.
        }

        try {
            Loop Files desktopDir "\*.lnk", "F" {
                scannedShortcuts += 1
                if (scannedShortcuts > STARTUP_MENU_WARMUP_SHORTCUT_SCAN_LIMIT)
                    return paths
                if (HasHiddenOrSystemAttrib(A_LoopFileAttrib))
                    continue
                targetPath := GetShortcutTarget(A_LoopFileFullPath)
                if (targetPath && DirExist(targetPath) && !IsHiddenOrSystem(targetPath))
                    AddUniqueMenuWarmupPath(paths, seen, targetPath)
                if (paths.Length >= STARTUP_MENU_WARMUP_LIMIT)
                    return paths
            }
        } catch {
            ; Shortcut warmup is best-effort; broken or inaccessible shortcuts can be skipped.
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
    global STARTUP_MENU_ICON_WARMUP_LIMIT, MenuShowing

    if (!entries || entries.ReadError)
        return

    warmed := 0
    for entry in entries.Folders {
        if (MenuShowing)
            return
        try GetShellIconHandle(entry.Path, true)
        warmed += 1
        if (warmed >= STARTUP_MENU_ICON_WARMUP_LIMIT)
            return
    }

    for entry in entries.Files {
        if (MenuShowing)
            return
        ext := GetFileExtensionWithDot(entry.Path)
        if (IsShortcutIconExt(ext))
            QueueShortcutIconWarmup(entry.Path)
        else
            try GetShellIconHandle(entry.Path, false)
        warmed += 1
        if (warmed >= STARTUP_MENU_ICON_WARMUP_LIMIT)
            return
    }
}

EnsureSingleMainInstance() {
    global PID_FILE

    currentPid := GetOwnPid()
    if (AcquireMainMutex()) {
        ClosePreviousPidFileMainInstance(currentPid)
        WriteMainPid(currentPid)
        return
    }

    oldPid := 0
    try oldPid := Integer(Trim(FileRead(PID_FILE)))
    if (oldPid && oldPid != currentPid && ProcessExist(oldPid)) {
        try ProcessClose oldPid
        Sleep SINGLE_INSTANCE_CLOSE_WAIT_MS
    }

    Loop SINGLE_INSTANCE_RETRY_COUNT {
        if (AcquireMainMutex()) {
            WriteMainPid(currentPid)
            return
        }
        Sleep SINGLE_INSTANCE_RETRY_MS
    }

    ExitApp
}

ClosePreviousPidFileMainInstance(currentPid) {
    global PID_FILE

    oldPid := 0
    try oldPid := Integer(Trim(FileRead(PID_FILE)))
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
    Sleep SINGLE_INSTANCE_CLOSE_WAIT_MS
}

IsAutoHotkeyProcessName(procName) {
    lowered := StrLower(procName)
    return lowered = "autohotkey.exe"
        || lowered = "autohotkey64.exe"
        || lowered = "autohotkey32.exe"
}

AcquireMainMutex() {
    global MainMutexHandle

    mutexHandle := DllCall("CreateMutexW", "Ptr", 0, "Int", true, "Str", MAIN_MUTEX_NAME, "Ptr")
    if (!mutexHandle)
        ExitApp

    if (A_LastError = 183) {
        DllCall("CloseHandle", "Ptr", mutexHandle, "Int")
        return false
    }

    MainMutexHandle := mutexHandle
    return true
}

WriteMainPid(currentPid) {
    global PID_FILE

    try FileDelete PID_FILE
    FileAppend currentPid, PID_FILE, "UTF-8-RAW"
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
    global PID_FILE, MainMutexHandle

    FlushMenuEntryDiskCache()
    FlushShortcutIconPathDiskCache()
    ClearWatcherState()
    CleanupMenuMouseHook()
    CleanupDesktopListViewRemoteBuffer()
    DestroyIconHandleCache()
    FlushPerformanceProfile()
    try FileDelete PID_FILE
    if (MainMutexHandle) {
        try DllCall("ReleaseMutex", "Ptr", MainMutexHandle, "Int")
        try DllCall("CloseHandle", "Ptr", MainMutexHandle, "Int")
        MainMutexHandle := 0
    }
}

CleanupWatcher(*) {
    CleanupDesktopListViewRemoteBuffer()
    FlushPerformanceProfile()
}

WatchNativeMenuTarget() {
    global WatcherMainPid, WatcherLastClosePath, WatcherLastCloseTick, WatcherNextHitTestTick

    if (WatcherMainPid && !ProcessExist(WatcherMainPid))
        ExitApp

    state := ReadWatcherState()
    if (!state) {
        WatcherLastClosePath := ""
        WatcherLastCloseTick := 0
        WatcherNextHitTestTick := 0
        return
    }
    rootPath := state.Path

    if (MouseOverNativeMenu()) {
        WatcherLastClosePath := ""
        WatcherLastCloseTick := 0
        WatcherNextHitTestTick := 0
        return
    }

    if (state.Rect && MouseInsideRect(state.Rect, 8)) {
        WatcherLastClosePath := ""
        WatcherLastCloseTick := 0
        WatcherNextHitTestTick := 0
        return
    }

    if (WatcherNextHitTestTick && A_TickCount < WatcherNextHitTestTick)
        return

    candidate := GetDesktopFolderUnderMouse()
    if (candidate && candidate.Path = rootPath) {
        WatcherLastClosePath := ""
        WatcherLastCloseTick := 0
        WatcherNextHitTestTick := 0
        return
    }

    closeKey := candidate ? candidate.Path : "__outside__"
    if (closeKey != WatcherLastClosePath || A_TickCount - WatcherLastCloseTick > WATCHER_CLOSE_REPEAT_MS) {
        WatcherLastClosePath := closeKey
        WatcherLastCloseTick := A_TickCount
        WatcherNextHitTestTick := A_TickCount + WATCHER_OUTSIDE_HIT_TEST_THROTTLE_MS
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
            MenuMouseSuppressClickUntil := A_TickCount + MENU_MOUSE_SUPPRESS_MS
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

    if (path = PendingMenuOpenClickPath && A_TickCount - PendingMenuOpenClickTick < MENU_OPEN_CLICK_DEBOUNCE_MS) {
        DismissActiveMenu()
        return true
    }

    PendingMenuOpenClickPath := path
    PendingMenuOpenClickTick := A_TickCount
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

ResetMenuSelectionState() {
    global CurrentPreviewPath, CurrentMenuHandle, CurrentMenuPosition

    CurrentPreviewPath := ""
    CurrentMenuHandle := 0
    CurrentMenuPosition := -1
}

GetDesktopFolderUnderMouse() {
    global DESKTOP_HIT_CACHE_MS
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
        && A_TickCount - lastTick <= DESKTOP_HIT_CACHE_MS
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
    
    ; 去除首尾空格后检查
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
    textBytes := DESKTOP_LVITEM_TEXT_CHARS * 2
    requiredSize := lvItemSize + textBytes
    ctx := GetDesktopListViewRemoteContext(listHwnd, requiredSize)
    if (!ctx)
        return ""

    request := Buffer(requiredSize, 0)
    NumPut("UInt", LVIF_TEXT, request, 0)
    NumPut("Int", itemIndex, request, 4)
    NumPut("Int", 0, request, 8)
    NumPut("Ptr", ctx.RemotePtr + lvItemSize, request, GetLvItemTextPtrOffset())
    NumPut("Int", DESKTOP_LVITEM_TEXT_CHARS, request, GetLvItemTextMaxOffset())

    bytesDone := 0
    if (!DllCall("WriteProcessMemory", "Ptr", ctx.Process, "Ptr", ctx.RemotePtr, "Ptr", request.Ptr, "UPtr", request.Size, "UPtr*", &bytesDone))
        return ""

    charCount := DllCall("SendMessageW", "Ptr", listHwnd, "UInt", LVM_GETITEMTEXTW, "Ptr", itemIndex, "Ptr", ctx.RemotePtr, "Ptr")
    if (charCount <= 0)
        return ""

    textBuffer := Buffer(textBytes, 0)
    if (!DllCall("ReadProcessMemory", "Ptr", ctx.Process, "Ptr", ctx.RemotePtr + lvItemSize, "Ptr", textBuffer.Ptr, "UPtr", textBuffer.Size, "UPtr*", &bytesDone))
        return ""

    return StrGet(textBuffer.Ptr, DESKTOP_LVITEM_TEXT_CHARS, "UTF-16")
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
    global DesktopRemoteListHwnd, DesktopRemotePid, DesktopRemoteProcessHandle, DesktopRemotePtr, DesktopRemoteSize

    pid := 0
    DllCall("GetWindowThreadProcessId", "Ptr", listHwnd, "UInt*", &pid)
    if (!pid)
        return false

    if (DesktopRemoteListHwnd = listHwnd
        && DesktopRemotePid = pid
        && DesktopRemoteProcessHandle
        && DesktopRemotePtr
        && DesktopRemoteSize >= requiredSize) {
        return { Process: DesktopRemoteProcessHandle, RemotePtr: DesktopRemotePtr, Size: DesktopRemoteSize }
    }

    CleanupDesktopListViewRemoteBuffer()

    desiredAccess := PROCESS_VM_OPERATION | PROCESS_VM_READ | PROCESS_VM_WRITE | PROCESS_QUERY_LIMITED_INFORMATION
    processHandle := DllCall("OpenProcess", "UInt", desiredAccess, "Int", false, "UInt", pid, "Ptr")
    if (!processHandle)
        return false

    remoteSize := Max(requiredSize, DESKTOP_REMOTE_BUFFER_BYTES)
    remotePtr := DllCall("VirtualAllocEx", "Ptr", processHandle, "Ptr", 0, "UPtr", remoteSize, "UInt", MEM_COMMIT_RESERVE, "UInt", PAGE_READWRITE, "Ptr")
    if (!remotePtr) {
        DllCall("CloseHandle", "Ptr", processHandle, "Int")
        return false
    }

    DesktopRemoteListHwnd := listHwnd
    DesktopRemotePid := pid
    DesktopRemoteProcessHandle := processHandle
    DesktopRemotePtr := remotePtr
    DesktopRemoteSize := remoteSize
    return { Process: DesktopRemoteProcessHandle, RemotePtr: DesktopRemotePtr, Size: DesktopRemoteSize }
}

CleanupDesktopListViewRemoteBuffer(*) {
    global DesktopRemoteListHwnd, DesktopRemotePid, DesktopRemoteProcessHandle, DesktopRemotePtr, DesktopRemoteSize

    if (DesktopRemotePtr && DesktopRemoteProcessHandle)
        try DllCall("VirtualFreeEx", "Ptr", DesktopRemoteProcessHandle, "Ptr", DesktopRemotePtr, "UPtr", 0, "UInt", MEM_RELEASE, "Int")
    if (DesktopRemoteProcessHandle)
        try DllCall("CloseHandle", "Ptr", DesktopRemoteProcessHandle, "Int")

    DesktopRemoteListHwnd := 0
    DesktopRemotePid := 0
    DesktopRemoteProcessHandle := 0
    DesktopRemotePtr := 0
    DesktopRemoteSize := 0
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
    global DESKTOP_SCOPE_SIGNATURE_CACHE_MS
    static cachedSignature := ""
    static cachedTick := 0
    static cachedDesktop := ""
    static cachedCommon := ""

    if (cachedTick
        && A_TickCount - cachedTick <= DESKTOP_SCOPE_SIGNATURE_CACHE_MS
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
    global DESKTOP_RESOLVE_CACHE_TTL_MS, DesktopResolveCache

    result := false
    if (!cacheKey || !DesktopResolveCache.Has(cacheKey))
        return false

    cached := DesktopResolveCache[cacheKey]
    if (A_TickCount - cached.Tick > DESKTOP_RESOLVE_CACHE_TTL_MS)
        return false

    cached.Tick := A_TickCount
    result := CloneDesktopResolveResult(cached.Result)
    return true
}

RememberDesktopResolveCache(cacheKey, result) {
    global DESKTOP_RESOLVE_CACHE_LIMIT, DesktopResolveCache, DesktopResolveCacheKeys

    if (!cacheKey)
        return

    if (!DesktopResolveCache.Has(cacheKey))
        DesktopResolveCacheKeys.Push(cacheKey)

    DesktopResolveCache[cacheKey] := { Tick: A_TickCount, Result: CloneDesktopResolveResult(result) }
    TrimDesktopResolveCache()
}

CloneDesktopResolveResult(result) {
    if (!result)
        return false

    return { Path: result.Path, Source: result.Source }
}

TrimDesktopResolveCache() {
    global DESKTOP_RESOLVE_CACHE_LIMIT, DesktopResolveCache, DesktopResolveCacheKeys

    TrimCacheToLimit(DesktopResolveCacheKeys, DesktopResolveCache, DESKTOP_RESOLVE_CACHE_LIMIT)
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
    global MenuShowing, ActiveMenus, LazyMenuByHandle, MenuPreviewByKey, MenuOpenOnClickByKey

    if (MenuShowing || !folderPath || !DirExist(folderPath))
        return

    profileTick := ProfileStart()
    visibleTick := 0
    MenuShowing := true
    ResetMenuSelectionState()
    ActiveMenus := []
    LazyMenuByHandle := Map()
    MenuPreviewByKey := Map()
    MenuOpenOnClickByKey := Map()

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
        ; Explorer/menu state may change while building; finally performs all cleanup.
    } finally {
        CleanupMenuMouseHook()
        ActiveMenus := []
        LazyMenuByHandle := Map()
        MenuPreviewByKey := Map()
        MenuOpenOnClickByKey := Map()
        ResetMenuSelectionState()
        TrimPathIconCache()
        MenuShowing := false
        ClearWatcherState()
        if (profileTick)
            ProfileEnd("menu.create", profileTick, folderPath)
        if (visibleTick)
            ProfileEnd("menu.visible", visibleTick, folderPath)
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

    loadingLabel := MenuText("loading")
    folderMenu.Add(loadingLabel, NoOpCallback)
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
    totalPages := Max(1, Ceil(totalItems / MAX_ITEMS_PER_MENU))
    page := Min(Max(page, 1), totalPages)
    pageStart := (page - 1) * MAX_ITEMS_PER_MENU + 1
    pageEnd := Min(totalItems, pageStart + MAX_ITEMS_PER_MENU - 1)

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
            if (depth < MAX_DEPTH) {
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
    global MenuEntryCache

    profileTick := ProfileStart()
    EnsureMenuEntryDiskCacheLoaded()
    cacheKey := GetMenuEntryCacheKey(folderPath)
    baseSignature := GetFileSignature(folderPath)
    scanned := ReadMenuEntriesWithSignature(folderPath)
    signature := BuildMenuEntrySignature(baseSignature, scanned.ContentSignature)
    if (signature && MenuEntryCache.Has(cacheKey)) {
        cached := MenuEntryCache[cacheKey]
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

ReadMenuEntries(folderPath) {
    profileTick := ProfileStart()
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
    return ProfileReturn("menu.read", profileTick, { Folders: folders, Files: files, ReadError: readError }, readError ? "read_error" : "")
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
    global MenuEntryCache, MenuEntryCacheKeys

    if (!cacheKey)
        return

    if (!MenuEntryCache.Has(cacheKey))
        MenuEntryCacheKeys.Push(cacheKey)

    MenuEntryCache[cacheKey] := { Signature: signature, Entries: entries }
    TrimMenuEntryCache()
}

TrimMenuEntryCache() {
    global MENU_ENTRY_CACHE_LIMIT, MenuEntryCache, MenuEntryCacheKeys

    TrimCacheToLimit(MenuEntryCacheKeys, MenuEntryCache, MENU_ENTRY_CACHE_LIMIT)
}

EnsureMenuEntryDiskCacheLoaded() {
    global MenuEntryDiskCacheLoaded

    if (MenuEntryDiskCacheLoaded)
        return

    MenuEntryDiskCacheLoaded := true
    LoadMenuEntryDiskCache()
}

LoadMenuEntryDiskCache() {
    global MENU_ENTRY_DISK_CACHE_VERSION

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
            if (line != MENU_ENTRY_DISK_CACHE_VERSION)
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
    global MenuEntryDiskCacheDirty, MENU_ENTRY_DISK_CACHE_WRITE_DELAY_MS

    MenuEntryDiskCacheDirty := true
    SetTimer FlushMenuEntryDiskCache, -MENU_ENTRY_DISK_CACHE_WRITE_DELAY_MS
}

FlushMenuEntryDiskCache(*) {
    global MenuEntryDiskCacheDirty, MenuEntryCache, MenuEntryCacheKeys, MENU_ENTRY_DISK_CACHE_VERSION

    if (!MenuEntryDiskCacheDirty)
        return

    cacheDir := GetMenuEntryDiskCacheDir()
    cacheFile := GetMenuEntryDiskCachePath()
    try DirCreate cacheDir

    cacheText := MENU_ENTRY_DISK_CACHE_VERSION "`n"
    for cacheKey in MenuEntryCacheKeys {
        if (!MenuEntryCache.Has(cacheKey))
            continue

        cached := MenuEntryCache[cacheKey]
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
        MenuEntryDiskCacheDirty := false
}

WriteAtomicCacheFile(cacheFile, content, encoding := "UTF-8-RAW") {
    tempFile := cacheFile "." GetOwnPid() ".tmp"
    try FileDelete tempFile

    try {
        FileAppend content, tempFile, encoding
        FileMove tempFile, cacheFile, 1
        return true
    } catch {
        ; Atomic write failed; remove the partial temp file and keep the dirty flag set.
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
    global MENU_ICON_SIZE

    hIcon := GetMenuShellIconHandle(itemPath, isFolder)
    if (!hIcon)
        return

    try {
        folderMenu.SetIcon(itemName, "HICON:*" hIcon, , MENU_ICON_SIZE)
    } catch {
        ; Icons are cosmetic; keep the menu item usable when SetIcon fails.
    }
}

GetMenuShellIconHandle(itemPath, isFolder) {
    global IconHandleCache

    profileTick := ProfileStart()
    if (isFolder)
        return ProfileReturn("icon.menu", profileTick, GetShellIconHandle(itemPath, isFolder), "folder")

    ext := GetFileExtensionWithDot(itemPath)
    if (!IsShortcutIconExt(ext))
        return ProfileReturn("icon.menu", profileTick, GetShellIconHandle(itemPath, isFolder), ext ? ext : "file")

    cacheKey := GetPathShellIconCacheKey(itemPath)
    if (IconHandleCache.Has(cacheKey))
        return ProfileReturn("icon.menu", profileTick, IconHandleCache[cacheKey], "shortcut_hit")

    QueueShortcutIconWarmup(itemPath)
    return ProfileReturn("icon.menu", profileTick, GetGenericShellIconHandle(ext), "shortcut_generic")
}

GetShellIconHandle(itemPath, isFolder) {
    global IconHandleCache, SHGFI_ICON, SHGFI_SMALLICON, SHGFI_USEFILEATTRIBUTES
    global FILE_ATTRIBUTE_DIRECTORY, FILE_ATTRIBUTE_NORMAL

    profileTick := ProfileStart()
    cacheKey := GetShellIconCacheKey(itemPath, isFolder)
    if (IconHandleCache.Has(cacheKey))
        return ProfileReturn("icon.shell", profileTick, IconHandleCache[cacheKey], "hit")

    flags := SHGFI_ICON | SHGFI_SMALLICON
    if (isFolder) {
        hIcon := TryGetShellIconHandle("Folder", FILE_ATTRIBUTE_DIRECTORY, flags | SHGFI_USEFILEATTRIBUTES)
        return ProfileReturn("icon.shell", profileTick, RememberShellIconHandle(cacheKey, hIcon), "folder")
    }

    ext := GetFileExtensionWithDot(itemPath)
    if (ShouldUsePathSpecificIcon(ext)) {
        hIcon := TryGetShellIconHandle(itemPath, 0, flags)
        return ProfileReturn("icon.shell", profileTick, RememberShellIconHandle(cacheKey, hIcon), "path:" ext)
    }

    if (ext) {
        hIcon := TryGetShellIconHandle(ext, FILE_ATTRIBUTE_NORMAL, flags | SHGFI_USEFILEATTRIBUTES)
        return ProfileReturn("icon.shell", profileTick, RememberShellIconHandle(cacheKey, hIcon), "ext:" ext)
    }

    return ProfileReturn("icon.shell", profileTick, 0, "none")
}

GetGenericShellIconHandle(ext) {
    global IconHandleCache, SHGFI_ICON, SHGFI_SMALLICON, SHGFI_USEFILEATTRIBUTES, FILE_ATTRIBUTE_NORMAL

    profileTick := ProfileStart()
    ext := StrLower(ext)
    if (!ext)
        return ProfileReturn("icon.generic", profileTick, 0, "none")

    cacheKey := "ext:" ext
    if (IconHandleCache.Has(cacheKey))
        return ProfileReturn("icon.generic", profileTick, IconHandleCache[cacheKey], "hit")

    flags := SHGFI_ICON | SHGFI_SMALLICON | SHGFI_USEFILEATTRIBUTES
    hIcon := TryGetShellIconHandle(ext, FILE_ATTRIBUTE_NORMAL, flags)
    return ProfileReturn("icon.generic", profileTick, RememberShellIconHandle(cacheKey, hIcon), ext)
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
    global PATH_SPECIFIC_ICON_EXTS
    return PATH_SPECIFIC_ICON_EXTS.Has(StrLower(ext))
}

IsShortcutIconExt(ext) {
    global SHORTCUT_ICON_EXTS
    return SHORTCUT_ICON_EXTS.Has(StrLower(ext))
}

GetPathShellIconCacheKey(itemPath) {
    return "path:" StrLower(itemPath)
}

QueueShortcutIconWarmup(itemPath, rememberPath := true) {
    global IconHandleCache, PendingShortcutIconWarmup, PendingShortcutIconWarmupKeys, ShortcutIconWarmupScheduled
    global MENU_SHORTCUT_ICON_WARMUP_STEP_MS, MENU_SHORTCUT_ICON_WARMUP_QUEUE_LIMIT

    cacheKey := GetPathShellIconCacheKey(itemPath)
    if (rememberPath)
        RememberShortcutIconPath(itemPath)

    if (!cacheKey || IconHandleCache.Has(cacheKey) || PendingShortcutIconWarmupKeys.Has(cacheKey))
        return

    while (PendingShortcutIconWarmup.Length >= MENU_SHORTCUT_ICON_WARMUP_QUEUE_LIMIT) {
        dropped := PendingShortcutIconWarmup.RemoveAt(1)
        if (PendingShortcutIconWarmupKeys.Has(dropped.Key))
            PendingShortcutIconWarmupKeys.Delete(dropped.Key)
    }

    PendingShortcutIconWarmup.Push({ Key: cacheKey, Path: itemPath })
    PendingShortcutIconWarmupKeys[cacheKey] := true

    if (!ShortcutIconWarmupScheduled) {
        ShortcutIconWarmupScheduled := true
        SetTimer WarmNextShortcutIconCacheEntry, -MENU_SHORTCUT_ICON_WARMUP_STEP_MS
    }
}

WarmNextShortcutIconCacheEntry(*) {
    global PendingShortcutIconWarmup, PendingShortcutIconWarmupKeys, ShortcutIconWarmupScheduled
    global MENU_SHORTCUT_ICON_WARMUP_STEP_MS, MENU_SHORTCUT_ICON_WARMUP_PAUSE_MS, MenuShowing

    if (MenuShowing) {
        SetTimer WarmNextShortcutIconCacheEntry, -MENU_SHORTCUT_ICON_WARMUP_PAUSE_MS
        return
    }

    if (!PendingShortcutIconWarmup.Length) {
        ShortcutIconWarmupScheduled := false
        return
    }

    item := PendingShortcutIconWarmup.RemoveAt(1)
    if (PendingShortcutIconWarmupKeys.Has(item.Key))
        PendingShortcutIconWarmupKeys.Delete(item.Key)

    try GetShellIconHandle(item.Path, false)

    if (PendingShortcutIconWarmup.Length) {
        SetTimer WarmNextShortcutIconCacheEntry, -MENU_SHORTCUT_ICON_WARMUP_STEP_MS
    } else {
        ShortcutIconWarmupScheduled := false
    }
}

QueueCachedShortcutIconWarmups() {
    global ShortcutIconPathCache, ShortcutIconPathCacheKeys

    EnsureShortcutIconPathDiskCacheLoaded()

    for cacheKey in ShortcutIconPathCacheKeys {
        if (!ShortcutIconPathCache.Has(cacheKey))
            continue

        path := ShortcutIconPathCache[cacheKey].Path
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
    global ShortcutIconPathCache, ShortcutIconPathCacheKeys

    cacheKey := GetShortcutIconPathCacheKey(path)
    if (!cacheKey)
        return false

    changed := false
    if (!ShortcutIconPathCache.Has(cacheKey)) {
        ShortcutIconPathCacheKeys.Push(cacheKey)
        changed := true
    } else if (ShortcutIconPathCache[cacheKey].Path != path) {
        changed := true
    }

    ShortcutIconPathCache[cacheKey] := { Path: path }
    TrimShortcutIconPathCache()
    return changed
}

TrimShortcutIconPathCache() {
    global SHORTCUT_ICON_PATH_CACHE_LIMIT, ShortcutIconPathCache, ShortcutIconPathCacheKeys

    TrimCacheToLimit(ShortcutIconPathCacheKeys, ShortcutIconPathCache, SHORTCUT_ICON_PATH_CACHE_LIMIT)
}

GetShortcutIconPathCacheKey(path) {
    cacheKey := NormalizePathForCompare(path)
    return cacheKey ? cacheKey : StrLower(path)
}

IsShortcutIconPath(path) {
    return path && IsShortcutIconExt(GetFileExtensionWithDot(path)) && FileExist(path)
}

EnsureShortcutIconPathDiskCacheLoaded() {
    global ShortcutIconPathDiskCacheLoaded

    if (ShortcutIconPathDiskCacheLoaded)
        return

    ShortcutIconPathDiskCacheLoaded := true
    LoadShortcutIconPathDiskCache()
}

LoadShortcutIconPathDiskCache() {
    global SHORTCUT_ICON_PATH_CACHE_VERSION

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
            if (line != SHORTCUT_ICON_PATH_CACHE_VERSION)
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
    global ShortcutIconPathDiskCacheDirty, SHORTCUT_ICON_PATH_CACHE_WRITE_DELAY_MS

    ShortcutIconPathDiskCacheDirty := true
    SetTimer FlushShortcutIconPathDiskCache, -SHORTCUT_ICON_PATH_CACHE_WRITE_DELAY_MS
}

FlushShortcutIconPathDiskCache(*) {
    global ShortcutIconPathDiskCacheDirty, ShortcutIconPathCache, ShortcutIconPathCacheKeys, SHORTCUT_ICON_PATH_CACHE_VERSION

    if (!ShortcutIconPathDiskCacheDirty)
        return

    cacheDir := GetMenuEntryDiskCacheDir()
    cacheFile := GetShortcutIconPathDiskCachePath()
    try DirCreate cacheDir

    cacheText := SHORTCUT_ICON_PATH_CACHE_VERSION "`n"
    for cacheKey in ShortcutIconPathCacheKeys {
        if (!ShortcutIconPathCache.Has(cacheKey))
            continue

        path := ShortcutIconPathCache[cacheKey].Path
        if (!IsShortcutIconPath(path))
            continue

        cacheText .= "PATH`t" EncodeCacheField(path) "`n"
    }

    if (WriteAtomicCacheFile(cacheFile, cacheText))
        ShortcutIconPathDiskCacheDirty := false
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
    profileTick := ProfileStart()
    shFileInfo := Buffer(A_PtrSize + SHFILEINFO_EXTRA_BYTES, 0)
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
    global CurrentMenuHandle, CurrentMenuPosition, CurrentPreviewPath, MenuPreviewByKey

    if (menuObj && itemPos) {
        try {
            hMenu := menuObj.Handle
        } catch {
            hMenu := 0
        }

        if (hMenu) {
            zeroBasedPosition := itemPos - 1
            key := MenuPreviewKey("pos", hMenu, zeroBasedPosition)
            if (MenuPreviewByKey.Has(key))
                return MenuPreviewByKey[key]

            fallbackKey := MenuPreviewKey("pos", hMenu, itemPos)
            if (MenuPreviewByKey.Has(fallbackKey))
                return MenuPreviewByKey[fallbackKey]
        }
    }

    if (CurrentMenuHandle && CurrentMenuPosition >= 0) {
        key := MenuPreviewKey("pos", CurrentMenuHandle, CurrentMenuPosition)
        if (MenuPreviewByKey.Has(key))
            return MenuPreviewByKey[key]
    }

    return CurrentPreviewPath
}

OpenPath(path) {
    if (ShouldSuppressDuplicateOpen(path))
        return

    try {
        PrepareShellForegroundOpen()
        ShellExecuteOpen(path)
    }
}

PrepareShellForegroundOpen() {
    DllCall("User32\AllowSetForegroundWindow", "Int", -1, "Int")
}

ShellExecuteOpen(target) {
    static SW_SHOWNORMAL := 1

    if (!target)
        return false

    result := DllCall("Shell32\ShellExecuteW",
        "Ptr", 0,
        "Str", "open",
        "Str", target,
        "Ptr", 0,
        "Ptr", 0,
        "Int", SW_SHOWNORMAL,
        "Ptr")
    return result > 32
}

ShouldSuppressDuplicateOpen(path) {
    global LastOpenPathKey, LastOpenPathTick, OPEN_PATH_DEBOUNCE_MS

    if (!path)
        return true

    pathKey := NormalizePathForCompare(path)
    if (!pathKey)
        pathKey := path

    if (pathKey = LastOpenPathKey && A_TickCount - LastOpenPathTick < OPEN_PATH_DEBOUNCE_MS)
        return true

    LastOpenPathKey := pathKey
    LastOpenPathTick := A_TickCount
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
    global Enabled, LastCandidateKey, HoverStartedAt, LastShownKey

    Enabled := !Enabled
    LastCandidateKey := ""
    HoverStartedAt := 0
    LastShownKey := ""
    ClearWatcherState()

    UpdateEnabledTrayCheck()
}

UpdateEnabledTrayCheck() {
    global Enabled

    if (Enabled)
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
    global MenuEntryDiskCacheDirty

    EnsureMenuEntryDiskCacheLoaded()
    MenuEntryDiskCacheDirty := true
    FlushMenuEntryDiskCache()
    cacheFile := EnsureMenuEntryDiskCacheFile()
    if (cacheFile)
        OpenPath(cacheFile)
}

EnsureMenuEntryDiskCacheFile() {
    global MENU_ENTRY_DISK_CACHE_VERSION

    cacheDir := GetMenuEntryDiskCacheDir()
    cacheFile := GetMenuEntryDiskCachePath()
    try DirCreate cacheDir

    if (!FileExist(cacheFile)) {
        try FileAppend MENU_ENTRY_DISK_CACHE_VERSION "`n", cacheFile, "UTF-8-RAW"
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
    global SHORTCUT_ICON_PATH_CACHE_VERSION

    cacheDir := GetMenuEntryDiskCacheDir()
    cacheFile := GetShortcutIconPathDiskCachePath()
    try DirCreate cacheDir

    if (!FileExist(cacheFile)) {
        try FileAppend SHORTCUT_ICON_PATH_CACHE_VERSION "`n", cacheFile, "UTF-8-RAW"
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
    global STARTUP_SHORTCUT_NAME

    return A_Startup "\" STARTUP_SHORTCUT_NAME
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
    global EXPLORER_ADVANCED_REG

    try return RegRead(EXPLORER_ADVANCED_REG, "ShowInfoTip", 1) != 0
    return true
}

SetExplorerInfoTips(enabled) {
    global EXPLORER_ADVANCED_REG

    try RegWrite enabled ? 1 : 0, "REG_DWORD", EXPLORER_ADVANCED_REG, "ShowInfoTip"
}

UpdateExplorerInfoTipsTrayCheck() {
    if (ExplorerInfoTipsEnabled())
        A_TrayMenu.Check(TrayText("infotips"))
    else
        A_TrayMenu.Uncheck(TrayText("infotips"))
}

RestartExplorer() {
    try ProcessClose "explorer.exe"
    Sleep EXPLORER_RESTART_DELAY_MS
    try Run "explorer.exe"
}
