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
    InitChannel(GetOwnPid())
    ClearWatcherState()
    OnMessage(0x0117, HandleInitMenuPopup)
    OnMessage(0x011F, HandleMenuSelect)
    OnMessage(0x0120, HandleMenuChar)
    OnExit CleanupMain
    LoadPreferences()
    SetupTray()
    SetupPointerActionHooks()
    EnsureWatcherAlive()
    SetTimer EnsureWatcherAlive, HFE_CFG.WATCHER_HEALTH_CHECK_MS
    SetTimer WarmStartupCaches, -HFE_CFG.STARTUP_WARMUP_DELAY_MS
    SetTimer WatchMouse, -HFE_CFG.POLL_MS
}

StartWatcherMode() {

    A_IconHidden := true
    HFE_WATCHER.WatcherMainPid := A_Args.Length >= 2 ? Integer(A_Args[2]) : 0
    HFE_WATCHER.WatcherStateFile := A_Args.Length >= 3 ? A_Args[3] : HFE_CFG.STATE_FILE
    HFE_WATCHER.WatcherMainProcessHandle := OpenProcessForLifetimeTracking(HFE_WATCHER.WatcherMainPid)
    if (!HFE_WATCHER.WatcherMainProcessHandle)
        ExitApp
    OnExit CleanupWatcher
    if (A_Args.Length >= 4 && A_Args[4] = "ipc" && !InitChannel(HFE_WATCHER.WatcherMainPid))
        ExitApp
    SetTimer WatchNativeMenuTarget, -1
}

WarmStartupCaches(*) {
    try RefreshQuickLookStatus()
    try WarmDesktopListViewCache()
    try EnsureMenuEntryDiskCacheLoaded()
    if HFE_CFG.SHOW_ICONS {
        try QueueCachedShortcutIconWarmups()
        try WarmNextShellIconCacheEntry(true)
    }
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
        if HFE_CFG.SHOW_ICONS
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
    if (!key || seen.Has(key) || HFE_STATE.Excluded.Has(key))
        return

    seen[key] := true
    paths.Push(folderPath)
}

WarmMenuEntryIcons(entries) {

    if (!entries || entries.ReadError)
        return

    limit := Min(HFE_CFG.STARTUP_MENU_ICON_WARMUP_LIMIT, HFE_CFG.MAX_ITEMS_PER_MENU)
    warmed := 0
    for entry in entries.Folders {
        if (HFE_MENU.MenuShowing)
            return
        try GetShellIconHandle(entry.Path, true)
        warmed += 1
        if (warmed >= limit)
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
        if (warmed >= limit)
            return
    }
}

EnsureSingleMainInstance() {
    if (!AcquireMainMutex()) {
        RequestPreviousExit()
        Loop HFE_CFG.SINGLE_INSTANCE_RETRY_COUNT {
            Sleep HFE_CFG.SINGLE_INSTANCE_RETRY_MS
            if AcquireMainMutex()
                break
        }
        if !HFE_STATE.MainMutexHandle
            ExitApp
    }
    WriteMainPid(GetOwnPid())
}

RequestPreviousExit() {
    try {
        pid := Integer(Trim(FileRead(HFE_CFG.PID_FILE)))
        if (pid <= 0 || pid = GetOwnPid() || ProcessGetPath(pid) != A_AhkPath)
            return
        oldHidden := A_DetectHiddenWindows
        DetectHiddenWindows true
        try {
            hwnd := WinExist("ahk_class AutoHotkey ahk_pid " pid)
            if (!hwnd || !InStr(WinGetTitle(hwnd), A_ScriptFullPath " - AutoHotkey") || InStr(WinGetTitle(hwnd), A_ScriptFullPath) != 1)
                return
            wmi := ComObjGet("winmgmts:")
            for proc in wmi.ExecQuery("SELECT CommandLine FROM Win32_Process WHERE ProcessId=" pid) {
                if InStr(proc.CommandLine, HFE_CFG.WATCHER_ARG)
                    return
                if (WinGetPID(hwnd) = pid && InStr(proc.CommandLine, A_ScriptName))
                    PostMessage HFE_WIN.WM_CLOSE, 0, 0,, hwnd
            }
        } finally {
            DetectHiddenWindows oldHidden
        }
    }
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

    command := '"' A_AhkPath '" "' A_ScriptFullPath '" ' HFE_CFG.WATCHER_ARG ' ' GetOwnPid() ' "' HFE_CFG.STATE_FILE '"' (HFE_WATCHER.View ? ' ipc' : '')
    CloseWatcherProcessHandle()
    HFE_WATCHER.WatcherPid := 0
    HFE_WATCHER.WatcherLastLaunchTick := A_TickCount
    HFE_WATCHER.WatcherLaunchAttempts += 1
    try {
        Run command, , "Hide", &watcherPid
        HFE_WATCHER.WatcherPid := watcherPid
        HFE_WATCHER.WatcherProcessHandle := OpenProcessForLifetimeTracking(watcherPid)
    }
}

