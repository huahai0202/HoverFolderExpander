WatchMouse() {
    previous := UseMonitorDpi()
    interval := HFE_CFG.IDLE_MS
    try {
        if (!HFE_STATE.Enabled || HFE_STATE.Paused || HFE_MENU.MenuShowing || HFE_STATE.Settings
            || (HFE_CFG.SHIFT_PAUSE && GetKeyState("Shift", "P")) || ShouldBlockHoverForPointerAction() || ShouldBlockHoverForContextMenu()) {
            ResetHoverState()
            return
        }
        if (HFE_CFG.FULLSCREEN && FullScreenActive()) {
            ResetHoverState()
            interval := 1000
            return
        }
        candidate := GetDesktopFolderUnderMouse()
        if HFE_STATE.DesktopContext
            interval := HFE_CFG.POLL_MS
        if (!candidate || HFE_STATE.Excluded.Has(NormalizePathForCompare(candidate.Path))) {
            ResetHoverState()
            return
        }
        if (candidate.Path = HFE_STATE.LastShownKey)
            return
        interval := HFE_CFG.TRACK_MS
        MouseGetPos &x, &y
        if HoverReady(candidate.Path, x, y, A_TickCount) {
            ShowFolderMenu(candidate.Path, candidate.Rect)
            HFE_STATE.LastShownKey := candidate.Path
        }
    } finally {
        RestoreDpi(previous)
        SetTimer WatchMouse, -interval
    }
}

HoverReady(path, x, y, tick) {
    if (path != HFE_STATE.LastCandidateKey || (HFE_CFG.SMART && (Abs(x - HFE_STATE.AnchorX) > HFE_CFG.STILL_PX
        || Abs(y - HFE_STATE.AnchorY) > HFE_CFG.STILL_PX))) {
        HFE_STATE.LastCandidateKey := path
        HFE_STATE.AnchorX := x
        HFE_STATE.AnchorY := y
        HFE_STATE.HoverStartedAt := tick
        return false
    }
    rule := HFE_STATE.Rules.Get(NormalizePathForCompare(path), false)
    return tick - HFE_STATE.HoverStartedAt >= (rule ? rule.Delay : HFE_CFG.HOVER_MS)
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

    HFE_STATE.DesktopContext := IsDesktopMouseContext(listHwnd, windowHwnd, controlHwnd)
    if (!HFE_STATE.DesktopContext) {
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
        if (!RegExMatch(itemName, "i)\.(lnk|url)$")) {
            linkCandidates.Push(desktopDir "\" itemName ".lnk")
            linkCandidates.Push(desktopDir "\" itemName ".url")
        }

        for linkPath in linkCandidates {
            if (!FileExist(linkPath))
                continue

            targetPath := ""
            if (RegExMatch(linkPath, "i)\.lnk$"))
                targetPath := GetShortcutTarget(linkPath)
            else if (RegExMatch(linkPath, "i)\.url$"))
                targetPath := GetUrlShortcutTarget(linkPath)
            else
                continue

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

GetUrlShortcutTarget(urlPath) {

    url := ""
    try url := IniRead(urlPath, "InternetShortcut", "URL", "")
    if (!url)
        return ""

    if (RegExMatch(url, "i)^file:///")) {
        path := DecodeUrlEscapedPath(SubStr(url, 9))
        return StrReplace(path, "/", "\")
    }

    if (RegExMatch(url, "i)^file://")) {
        path := DecodeUrlEscapedPath(SubStr(url, 8))
        return "\\" StrReplace(path, "/", "\")
    }

    return ""
}

DecodeUrlEscapedPath(text) {

    if (!InStr(text, "%"))
        return text

    out := Buffer(StrLen(text) * 2, 0)
    written := 0
    i := 1
    length := StrLen(text)
    while (i <= length) {
        char := SubStr(text, i, 1)
        if (char = "%" && i + 2 <= length
            && IsUrlHexDigit(SubStr(text, i + 1, 1)) && IsUrlHexDigit(SubStr(text, i + 2, 1))) {
            NumPut("UChar", Integer("0x" SubStr(text, i + 1, 2)), out, written)
            written += 1
            i += 3
        } else if (Ord(char) < 128) {
            NumPut("UChar", Ord(char), out, written)
            written += 1
            i += 1
        } else {
            byteCount := 0
            try {
                needed := StrPut(char, "UTF-8")
                encoded := Buffer(needed, 0)
                StrPut(char, encoded, "UTF-8")
                Loop needed - 1 {
                    NumPut("UChar", NumGet(encoded, A_Index - 1, "UChar"), out, written)
                    written += 1
                    byteCount += 1
                }
            }
            if (!byteCount) {
                NumPut("UChar", Ord("?"), out, written)
                written += 1
            }
            i += 1
        }
    }

    return StrGet(out.Ptr, written, "UTF-8")
}

IsUrlHexDigit(char) {
    return char ~= "^[0-9A-Fa-f]$"
}
