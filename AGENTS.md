# AGENTS.md

This file provides guidance to Codex (Codex.ai/code) when working with code in this repository.

## What this is

An AutoHotkey **v2** desktop utility with `HoverFolderExpander.ahk` as the only entry point and implementation modules under `src\`. Hovering the mouse over a desktop folder (or a folder shortcut) pops up a cascading menu of its contents, like the Start menu. There is no build system, package manager, or test suite — run the entry `.ahk` file directly with AutoHotkey v2.

## Running and iterating

- **Run:** Double-click `HoverFolderExpander.ahk`, or `AutoHotkey.exe HoverFolderExpander.ahk`. The tray icon appears; `Enabled` toggles the hover behavior.
- **Syntax-check without starting:** `AutoHotkey.exe HoverFolderExpander.ahk --validate` — `IsValidateMode()` parses this and `ExitApp`s before any timers/hooks fire. Use this after non-trivial edits to confirm the script still loads.
- **Reload after edits:** right-click tray → `Reload` / `重新加载`. There is no hot-reload beyond AHK's own reload.
- **Performance profiling:** launch with env `HFE_PROFILE=1` to write aggregated per-metric stats to `%TEMP%\HoverFolderExpander.perf.log` (off by default to keep the polling hot path cheap).
- **State/PID files** live under `%TEMP%`: `HoverFolderExpander.menu.txt` is the inter-process state file, `HoverFolderExpander.main.pid` the single-instance PID file, and the perf log (when profiling). **Disk caches** (menu-entry + shortcut-icon-path TSVs) live under `%LOCALAPPDATA%\HoverFolderExpander\`. Tray items flush then open them.

## Architecture

### Two cooperating processes

The script runs as **two processes** from the same entry script, selected by command-line arg:

- **Main process** (`StartMain`): owns the hover-detection poll loop (`WatchMouse` every `POLL_MS`), builds and shows menus, owns all caches, the tray, and the single-instance mutex.
- **Watcher process** (`--watcher` arg → `StartWatcherMode`): launched by `LaunchWatcher()` with the main PID and shared state file path as args. It runs `WatchNativeMenuTarget` on a poll loop and posts `WM_CANCELMODE` to the main process's owner window (`DismissWatchedMenu`) to dismiss our menu when the mouse leaves it (moves onto a native menu, back onto the source desktop icon, or off into empty space). A `~LButton` hotkey (`WatcherRecordPointerAction`) also dismisses it if the mouse is still over the source icon when clicked. It self-exits when the main PID disappears. It is hidden (`A_IconHidden := true`).

The two communicate **only through the state file** (`HFE_CFG.STATE_FILE`, written by `WriteWatcherState` / `ClearWatcherState`, read by `ReadWatcherState`) — there is no direct IPC. This split exists because AHK's `Menu.Show` is modal/blocking on the main process, so a second process is needed to observe the desktop while a menu is up. The main process supervises the watcher: `EnsureWatcherAlive` relaunches it on a `WATCHER_HEALTH_CHECK_MS` timer if it dies.

### Single-instance

`EnsureSingleMainInstance` uses a named kernel mutex (`HFE_CFG.MAIN_MUTEX_NAME`) plus a PID file (`HFE_CFG.PID_FILE`). Re-launching closes a stale previous instance and waits for it to release the mutex, replacing an older WMI-process-scan approach.

### How desktop folders are detected

Desktop icons live in `explorer.exe`'s `SysListView32` (`GetDesktopListViewHwnd` → `FindDesktopListViewInWindow`). To read an icon's name/rect, the script does **cross-process memory** work: `OpenProcess` on explorer, `VirtualAllocEx` a remote buffer, send `LVM_GETITEMRECT` / `LVM_GETITEMTEXT` with pointers into that buffer, then `ReadProcessMemory` back. `HFE_DESKTOP` caches the explorer process handle and remote buffer (`GetDesktopListViewRemoteContext` / `CleanupDesktopListViewRemoteBuffer`) to avoid re-allocating per poll. `LVITEM` struct offsets are computed once (`GetLvItemTextPtrOffset` etc.). This is the most fragile, platform-specific part of the code.

The poll loop (`WatchMouse`) hit-tests the desktop ListView, resolves the icon name to a real path (`ResolveDesktopFolder` — handles both real folders and `.lnk`/`.url` shortcuts via `GetShortcutTarget`), and after `HOVER_MS` of stable hover calls `ShowFolderMenu`.

### Menu lifecycle and lazy population

`ShowFolderMenu` builds the **root menu eagerly** and **submenus lazily**: submenus start with a placeholder item (`AddLazyMenuPlaceholder`) and are populated only when Windows sends `WM_INITMENUPOPUP` (0x0117, handled by `HandleInitMenuPopup` → `PopulateFolderMenu`). This keeps deep cascades cheap. Other menu messages handled via `OnMessage`: `WM_MENUSELECT` (0x011F) and `WM_MENUCHAR` (0x0120).

While a menu is shown, a **thread-local message-filter hook** (`SetupMenuMouseHook` / `MenuMouseHookProc`, `WH_MSGFILTER`) drives folder-open-on-click and click-suppression (`MENU_MOUSE_SUPPRESS_MS`), and a `~LButton` hotkey (`RecordPointerAction`) suppresses hover while dragging. QuickLook preview-on-hover (`TryUpdatePreviewPathFromMenuPoint`) and `WM_MENUSELECT`-driven selection tracking (`HandleMenuSelect`) map menu points to real paths. `HFE_MENU` tracks `hMenu`/position → real path maps (`MenuPreviewByKey`, `MenuOpenOnClickByKey`, `MenuFolderByHandle`, `LazyMenuByHandle`) since AHK menu callbacks only give back names/positions, not paths.

`MAX_ITEMS_PER_MENU` triggers pagination via `Next page` items (`AddPageNavigationItem`); `MAX_DEPTH` caps cascade depth. `WM_MENUCHAR` handles QuickLook for the active menu page.

### Module layout

`HoverFolderExpander.ahk` keeps the global `HFE_*` context objects, the startup branch, and the `#Include` list. Implementation code lives in:

- `src\startup.ahk`: process startup, watcher mode, single instance, warmup, profiling helpers.
- `src\desktop.ahk`: desktop ListView discovery, cross-process ListView reads, desktop path resolution.
- `src\menu.ahk`: menu construction/lifecycle, lazy submenus, menu hooks.
- `src\cache.ahk`: menu-entry and shortcut-icon path disk caches.
- `src\shell.ahk`: QuickLook detection/preview, ShellExecute/opening, foreground activation, shell icon helpers, path utilities.
- `src\tray.ahk`: tray menu setup, toggles (Enabled, Start with Windows, Explorer InfoTips), cache-file openers, diagnostics, QuickLook status item.
- `src\text.ahk`: localized tray/menu text.

### Caching (in-memory + disk)

The script does a lot of opportunistic caching to keep the poll loop and first-open fast. Everything is grouped under `HFE_CACHE`:

- **Menu entry cache** (`CollectMenuEntries` + signature): keyed by path + a content signature (folder/file counts + name hash) so stale entries are detected. Persisted to disk (`MENU_ENTRY_DISK_CACHE_VERSION`) with delayed/atomic writes (`WriteAtomicCacheFile`, `ScheduleMenuEntryDiskCacheFlush`).
- **Shortcut icon path cache**: persistent list of `.lnk`/`.url` whose real icons should be warmed at startup.
- **Shell icon handles** (`HFE_ICON.IconHandleCache`) and **path-specific icon cache keys** (`GetPathShellIconCacheKey`). Icons for `.exe`/`.lnk`/`.ico`/`.url` are resolved by path; others by extension (`GetGenericShellIconHandle`). Shortcut icons may be resolved immediately or queued for background warmup (`QueueShortcutIconWarmup` / `WarmNextShortcutIconCacheEntry`).
- **Desktop resolve cache** (`HFE_CACHE.DesktopResolveCache`): icon-name → path resolution with a scope signature so it invalidates when the desktop dir set changes.
- All caches have explicit limits and `Trim*` functions; cache key arrays are kept alongside maps for LRU-style trimming (`TrimCacheToLimit`).

### Startup warmup

To avoid a stutter on first hover, `WarmStartupCaches` (fired `STARTUP_WARMUP_DELAY_MS` after launch) runs a **stepped** warmup: ListView remote buffer, disk menu cache, queued shortcut icon warmups, then iterative Shell-icon and per-desktop-folder menu-entry warmups. Each stepper reschedules itself with `SetTimer …, -STEP_MS` so it never blocks the poll loop and yields while a menu is showing.

## Code conventions

- **Global state is grouped into context objects** (`HFE_CFG`, `HFE_WIN`, `HFE_STATE`, `HFE_MENU`, `HFE_WATCHER`, `HFE_DESKTOP`, `HFE_ICON`, `HFE_CACHE`, `HFE_OPEN`, `HFE_PERF`) declared at the top. This is deliberate: it avoids scattered `global` declarations inside functions. Add new runtime state to the relevant object rather than introducing bare globals.
- **All tunable parameters and magic numbers live in `HFE_CFG`** (timings, limits, paths, version strings) and **all Win32 constants in `HFE_WIN`**. Do not inline new magic numbers at `DllCall` sites — add them to the relevant context object.
- **Keep code comments sparse and in English if needed.** Do not reintroduce Chinese code comments. `TrayText`/`MenuText` select English vs. Chinese via `IsChineseSystemLanguage()`, so user-facing Chinese UI text is still fine.
- **Hot paths must stay cheap.** The poll loop runs every `POLL_MS` (100ms). Guard expensive work behind the various TTL/throttle constants and the caches; use the `Profile*` helpers (which are no-ops when `HFE_PROFILE` is off) rather than ad-hoc logging.
- **Error handling is opportunistic.** Many `try {}` blocks around desktop/Explorer/file reads silently swallow errors (Explorer state is racy). Preserve this pattern — don't add hard failures for Explorer/file-system flakiness.