EnsureWatcherAlive(*) {

    if (IsWatcherAlive()) {
        HFE_WATCHER.WatcherLaunchAttempts := 0
        return
    }
    if (HFE_WATCHER.WatcherLastLaunchTick
        && A_TickCount - HFE_WATCHER.WatcherLastLaunchTick < GetWatcherRestartDelayMs())
        return
    LaunchWatcher()
}

GetWatcherRestartDelayMs() {
    shift := Min(HFE_WATCHER.WatcherLaunchAttempts, 5)
    return Min(HFE_CFG.WATCHER_RESTART_DELAY_MS << shift, HFE_CFG.WATCHER_RESTART_MAX_DELAY_MS)
}

IsWatcherAlive() {
    if (HFE_WATCHER.WatcherProcessHandle)
        return IsTrackedProcessAlive(HFE_WATCHER.WatcherProcessHandle)
    return HFE_WATCHER.WatcherPid && ProcessExist(HFE_WATCHER.WatcherPid)
}

OpenProcessForLifetimeTracking(pid) {
    if (!pid)
        return 0
    try return DllCall("Kernel32\OpenProcess", "UInt", HFE_WIN.SYNCHRONIZE, "Int", false, "UInt", pid, "Ptr")
    return 0
}

IsTrackedProcessAlive(processHandle) {
    if (!processHandle)
        return false
    try return DllCall("Kernel32\WaitForSingleObject", "Ptr", processHandle, "UInt", 0, "UInt") = HFE_WIN.WAIT_TIMEOUT
    return false
}

CloseWatcherProcessHandle() {
    if (HFE_WATCHER.WatcherProcessHandle) {
        try DllCall("Kernel32\CloseHandle", "Ptr", HFE_WATCHER.WatcherProcessHandle, "Int")
        HFE_WATCHER.WatcherProcessHandle := 0
    }
}

GetOwnPid() {
    return DllCall("GetCurrentProcessId", "UInt")
}

CleanupMain(*) {

    SetTimer EnsureWatcherAlive, 0
    FlushMenuEntryDiskCache()
    FlushShortcutIconPathDiskCache()
    ClearWatcherState()
    CloseChannel()
    CloseDirectoryWatches()
    CleanupMenuMouseHook()
    CleanupDesktopListViewRemoteBuffer()
    DestroyIconHandleCache()
    FlushPerformanceProfile()
    CloseWatcherProcessHandle()
    try FileDelete HFE_CFG.PID_FILE
    if (HFE_STATE.MainMutexHandle) {
        try DllCall("ReleaseMutex", "Ptr", HFE_STATE.MainMutexHandle, "Int")
        try DllCall("CloseHandle", "Ptr", HFE_STATE.MainMutexHandle, "Int")
        HFE_STATE.MainMutexHandle := 0
    }
}

CleanupWatcher(*) {
    CloseChannel()
    if (HFE_WATCHER.WatcherMainProcessHandle) {
        try DllCall("Kernel32\CloseHandle", "Ptr", HFE_WATCHER.WatcherMainProcessHandle, "Int")
        HFE_WATCHER.WatcherMainProcessHandle := 0
    }
    CleanupDesktopListViewRemoteBuffer()
    FlushPerformanceProfile()
}

WatchNativeMenuTarget() {
    static listening := false
    state := ReadWatcherState()
    if (listening != !!state) {
        listening := !!state
        try Hotkey "~LButton", WatcherRecordPointerAction, listening ? "On" : "Off"
    }
    if (!state && HFE_WATCHER.View) {
        WaitForMenu()
        return
    }
    SetTimer WatchNativeMenuTarget, state ? -HFE_CFG.MENU_POLL_MS : -HFE_CFG.POLL_MS
    previous := UseMonitorDpi()
    try CheckMenuDeparture(state)
    finally RestoreDpi(previous)
}

