#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
Persistent

CoordMode "Mouse", "Screen"
CoordMode "Menu", "Screen"
CoordMode "ToolTip", "Screen"
SetWorkingDir A_ScriptDir

global HFE_CFG := {
    IPC_BYTES: 65568,
    WATCH_LIMIT: 12,
    RECENT_LIMIT: 8,
    AIM_MS: 240,
    AUTO_HEIGHT: 1, AUTO_WIDTH: 1, SHOW_EXT: 0, SHOW_ICONS: 1, INFO: 1,
    SMART: 1, SHIFT_PAUSE: 1, FULLSCREEN: 1, HISTORY: 1, SORT: 1,
    POLL_MS: 100,
    IDLE_MS: 320,
    TRACK_MS: 40,
    MENU_POLL_MS: 50,
    EXIT_GRACE_MS: 210,
    STILL_PX: 6,
    PAUSE_MS: 600000,
    PREF_FILE: GetMenuEntryDiskCacheDir() "\settings.ini",
    HOVER_MS: 220,
    POINTER_BLOCK_MS: 900,
    CONTEXT_BLOCK_MS: 900,
    MAX_ITEMS_PER_MENU: 45,
    MENU_LABEL_MAX_WIDTH: 28,
    MENU_LABEL_HIDDEN_EXTS: Map(".lnk", true, ".url", true, ".exe", true),
    MAX_DEPTH: 5,
    MENU_ICON_SIZE: 16,
    MENU_MOUSE_SUPPRESS_MS: 500,
    MENU_OPEN_CLICK_DEBOUNCE_MS: 300,
    OPEN_PATH_DEBOUNCE_MS: 700,
    QUICKLOOK_DETECT_TTL_MS: 10000,
    DESKTOP_HIT_CACHE_MS: 280,
    DESKTOP_RESOLVE_CACHE_TTL_MS: 3000,
    DESKTOP_RESOLVE_CACHE_LIMIT: 256,
    DESKTOP_SCOPE_SIGNATURE_CACHE_MS: 500,
    WATCHER_HEALTH_CHECK_MS: 500,
    WATCHER_RESTART_DELAY_MS: 1000,
    WATCHER_RESTART_MAX_DELAY_MS: 30000,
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
    SINGLE_INSTANCE_RETRY_MS: 100,
    SINGLE_INSTANCE_RETRY_COUNT: 30,
    STARTUP_WARMUP_DELAY_MS: 1000,
    STARTUP_ICON_WARMUP_STEP_MS: 75,
    OPEN_FOREGROUND_INITIAL_DELAY_MS: 80,
    OPEN_FOREGROUND_RETRY_MS: 120,
    OPEN_FOREGROUND_TIMEOUT_MS: 5000,
    OPEN_FOREGROUND_RETRY_MAX_MS: 600,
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
    SYNCHRONIZE: 0x00100000,
    WAIT_TIMEOUT: 0x00000102,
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
    SW_SHOWNORMAL: 1,
    SEE_MASK_NOCLOSEPROCESS: 0x00000040,
    WM_CLOSE: 0x0010,
    WM_SETTINGCHANGE: 0x001A,
    HWND_BROADCAST: 0xffff,
    SMTO_ABORTIFHUNG: 2,
    WM_CANCELMODE: 0x001F
}

global HFE_STATE := {
    Rules: Map(), Recent: [], RecentMenu: 0,
    Enabled: true,
    Paused: false,
    Excluded: Map(),
    Settings: 0,
    Advanced: 0,
    AnchorX: 0,
    AnchorY: 0,
    DesktopContext: false,
    LastCandidateKey: "",
    HoverStartedAt: 0,
    LastShownKey: "",
    LastPointerActionTick: 0,
    LastContextActionTick: 0,
    MainMutexHandle: 0,
    QuickLookExePath: "",
    QuickLookAvailable: false,
    QuickLookEnabled: true,
    QuickLookCheckedAt: 0,
    LastOpenPathKey: "",
    LastOpenPathTick: 0
}

global HFE_MENU := {
    Pages: Map(), NextAction: 0, Aim: 0, Layout: 0,
    MenuShowing: false,
    Tips: Map(),
    PageOrigins: Map(),
    TipVisible: false,
    ActiveMenus: [],
    CurrentPreviewPath: "",
    CurrentMenuHandle: 0,
    CurrentMenuPosition: -1,
    LazyMenuByHandle: Map(),
    MenuPreviewByKey: Map(),
    MenuOpenOnClickByKey: Map(),
    MenuFolderByHandle: Map(),
    MenuMouseHookHandle: 0,
    MenuMouseHookCallback: 0,
    MenuMouseSuppressClickUntil: 0,
    PendingMenuOpenClickPath: "",
    PendingMenuOpenClickTick: 0
}

global HFE_WATCHER := {
    Channel: 0, Event: 0, View: 0, WaitHandles: 0, LastSeq: -1, Snapshot: false,
    OutsideSince: 0,
    WatcherPid: 0,
    WatcherProcessHandle: 0,
    WatcherLastLaunchTick: 0,
    WatcherLaunchAttempts: 0,
    WatcherMainPid: 0,
    WatcherMainProcessHandle: 0,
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
    Watches: Map(),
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
    ForegroundTitlePart: "",
    ForegroundResultHwnd: 0,
    PendingForegroundPath: "",
    PendingForegroundName: "",
    PendingForegroundExeName: "",
    PendingForegroundProcessId: 0,
    PendingForegroundInitialPidSet: Map(),
    PendingForegroundUntilTick: 0,
    PendingForegroundRetryMs: 0
}

global HFE_PERF := {
    PERF_ENABLED: IsEnvFlagEnabled("HFE_PROFILE"),
    PERF_FLUSH_DELAY_MS: 2500,
    PERF_SLOW_CALL_MS: 16,
    PERF_LOG_FILE: A_Temp "\HoverFolderExpander.perf.log",
    PerfStats: Map(),
    PerfFlushScheduled: false
}

#Include src\startup.ahk
#Include src\desktop.ahk
#Include src\menu.ahk
#Include src\cache.ahk
#Include src\shell.ahk
#Include src\tray.ahk
#Include src\text.ahk
#Include src\preferences.ahk
#Include src\runtime.ahk
#Include src\browse.ahk

if (A_LineFile = A_ScriptFullPath) {
    if IsValidateMode()
        ExitApp
    if IsWatcherMode()
        StartWatcherMode()
    else
        StartMain()
    return
}
