#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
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
    MENU_CHAR_BUFFER_MS: 900,
    SEARCH_SCAN_LIMIT: 5000,
    SEARCH_RESULT_LIMIT: 200,
    SEARCH_SCAN_DIRS_PER_STEP: 4,
    SEARCH_SCAN_STEP_MS: 20,
    SEARCH_QUERY_DELAY_MS: 120,
    SEARCH_EVERYTHING_TIMEOUT_MS: 6000,
    SEARCH_WINDOW_DEFAULT_W: 980,
    SEARCH_WINDOW_DEFAULT_H: 640,
    SEARCH_WINDOW_MIN_W: 720,
    SEARCH_WINDOW_MIN_H: 420,
    SEARCH_WINDOW_MARGIN: 12,
    SEARCH_WINDOW_FOOTER_H: 38,
    SEARCH_OPEN_BUTTON_W: 110,
    SEARCH_OPEN_BUTTON_H: 28,
    EVERYTHING_ES_EXE: A_ScriptDir "\vendor\everything-es\es.exe",
    EVERYTHING_ES_FALLBACK_EXE: "E:\TOOL\Everything 1.5a\es.exe",
    EVERYTHING_EXE: "E:\TOOL\Everything 1.5a\Everything.exe",
    EVERYTHING_START_WAIT_MS: 8000,
    EVERYTHING_START_RETRY_MS: 300,
    EVERYTHING_INSTANCE_NAME: "1.5a",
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
    QuickLookAvailable: false,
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
    MenuJumpTextByKey: Map(),
    MenuMnemonicPositionByKey: Map(),
    MenuFolderByHandle: Map(),
    MenuCharBuffer: "",
    MenuCharTick: 0,
    MenuCharHandle: 0,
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

global HFE_SEARCH := {
    Gui: 0,
    Edit: 0,
    ListView: 0,
    StatusText: 0,
    OpenButton: 0,
    LayoutReady: false,
    ListWidth: 0,
    RootPath: "",
    PendingRootPath: "",
    LastSearchError: "",
    Items: [],
    PendingDirs: [],
    ScannedCount: 0,
    Finished: false,
    Active: false,
    SearchBackend: "",
    RowPathByIndex: Map()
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
#Include src\search.ahk
#Include src\cache.ahk
#Include src\shell.ahk
#Include src\tray.ahk
#Include src\text.ahk

if (IsValidateMode())
    ExitApp

if (IsWatcherMode()) {
    StartWatcherMode()
    return
}

StartMain()
return
