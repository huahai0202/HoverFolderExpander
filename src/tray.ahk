SetupTray() {
    enabledLabel := TrayText("enabled")

    A_IconHidden := false
    A_TrayMenu.Delete()
    A_TrayMenu.Add(enabledLabel, ToggleEnabled)
    UpdateEnabledTrayCheck()
    A_TrayMenu.Add(T("暂停 10 分钟", "Pause for 10 minutes"), TogglePause)
    A_TrayMenu.Add()
    HFE_STATE.RecentMenu := Menu()
    RefreshRecent()
    A_TrayMenu.Add(T("最近访问", "Recent folders"), HFE_STATE.RecentMenu)
    A_TrayMenu.Add(T("偏好设置…", "Preferences…"), ShowPreferences)
    A_TrayMenu.Add(TrayText("startup"), ToggleStartWithWindows)
    UpdateStartWithWindowsTrayCheck()
    A_TrayMenu.Add(GetQuickLookTrayLabel(), ToggleQuickLook)
    UpdateQuickLookTrayStatus()
    A_TrayMenu.Add()
    advanced := Menu()
    HFE_STATE.Advanced := advanced
    advanced.Add(TrayText("infotips"), ToggleExplorerInfoTips)
    UpdateExplorerInfoTipsTrayCheck()
    advanced.Add(TrayText("openCache"), OpenMenuEntryCacheFile)
    advanced.Add(TrayText("openIconPathCache"), OpenShortcutIconPathCacheFile)
    A_TrayMenu.Add(T("高级选项", "Advanced"), advanced)
    A_TrayMenu.Add(TrayText("diagnostics"), ShowDiagnostics)
    A_TrayMenu.Add()
    A_TrayMenu.Add(TrayText("reload"), (*) => Reload())
    A_TrayMenu.Add(TrayText("exit"), (*) => ExitApp())
    A_TrayMenu.Default := enabledLabel
    RefreshStatus()
}

GetQuickLookTrayLabel() {
    return HFE_STATE.QuickLookAvailable ? TrayText("quicklookAvailable") : TrayText("quicklookMissing")
}

ToggleQuickLook(*) {
    HFE_STATE.QuickLookEnabled := !HFE_STATE.QuickLookEnabled
    UpdateQuickLookTrayStatus()
    SaveTrayPreferences()
}

UpdateQuickLookTrayStatus() {
    static lastLabel := ""
    label := GetQuickLookTrayLabel()
    if (lastLabel && lastLabel != label)
        try A_TrayMenu.Rename(lastLabel, label)
    lastLabel := label
    if HFE_STATE.QuickLookAvailable
        A_TrayMenu.Enable(label)
    else
        A_TrayMenu.Disable(label)
    if (HFE_STATE.QuickLookEnabled && HFE_STATE.QuickLookAvailable)
        A_TrayMenu.Check(label)
    else
        A_TrayMenu.Uncheck(label)
}

ToggleEnabled(*) {

    if HFE_STATE.Paused {
        ResumeHover()
        return
    }
    HFE_STATE.Enabled := !HFE_STATE.Enabled
    ResetHoverState()
    ClearWatcherState()
    RefreshStatus()
    SaveTrayPreferences()
}

TogglePause(*) {
    if HFE_STATE.Paused {
        ResumeHover()
        return
    }
    HFE_STATE.Paused := true
    ResetHoverState()
    SetTimer ResumeHover, -HFE_CFG.PAUSE_MS
    RefreshStatus()
}

ResumeHover(*) {
    SetTimer ResumeHover, 0
    HFE_STATE.Paused := false
    RefreshStatus()
}

RefreshStatus() {
    UpdateEnabledTrayCheck()
    pauseLabel := T("暂停 10 分钟", "Pause for 10 minutes")
    if HFE_STATE.Enabled
        A_TrayMenu.Enable(pauseLabel)
    else
        A_TrayMenu.Disable(pauseLabel)
    if HFE_STATE.Paused
        A_TrayMenu.Check(pauseLabel)
    else
        A_TrayMenu.Uncheck(pauseLabel)
    active := HFE_STATE.Enabled && !HFE_STATE.Paused
    status := active ? T("已启用", "Enabled") : (HFE_STATE.Paused ? T("已暂停", "Paused") : T("已禁用", "Disabled"))
    try TraySetIcon A_ScriptDir "\assets\" (active ? "folder.ico" : "paused.ico"), 1, true
    A_IconTip := "Hover Folder Expander · " status " · " HFE_CFG.HOVER_MS " ms"
}

