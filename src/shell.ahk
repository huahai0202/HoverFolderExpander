PreviewPathWithQuickLook(path) {

    if (!FileExist(path) && !DirExist(path))
        return false

    if (!HFE_STATE.QuickLookExePath || !QuickLookExePathStillValid(HFE_STATE.QuickLookExePath))
        RefreshQuickLookStatus()

    if (!HFE_STATE.QuickLookExePath)
        return false

    try {
        Run QuoteCommandArg(HFE_STATE.QuickLookExePath) " " QuoteCommandArg(path), , "Hide"
        return true
    } catch {
        RefreshQuickLookStatus()
        return false
    }
}

RefreshQuickLookStatus(force := false) {

    if (!force
        && HFE_STATE.QuickLookCheckedAt
        && A_TickCount - HFE_STATE.QuickLookCheckedAt < HFE_CFG.QUICKLOOK_DETECT_TTL_MS)
        return HFE_STATE.QuickLookAvailable

    HFE_STATE.QuickLookCheckedAt := A_TickCount
    HFE_STATE.QuickLookExePath := FindQuickLookExePath()
    HFE_STATE.QuickLookAvailable := HFE_STATE.QuickLookExePath ? true : false
    UpdateQuickLookTrayStatus()
    return HFE_STATE.QuickLookAvailable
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
        if (candidate = "QuickLook.exe" && ResolveExecutableOnPath(candidate))
            return candidate
        if (candidate != "QuickLook.exe" && FileExist(candidate))
            return candidate
    }

    return ""
}

ResolveExecutableOnPath(exeName) {
    pathBuffer := Buffer(32768 * 2, 0)
    result := DllCall("Kernel32\SearchPathW",
        "Ptr", 0,
        "WStr", exeName,
        "Ptr", 0,
        "UInt", 32768,
        "Ptr", pathBuffer.Ptr,
        "Ptr", 0,
        "UInt")
    return result > 0
}

QuickLookExePathStillValid(exePath) {
    if (!exePath)
        return false
    if (exePath = "QuickLook.exe")
        return ResolveExecutableOnPath(exePath)
    return FileExist(exePath) ? true : false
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

SetMenuItemShellIcon(folderMenu, itemName, itemPath, isFolder) {

    hIcon := GetMenuShellIconHandle(itemPath, isFolder)
    if (!hIcon)
        return

    try {
        folderMenu.SetIcon(itemName, "HICON:*" hIcon, , Round(HFE_CFG.MENU_ICON_SIZE * (HFE_MENU.Layout ? HFE_MENU.Layout.Scale : 1)))
    } catch {
    }
}

GetMenuShellIconHandle(itemPath, isFolder) {

    profileTick := ProfileStart()
    if (isFolder)
        return ProfileReturn("icon.menu", profileTick, GetShellIconHandle(itemPath, isFolder), "folder")

    ext := GetFileExtensionWithDot(itemPath)
    if (!ShouldUsePathSpecificIcon(ext))
        return ProfileReturn("icon.menu", profileTick, GetShellIconHandle(itemPath, isFolder), ext ? ext : "file")

    cacheKey := GetPathShellIconCacheKey(itemPath)
    if (HFE_ICON.IconHandleCache.Has(cacheKey))
        return ProfileReturn("icon.menu", profileTick, HFE_ICON.IconHandleCache[cacheKey], "path_hit")

    if (IsShortcutIconExt(ext) && ShouldResolveShortcutIconImmediately(itemPath)) {
        RememberShortcutIconPath(itemPath)
        hIcon := GetShellIconHandle(itemPath, false)
        if (hIcon)
            return ProfileReturn("icon.menu", profileTick, hIcon, "shortcut_direct")
    }

    QueueShortcutIconWarmup(itemPath, true, true)
    return ProfileReturn("icon.menu", profileTick, GetGenericShellIconHandle(ext), "path_generic")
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
    if (directIconByPath.Count >= HFE_CFG.ICON_PATH_CACHE_LIMIT)
        directIconByPath.Clear()
    directIconByPath[cacheKey] := !targetPath
    return directIconByPath[cacheKey]
}

GetPathShellIconCacheKey(itemPath) {
    return "path:" StrLower(itemPath)
}

QueueShortcutIconWarmup(itemPath, rememberPath := true, priority := false) {

    cacheKey := GetPathShellIconCacheKey(itemPath)
    if (rememberPath)
        RememberShortcutIconPath(itemPath)

    if (priority && HFE_ICON.PendingShortcutIconWarmupKeys.Has(cacheKey)) {
        for i, item in HFE_ICON.PendingShortcutIconWarmup {
            if (item.Key = cacheKey) {
                HFE_ICON.PendingShortcutIconWarmup.InsertAt(1, HFE_ICON.PendingShortcutIconWarmup.RemoveAt(i))
                break
            }
        }
        return
    }
    if (!cacheKey || HFE_ICON.IconHandleCache.Has(cacheKey) || HFE_ICON.PendingShortcutIconWarmupKeys.Has(cacheKey))
        return

    while (HFE_ICON.PendingShortcutIconWarmup.Length >= HFE_CFG.MENU_SHORTCUT_ICON_WARMUP_QUEUE_LIMIT) {
        dropped := HFE_ICON.PendingShortcutIconWarmup.RemoveAt(1)
        if (HFE_ICON.PendingShortcutIconWarmupKeys.Has(dropped.Key))
            HFE_ICON.PendingShortcutIconWarmupKeys.Delete(dropped.Key)
    }

    if priority
        HFE_ICON.PendingShortcutIconWarmup.InsertAt(1, { Key: cacheKey, Path: itemPath })
    else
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
    TrimPathIconCache()

    if (HFE_ICON.PendingShortcutIconWarmup.Length) {
        SetTimer WarmNextShortcutIconCacheEntry, -HFE_CFG.MENU_SHORTCUT_ICON_WARMUP_STEP_MS
    } else {
        HFE_ICON.ShortcutIconWarmupScheduled := false
    }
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
        openResult := ShellExecuteOpen(path)
        if (openResult.Opened) {
            BringOpenedFileToFront(path, foregroundExeName, foregroundInitialPidSet, openResult.ProcessId)
            if (HFE_CFG.HISTORY && DirExist(path))
                RememberRecent(path)
        }
    }
}