CheckMenuDeparture(state) {

    if (!IsTrackedProcessAlive(HFE_WATCHER.WatcherMainProcessHandle))
        ExitApp

    if (!state) {
        HFE_WATCHER.OutsideSince := 0
        HFE_WATCHER.WatcherLastClosePath := ""
        HFE_WATCHER.WatcherLastCloseTick := 0
        HFE_WATCHER.WatcherNextHitTestTick := 0
        return
    }
    rootPath := state.Path

    if (MouseOverNativeMenu()) {
        HFE_WATCHER.OutsideSince := 0
        HFE_WATCHER.WatcherLastClosePath := ""
        HFE_WATCHER.WatcherLastCloseTick := 0
        HFE_WATCHER.WatcherNextHitTestTick := 0
        return
    }

    if (state.Rect && MouseInsideRect(state.Rect, 8)) {
        HFE_WATCHER.OutsideSince := 0
        HFE_WATCHER.WatcherLastClosePath := ""
        HFE_WATCHER.WatcherLastCloseTick := 0
        HFE_WATCHER.WatcherNextHitTestTick := 0
        return
    }

    if !HFE_WATCHER.OutsideSince
        HFE_WATCHER.OutsideSince := A_TickCount
    if (A_TickCount - HFE_WATCHER.OutsideSince < HFE_CFG.EXIT_GRACE_MS)
        return

    if (HFE_WATCHER.WatcherNextHitTestTick && A_TickCount < HFE_WATCHER.WatcherNextHitTestTick)
        return

    candidate := GetDesktopFolderUnderMouse()
    if (candidate && candidate.Path = rootPath) {
        HFE_WATCHER.OutsideSince := 0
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
        DismissWatchedMenu(state)
    }
}

DismissWatchedMenu(state) {
    if (!state || !state.OwnerHwnd || !HFE_WATCHER.WatcherMainPid)
        return

    ownerPid := 0
    try DllCall("User32\GetWindowThreadProcessId", "Ptr", state.OwnerHwnd, "UInt*", &ownerPid, "UInt")
    if (ownerPid != HFE_WATCHER.WatcherMainPid)
        return

    try DllCall("User32\PostMessageW",
        "Ptr", state.OwnerHwnd,
        "UInt", HFE_WIN.WM_CANCELMODE,
        "Ptr", 0,
        "Ptr", 0,
        "Int")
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

    try {
        if (WinGetClass("ahk_id " hwnd) != "#32768")
            return false
        if (HFE_WATCHER.WatcherMainPid)
            return WinGetPID("ahk_id " hwnd) = HFE_WATCHER.WatcherMainPid
        return true
    }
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
    area := HFE_MENU.Layout ? HFE_MENU.Layout : MenuMetrics()
    gap := Round(10 * area.Scale)
    menuX := iconRect.Right + gap
    if (menuX >= area.Right - 40 * area.Scale)
        menuX := Max(area.Left, iconRect.Left - Round(310 * area.Scale) - gap)
    return {X:menuX, Y:Max(area.Top, Min(iconRect.Top, area.Bottom - Round(80*area.Scale)))}
}

WriteWatcherState(folderPath, rect := false) {
    if HFE_WATCHER.View {
        PublishMenu(folderPath, rect)
        return
    }

    rectLine := ""
    if (rect)
        rectLine := rect.Left "|" rect.Top "|" rect.Right "|" rect.Bottom

    stateText := folderPath "`n" rectLine "`n" Integer(A_ScriptHwnd)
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
    if HFE_WATCHER.View
        return ReadPublishedMenu()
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

        ownerHwnd := 0
        ownerLine := lines.Length >= 3 ? Trim(lines[3], "`r`n`t ") : ""
        if (ownerLine != "" && IsInteger(ownerLine))
            ownerHwnd := Integer(ownerLine)

        cachedState := { Path: path, Rect: rect, OwnerHwnd: ownerHwnd }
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
    if HFE_WATCHER.View {
        DllCall("ResetEvent", "Ptr", HFE_WATCHER.Event)
        return
    }

    try FileDelete HFE_CFG.STATE_FILE
}
