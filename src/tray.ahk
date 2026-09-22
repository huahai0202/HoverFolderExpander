SetupTray() {
    enabledLabel := TrayText("enabled")

    A_IconHidden := false
    A_TrayMenu.Delete()
    A_TrayMenu.Add(enabledLabel, ToggleEnabled)
    UpdateEnabledTrayCheck()
    A_TrayMenu.Add(TrayText("startup"), ToggleStartWithWindows)
    UpdateStartWithWindowsTrayCheck()
    A_TrayMenu.Add(TrayText("infotips"), ToggleExplorerInfoTips)
    UpdateExplorerInfoTipsTrayCheck()
    A_TrayMenu.Add(GetQuickLookTrayLabel(), NoOpCallback)
    A_TrayMenu.Disable(GetQuickLookTrayLabel())
    A_TrayMenu.Add(TrayText("openCache"), OpenMenuEntryCacheFile)
    A_TrayMenu.Add(TrayText("openIconPathCache"), OpenShortcutIconPathCacheFile)
    A_TrayMenu.Add(TrayText("diagnostics"), ShowDiagnostics)
    A_TrayMenu.Add()
    A_TrayMenu.Add(TrayText("reload"), (*) => Reload())
    A_TrayMenu.Add(TrayText("exit"), (*) => ExitApp())
    A_TrayMenu.Default := enabledLabel
    A_IconTip := "Hover Folder Expander"
}

GetQuickLookTrayLabel() {
    return HFE_STATE.QuickLookAvailable ? TrayText("quicklookAvailable") : TrayText("quicklookMissing")
}

UpdateQuickLookTrayStatus() {
    static lastLabel := ""

    newLabel := GetQuickLookTrayLabel()
    if (lastLabel = "")
        lastLabel := newLabel = TrayText("quicklookAvailable") ? TrayText("quicklookMissing") : TrayText("quicklookAvailable")
    try {
        if (lastLabel != newLabel)
            A_TrayMenu.Rename(lastLabel, newLabel)
        A_TrayMenu.Disable(newLabel)
    }
    lastLabel := newLabel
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
    text .= DiagnosticLine(chinese ? "开机自启" : "Start with Windows", DiagnosticBool(StartWithWindowsEnabled()))
    text .= DiagnosticLine(chinese ? "启动快捷方式" : "Startup shortcut", GetStartupShortcutPath())
    text .= DiagnosticLine(chinese ? "QuickLook" : "QuickLook", DiagnosticBool(HFE_STATE.QuickLookAvailable))
    text .= DiagnosticLine(chinese ? "QuickLook 路径" : "QuickLook path", HFE_STATE.QuickLookExePath ? HFE_STATE.QuickLookExePath : DiagnosticMissing())
    text .= DiagnosticLine(chinese ? "Watcher" : "Watcher", GetWatcherDiagnosticText())
    text .= DiagnosticLine(chinese ? "状态文件" : "State file", HFE_CFG.STATE_FILE)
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