PrepareShellForegroundOpen() {
    DllCall("User32\AllowSetForegroundWindow", "Int", -1, "Int")
}

ShellExecuteOpen(target) {
    if (!target)
        return { Opened: false, ProcessId: 0 }

    verb := "open"
    shellExecuteInfo := Buffer(A_PtrSize = 8 ? 112 : 60, 0)
    NumPut("UInt", shellExecuteInfo.Size, shellExecuteInfo, 0)
    NumPut("UInt", HFE_WIN.SEE_MASK_NOCLOSEPROCESS, shellExecuteInfo, 4)
    NumPut("Ptr", StrPtr(verb), shellExecuteInfo, A_PtrSize = 8 ? 16 : 12)
    NumPut("Ptr", StrPtr(target), shellExecuteInfo, A_PtrSize = 8 ? 24 : 16)
    NumPut("Int", HFE_WIN.SW_SHOWNORMAL, shellExecuteInfo, A_PtrSize = 8 ? 48 : 28)

    if (!DllCall("Shell32\ShellExecuteExW", "Ptr", shellExecuteInfo.Ptr, "Int"))
        return { Opened: false, ProcessId: 0 }

    processHandle := NumGet(shellExecuteInfo, A_PtrSize = 8 ? 104 : 56, "Ptr")
    processId := 0
    if (processHandle) {
        try processId := DllCall("Kernel32\GetProcessId", "Ptr", processHandle, "UInt")
        try DllCall("Kernel32\CloseHandle", "Ptr", processHandle, "Int")
    }

    return { Opened: true, ProcessId: processId }
}

BringOpenedFileToFront(targetPath, exeName, initialPidSet, processId := 0) {

    if (!targetPath)
        return

    SplitPath(targetPath, &targetName)
    HFE_OPEN.PendingForegroundPath := targetPath
    HFE_OPEN.PendingForegroundName := targetName
    HFE_OPEN.PendingForegroundExeName := exeName
    HFE_OPEN.PendingForegroundProcessId := processId
    HFE_OPEN.PendingForegroundInitialPidSet := initialPidSet
    HFE_OPEN.PendingForegroundRetryMs := HFE_CFG.OPEN_FOREGROUND_RETRY_MS
    HFE_OPEN.PendingForegroundUntilTick := A_TickCount + HFE_CFG.OPEN_FOREGROUND_TIMEOUT_MS
    ScheduleOpenedFileForegroundRetry(HFE_CFG.OPEN_FOREGROUND_INITIAL_DELAY_MS)
}

