InitChannel(pid) {
    w := HFE_WATCHER
    name := "Local\HFE." pid
    w.Channel := DllCall("CreateFileMappingW", "Ptr", -1, "Ptr", 0, "UInt", HFE_WIN.PAGE_READWRITE,
        "UInt", 0, "UInt", HFE_CFG.IPC_BYTES, "Str", name ".view", "Ptr")
    if w.Channel
        w.View := DllCall("MapViewOfFile", "Ptr", w.Channel, "UInt", 6, "UInt", 0, "UInt", 0, "UPtr", HFE_CFG.IPC_BYTES, "Ptr")
    w.Event := DllCall("CreateEventW", "Ptr", 0, "Int", true, "Int", false, "Str", name ".ready", "Ptr")
    if (!w.View || !w.Event) {
        CloseChannel()
        return false
    }
    w.WaitHandles := Buffer(2*A_PtrSize)
    NumPut("Ptr", w.WatcherMainProcessHandle, "Ptr", w.Event, w.WaitHandles)
    return true
}

CloseChannel() {
    w := HFE_WATCHER
    if w.View
        DllCall("UnmapViewOfFile", "Ptr", w.View)
    for handle in [w.Event, w.Channel]
        if handle
            DllCall("CloseHandle", "Ptr", handle)
    w.View := w.Event := w.Channel := 0
}

WaitForMenu() {
    ; The watcher also owns a hidden window, so keep pumping window messages.
    result := DllCall("User32\MsgWaitForMultipleObjects", "UInt", 2, "Ptr", HFE_WATCHER.WaitHandles,
        "Int", false, "UInt", 30000, "UInt", 0x0048, "UInt")
    if (result = 0 || result = 0xFFFFFFFF)
        ExitApp
    SetTimer WatchNativeMenuTarget, -1
}

PublishMenu(path, rect) {
    p := HFE_WATCHER.View
    DllCall("ResetEvent", "Ptr", HFE_WATCHER.Event)
    NumPut("UInt", NumGet(p,0,"UInt")+1, p)
    NumPut("UInt", !!rect, "Int64", A_ScriptHwnd, p, 4)
    if rect
        NumPut("Int", rect.Left, "Int", rect.Top, "Int", rect.Right, "Int", rect.Bottom, p, 16)
    StrPut(path, p+32, (HFE_CFG.IPC_BYTES-32)//2, "UTF-16")
    NumPut("UInt", NumGet(p,0,"UInt")+1, p)
    DllCall("SetEvent", "Ptr", HFE_WATCHER.Event)
}

ReadPublishedMenu() {
    w := HFE_WATCHER
    if DllCall("WaitForSingleObject", "Ptr", w.Event, "UInt", 0, "UInt")
        return false
    p := w.View
    seq := NumGet(p, 0, "UInt")
    if (seq & 1)
        return false
    if (seq = w.LastSeq && w.Snapshot)
        return w.Snapshot
    rect := false
    if NumGet(p, 4, "UInt")
        rect := {Left:NumGet(p,16,"Int"), Top:NumGet(p,20,"Int"), Right:NumGet(p,24,"Int"), Bottom:NumGet(p,28,"Int")}
    state := {Path:StrGet(p+32, (HFE_CFG.IPC_BYTES-32)//2, "UTF-16"), Rect:rect, OwnerHwnd:NumGet(p,8,"Int64")}
    if (seq != NumGet(p,0,"UInt"))
        return false
    w.LastSeq := seq
    w.OutsideSince := w.WatcherNextHitTestTick := 0
    return w.Snapshot := state
}

FolderChanged(key, path) {
    watches := HFE_CACHE.Watches
    if watches.Has(key) {
        h := watches[key]
        if (DllCall("WaitForSingleObject", "Ptr", h, "UInt", 0, "UInt") = HFE_WIN.WAIT_TIMEOUT)
            return false
        if !DllCall("FindNextChangeNotification", "Ptr", h) {
            DllCall("FindCloseChangeNotification", "Ptr", h)
            watches.Delete(key)
        }
        return true
    }
    if (!HFE_MENU.MenuShowing || SubStr(path,1,2) = "\\" || DllCall("GetDriveTypeW", "Str", SubStr(path,1,3)) != 3)
        return false
    h := DllCall("FindFirstChangeNotificationW", "Str", path, "Int", false, "UInt", 0x17, "Ptr")
    if (h && h != -1) {
        if (watches.Count >= HFE_CFG.WATCH_LIMIT) {
            for oldest, handle in watches {
                DllCall("FindCloseChangeNotification", "Ptr", handle)
                watches.Delete(oldest)
                break
            }
        }
        watches[key] := h
    }
    return false
}

CloseDirectoryWatches() {
    for key, handle in HFE_CACHE.Watches
        DllCall("FindCloseChangeNotification", "Ptr", handle)
    HFE_CACHE.Watches.Clear()
}

FullScreenActive() {
    try {
        h := WinExist("A")
        if (!h || WinGetClass(h) ~= "^(Progman|WorkerW|Shell_TrayWnd|#32768)$")
            return false
        WinGetPos &x, &y, &width, &height, h
        Loop MonitorGetCount() {
            MonitorGet A_Index, &l, &t, &r, &b
            if (x <= l && y <= t && x+width >= r && y+height >= b && !(WinGetStyle(h) & 0xC00000))
                return true
        }
    }
    return false
}

UseMonitorDpi() {
    try return DllCall("User32\SetThreadDpiAwarenessContext", "Ptr", -4, "Ptr")
    return 0
}

RestoreDpi(previous) {
    if previous
        try DllCall("User32\SetThreadDpiAwarenessContext", "Ptr", previous, "Ptr")
}

MenuMetrics() {
    MouseGetPos &x, &y
    index := MonitorGetPrimary()
    Loop MonitorGetCount() {
        MonitorGet A_Index, &l, &t, &r, &b
        if (x >= l && x < r && y >= t && y < b) {
            index := A_Index
            break
        }
    }
    MonitorGetWorkArea index, &l, &t, &r, &b
    dpi := A_ScreenDPI
    try {
        monitor := DllCall("MonitorFromPoint", "Int64", (x & 0xffffffff) | (y << 32), "UInt", 2, "Ptr")
        if !DllCall("Shcore\GetDpiForMonitor", "Ptr", monitor, "Int", 0, "UInt*", &dx:=0, "UInt*", &dy:=0)
            dpi := dx
    }
    row := Ceil(24*dpi/96)
    try row := Max(row, DllCall("GetSystemMetricsForDpi", "Int", 15, "UInt", dpi))
    return {Left:l, Top:t, Right:r, Bottom:b, Scale:dpi/96, Row:row}
}

PageCapacity(metrics) {
    cap := HFE_CFG.MAX_ITEMS_PER_MENU
    return HFE_CFG.AUTO_HEIGHT ? Min(cap, Max(1, Floor((metrics.Bottom-metrics.Top)/metrics.Row)-6)) : cap
}