UpdateEnabledTrayCheck() {

    if (HFE_STATE.Enabled && !HFE_STATE.Paused)
        A_TrayMenu.Check(TrayText("enabled"))
    else
        A_TrayMenu.Uncheck(TrayText("enabled"))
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
    else
        ShowStartWithWindowsError(enabled)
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

ShowStartWithWindowsError(enableRequested) {
    chinese := IsChineseSystemLanguage()
    action := enableRequested ? (chinese ? "启用" : "enable") : (chinese ? "禁用" : "disable")
    message := chinese
        ? "无法" action "开机自启。`n`n请检查启动文件夹是否可写：`n" GetStartupShortcutPath()
        : "Could not " action " Start with Windows.`n`nCheck whether the startup folder is writable:`n" GetStartupShortcutPath()
    MsgBox message, TrayText("startupFailed"), "Iconx"
}

ShowDiagnostics(*) {
    MsgBox BuildDiagnosticsText(), TrayText("diagnostics"), "Iconi"
}

BuildDiagnosticsText() {
    chinese := IsChineseSystemLanguage()
    text := "Hover Folder Expander`n"
    text .= "---------------------`n"
    text .= DiagnosticLine(chinese ? "启用" : "Enabled", DiagnosticBool(HFE_STATE.Enabled))
    text .= DiagnosticLine(T("临时暂停", "Paused"), DiagnosticBool(HFE_STATE.Paused))
    text .= DiagnosticLine(T("悬停时间", "Hover delay"), HFE_CFG.HOVER_MS " ms")
    text .= DiagnosticLine(T("排除目录数", "Excluded folders"), HFE_STATE.Excluded.Count)
    text .= DiagnosticLine(T("偏好设置", "Preferences"), HFE_CFG.PREF_FILE)
    text .= DiagnosticLine(chinese ? "开机自启" : "Start with Windows", DiagnosticBool(StartWithWindowsEnabled()))
    text .= DiagnosticLine(chinese ? "启动快捷方式" : "Startup shortcut", GetStartupShortcutPath())
    text .= DiagnosticLine(chinese ? "QuickLook" : "QuickLook", DiagnosticBool(HFE_STATE.QuickLookAvailable))
    text .= DiagnosticLine(chinese ? "QuickLook 路径" : "QuickLook path", HFE_STATE.QuickLookExePath ? HFE_STATE.QuickLookExePath : DiagnosticMissing())
    text .= DiagnosticLine(chinese ? "Watcher" : "Watcher", GetWatcherDiagnosticText())
    text .= DiagnosticLine(T("菜单通信", "Menu IPC"), HFE_WATCHER.View ? T("共享内存", "Shared memory") : HFE_CFG.STATE_FILE)
    text .= DiagnosticLine(chinese ? "菜单缓存" : "Menu cache", GetMenuEntryDiskCachePath())
    text .= DiagnosticLine(chinese ? "图标路径缓存" : "Icon path cache", GetShortcutIconPathDiskCachePath())
    text .= DiagnosticLine(chinese ? "菜单缓存条目" : "Menu cache entries", HFE_CACHE.MenuEntryCacheKeys.Length)
    text .= DiagnosticLine(chinese ? "图标缓存条目" : "Icon cache entries", HFE_ICON.IconPathCacheKeys.Length)
    text .= DiagnosticLine(chinese ? "脚本路径" : "Script path", A_ScriptFullPath)
    text .= DiagnosticLine(chinese ? "AutoHotkey" : "AutoHotkey", A_AhkPath)
    return text
}

DiagnosticLine(label, value) {
    return label ": " value "`n"
}

DiagnosticBool(value) {
    return value ? (IsChineseSystemLanguage() ? "是" : "Yes") : (IsChineseSystemLanguage() ? "否" : "No")
}

DiagnosticMissing() {
    return IsChineseSystemLanguage() ? "未找到" : "Not found"
}

GetWatcherDiagnosticText() {
    if (!HFE_WATCHER.WatcherPid)
        return DiagnosticMissing()
    if (IsWatcherAlive())
        return "PID " HFE_WATCHER.WatcherPid
    text := (IsChineseSystemLanguage() ? "未运行，PID " : "Not running, PID ") HFE_WATCHER.WatcherPid
    if (HFE_WATCHER.WatcherLaunchAttempts > 1)
        text .= (IsChineseSystemLanguage() ? "，已重试 " : ", retries ") HFE_WATCHER.WatcherLaunchAttempts
    return text
}

ToggleExplorerInfoTips(*) {
    enabled := !ExplorerInfoTipsEnabled()
    SetExplorerInfoTips(enabled)
    UpdateExplorerInfoTipsTrayCheck()
    try DllCall("User32\SendMessageTimeoutW", "Ptr", HFE_WIN.HWND_BROADCAST, "UInt", HFE_WIN.WM_SETTINGCHANGE,
        "Ptr", 0, "Str", "ShellState", "UInt", HFE_WIN.SMTO_ABORTIFHUNG, "UInt", 100, "Ptr", 0)
    TrayTip T("若设置未立即生效，请稍后手动重启资源管理器。", "If needed, restart Explorer later to apply this setting."), "Hover Folder Expander"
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
        HFE_STATE.Advanced.Check(TrayText("infotips"))
    else
        HFE_STATE.Advanced.Uncheck(TrayText("infotips"))
}