ScheduleOpenedFileForegroundRetry(delayMs) {

    SetTimer TryBringPendingOpenedFileToFront, -delayMs
}

TryBringPendingOpenedFileToFront(*) {

    targetPath := HFE_OPEN.PendingForegroundPath
    exeName := HFE_OPEN.PendingForegroundExeName
    if (!targetPath)
        return

    profileTick := ProfileStart()
    try {
        hwnd := FindOpenedFileForegroundWindow(targetPath, exeName, HFE_OPEN.PendingForegroundInitialPidSet, HFE_OPEN.PendingForegroundProcessId)
        if (hwnd) {
            ForceForegroundWindow(hwnd)
            ClearPendingOpenedFileForeground()
            return ProfileEnd("open.foreground", profileTick, targetPath)
        }
    }
    ProfileEnd("open.foreground", profileTick, targetPath)

    if (A_TickCount < HFE_OPEN.PendingForegroundUntilTick) {
        HFE_OPEN.PendingForegroundRetryMs := Min(HFE_OPEN.PendingForegroundRetryMs * 2, HFE_CFG.OPEN_FOREGROUND_RETRY_MAX_MS)
        ScheduleOpenedFileForegroundRetry(HFE_OPEN.PendingForegroundRetryMs)
    } else {
        ClearPendingOpenedFileForeground()
    }
}

ClearPendingOpenedFileForeground() {

    HFE_OPEN.PendingForegroundPath := ""
    HFE_OPEN.PendingForegroundName := ""
    HFE_OPEN.PendingForegroundExeName := ""
    HFE_OPEN.PendingForegroundProcessId := 0
    HFE_OPEN.PendingForegroundInitialPidSet := Map()
    HFE_OPEN.PendingForegroundUntilTick := 0
    HFE_OPEN.PendingForegroundRetryMs := 0
}

FindOpenedFileForegroundWindow(targetPath, exeName, initialPidSet, processId := 0) {

    if (processId) {
        pidSet := Map(processId, true)
        hwnd := FindTopWindowOfPidSet(pidSet)
        if (hwnd)
            return hwnd
    }

    if (exeName) {
        hwnd := FindTopWindowOfProcessName(exeName, initialPidSet)
        if (hwnd)
            return hwnd
    }

    SplitPath(targetPath, &targetName)
    return FindTopWindowByTitlePart(targetName)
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
            hwnd := FindTopWindowOfPidSet(newPidSet)
            if (hwnd)
                return hwnd
        }
    }

    return FindTopWindowOfPidSet(pidSet)
}

SubtractPidSet(pidSet, oldPidSet) {

    result := Map()
    for pid, _ in pidSet {
        if (!oldPidSet.Has(pid))
            result[pid] := true
    }
    return result
}

FindTopWindowOfPidSet(pidSet) {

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

FindTopWindowByTitlePart(titlePart) {

    if (!titlePart)
        return 0

    HFE_OPEN.ForegroundTitlePart := StrLower(titlePart)
    HFE_OPEN.ForegroundResultHwnd := 0

    enumProc := CallbackCreate(OpenForegroundTitleEnumProc, "Fast", 2)
    try DllCall("User32\EnumWindows", "Ptr", enumProc, "Ptr", 0, "Int")
    CallbackFree(enumProc)

    hwnd := HFE_OPEN.ForegroundResultHwnd
    HFE_OPEN.ForegroundTitlePart := ""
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

OpenForegroundTitleEnumProc(hwnd, lParam) {

    if (!DllCall("User32\IsWindowVisible", "Ptr", hwnd, "Int"))
        return 1

    exStyle := DllCall("User32\GetWindowLongPtrW", "Ptr", hwnd, "Int", HFE_WIN.GWL_EXSTYLE, "Ptr")
    if (exStyle & HFE_WIN.WS_EX_TOOLWINDOW)
        return 1

    titleLen := DllCall("User32\GetWindowTextLengthW", "Ptr", hwnd, "Int")
    if (titleLen <= 0)
        return 1

    titleBuffer := Buffer((titleLen + 1) * 2, 0)
    DllCall("User32\GetWindowTextW", "Ptr", hwnd, "Ptr", titleBuffer.Ptr, "Int", titleLen + 1, "Int")
    title := StrLower(StrGet(titleBuffer, "UTF-16"))
    if (InStr(title, HFE_OPEN.ForegroundTitlePart)) {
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
