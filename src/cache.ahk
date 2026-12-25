TrimCacheToLimit(cacheKeys, cacheMap, limit) {
    while (cacheKeys.Length > limit) {
        cacheKey := cacheKeys.RemoveAt(1)
        if (cacheMap.Has(cacheKey))
            cacheMap.Delete(cacheKey)
    }
}

CollectMenuEntries(folderPath) {

    profileTick := ProfileStart()
    EnsureMenuEntryDiskCacheLoaded()
    cacheKey := GetMenuEntryCacheKey(folderPath)
    baseSignature := GetFileSignature(folderPath)

    changed := FolderChanged(cacheKey, folderPath)
    if (!changed && baseSignature && HFE_CACHE.MenuEntryCache.Has(cacheKey)) {
        cached := HFE_CACHE.MenuEntryCache[cacheKey]
        if (cached.BaseSignature && cached.BaseSignature = baseSignature)
            return ProfileReturn("menu.collect", profileTick, cached.Entries, "hit")
    }

    if (changed && HFE_CACHE.MenuEntryCache.Has(cacheKey))
        HFE_CACHE.MenuEntryCache[cacheKey].BaseSignature := ""
    scanned := ReadMenuEntriesWithSignature(folderPath)
    signature := BuildMenuEntrySignature(baseSignature, scanned.ContentSignature)
    entries := scanned.Entries
    if (signature && !entries.ReadError)
        RememberMenuEntries(cacheKey, signature, entries, baseSignature)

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
        Loop Files folderPath "\*", "DF" {
            if (HasHiddenOrSystemAttrib(A_LoopFileAttrib))
                continue

            if (InStr(A_LoopFileAttrib, "D")) {
                folderCount += 1
                hash := UpdateMenuEntrySignatureHash(hash, "D", A_LoopFileName)
                folders.Push({ Name: A_LoopFileName, Path: A_LoopFileFullPath })
            } else {
                fileCount += 1
                hash := UpdateMenuEntrySignatureHash(hash, "F", A_LoopFileName)
                files.Push({ Name: A_LoopFileName, Path: A_LoopFileFullPath })
            }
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

GetMenuEntryCacheKey(folderPath) {
    cacheKey := NormalizePathForCompare(folderPath)
    return cacheKey ? cacheKey : folderPath
}

RememberMenuEntries(cacheKey, signature, entries, baseSignature := "") {
    RememberMenuEntriesInMemory(cacheKey, signature, entries, baseSignature)
    ScheduleMenuEntryDiskCacheFlush()
}

RememberMenuEntriesInMemory(cacheKey, signature, entries, baseSignature := "") {

    if (!cacheKey)
        return

    if (!HFE_CACHE.MenuEntryCache.Has(cacheKey))
        HFE_CACHE.MenuEntryCacheKeys.Push(cacheKey)

    HFE_CACHE.MenuEntryCache[cacheKey] := { Signature: signature, Entries: entries, BaseSignature: baseSignature }
    TrimMenuEntryCache()
}

TrimMenuEntryCache() {

    TrimCacheToLimit(HFE_CACHE.MenuEntryCacheKeys, HFE_CACHE.MenuEntryCache, HFE_CFG.MENU_ENTRY_CACHE_LIMIT)
}

EnsureMenuEntryDiskCacheLoaded() {

    if (HFE_CACHE.MenuEntryDiskCacheLoaded)
        return

    HFE_CACHE.MenuEntryDiskCacheLoaded := true
    LoadMenuEntryDiskCache()
}

LoadMenuEntryDiskCache() {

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
    currentBaseSignature := ""
    currentEntries := false
    Loop Parse text, "`n", "`r" {
        line := A_LoopField
        if (A_Index = 1) {
            line := StrReplace(line, Chr(0xFEFF))
            if (line != HFE_CFG.MENU_ENTRY_DISK_CACHE_VERSION)
                return
            continue
        }

        if (!line)
            continue

        fields := StrSplit(line, "`t")
        marker := fields.Length >= 1 ? fields[1] : ""
        if (marker = "FOLDER") {
            RememberLoadedMenuEntryCacheRecord(currentKey, currentSignature, currentEntries, currentBaseSignature)
            currentKey := fields.Length >= 2 ? DecodeCacheField(fields[2]) : ""
            currentSignature := fields.Length >= 3 ? DecodeCacheField(fields[3]) : ""
            currentBaseSignature := fields.Length >= 4 ? DecodeCacheField(fields[4]) : ""
            currentEntries := { Folders: [], Files: [], ReadError: false }
            continue
        }

        if (marker = "END") {
            RememberLoadedMenuEntryCacheRecord(currentKey, currentSignature, currentEntries, currentBaseSignature)
            currentKey := ""
            currentSignature := ""
            currentBaseSignature := ""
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

    RememberLoadedMenuEntryCacheRecord(currentKey, currentSignature, currentEntries, currentBaseSignature)
}

RememberLoadedMenuEntryCacheRecord(cacheKey, signature, entries, baseSignature := "") {
    if (!cacheKey || !signature || !entries || entries.ReadError)
        return

    RememberMenuEntriesInMemory(cacheKey, signature, entries, baseSignature)
}

ScheduleMenuEntryDiskCacheFlush() {

    HFE_CACHE.MenuEntryDiskCacheDirty := true
    SetTimer FlushMenuEntryDiskCache, -HFE_CFG.MENU_ENTRY_DISK_CACHE_WRITE_DELAY_MS
}

FlushMenuEntryDiskCache(*) {

    if (!HFE_CACHE.MenuEntryDiskCacheDirty)
        return

    cacheDir := GetMenuEntryDiskCacheDir()
    cacheFile := GetMenuEntryDiskCachePath()
    try DirCreate cacheDir

    cacheText := HFE_CFG.MENU_ENTRY_DISK_CACHE_VERSION "`n"
    for cacheKey in HFE_CACHE.MenuEntryCacheKeys {
        if (!HFE_CACHE.MenuEntryCache.Has(cacheKey))
            continue

        cached := HFE_CACHE.MenuEntryCache[cacheKey]
        if (!cached.HasOwnProp("Entries") || !cached.HasOwnProp("Signature") || !cached.Signature)
            continue
        if (cached.Entries.ReadError)
            continue

        cacheText .= "FOLDER`t" EncodeCacheField(cacheKey) "`t" EncodeCacheField(cached.Signature) "`t" EncodeCacheField(cached.BaseSignature) "`n"
        for entry in cached.Entries.Folders
            cacheText .= "D`t" EncodeCacheField(entry.Name) "`t" EncodeCacheField(entry.Path) "`n"
        for entry in cached.Entries.Files
            cacheText .= "F`t" EncodeCacheField(entry.Name) "`t" EncodeCacheField(entry.Path) "`n"
        cacheText .= "END`n"
    }

    if (WriteAtomicCacheFile(cacheFile, cacheText))
        HFE_CACHE.MenuEntryDiskCacheDirty := false
}

WriteAtomicCacheFile(cacheFile, content, encoding := "UTF-8-RAW") {
    tempFile := cacheFile "." GetOwnPid() ".tmp"
    try FileDelete tempFile

    try {
        FileAppend content, tempFile, encoding
        FileMove tempFile, cacheFile, 1
        return true
    } catch {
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

QueueCachedShortcutIconWarmups() {

    EnsureShortcutIconPathDiskCacheLoaded()

    for cacheKey in HFE_CACHE.ShortcutIconPathCacheKeys {
        if (!HFE_CACHE.ShortcutIconPathCache.Has(cacheKey))
            continue

        path := HFE_CACHE.ShortcutIconPathCache[cacheKey].Path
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

    cacheKey := GetShortcutIconPathCacheKey(path)
    if (!cacheKey)
        return false

    changed := false
    if (!HFE_CACHE.ShortcutIconPathCache.Has(cacheKey)) {
        HFE_CACHE.ShortcutIconPathCacheKeys.Push(cacheKey)
        changed := true
    } else if (HFE_CACHE.ShortcutIconPathCache[cacheKey].Path != path) {
        changed := true
    }

    HFE_CACHE.ShortcutIconPathCache[cacheKey] := { Path: path }
    TrimShortcutIconPathCache()
    return changed
}

TrimShortcutIconPathCache() {

    TrimCacheToLimit(HFE_CACHE.ShortcutIconPathCacheKeys, HFE_CACHE.ShortcutIconPathCache, HFE_CFG.SHORTCUT_ICON_PATH_CACHE_LIMIT)
}

GetShortcutIconPathCacheKey(path) {
    cacheKey := NormalizePathForCompare(path)
    return cacheKey ? cacheKey : StrLower(path)
}

IsShortcutIconPath(path) {
    return path && IsShortcutIconExt(GetFileExtensionWithDot(path)) && FileExist(path)
}

EnsureShortcutIconPathDiskCacheLoaded() {

    if (HFE_CACHE.ShortcutIconPathDiskCacheLoaded)
        return

    HFE_CACHE.ShortcutIconPathDiskCacheLoaded := true
    LoadShortcutIconPathDiskCache()
}

LoadShortcutIconPathDiskCache() {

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
            if (line != HFE_CFG.SHORTCUT_ICON_PATH_CACHE_VERSION)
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

    HFE_CACHE.ShortcutIconPathDiskCacheDirty := true
    SetTimer FlushShortcutIconPathDiskCache, -HFE_CFG.SHORTCUT_ICON_PATH_CACHE_WRITE_DELAY_MS
}

FlushShortcutIconPathDiskCache(*) {

    if (!HFE_CACHE.ShortcutIconPathDiskCacheDirty)
        return

    cacheDir := GetMenuEntryDiskCacheDir()
    cacheFile := GetShortcutIconPathDiskCachePath()
    try DirCreate cacheDir

    cacheText := HFE_CFG.SHORTCUT_ICON_PATH_CACHE_VERSION "`n"
    for cacheKey in HFE_CACHE.ShortcutIconPathCacheKeys {
        if (!HFE_CACHE.ShortcutIconPathCache.Has(cacheKey))
            continue

        path := HFE_CACHE.ShortcutIconPathCache[cacheKey].Path
        if (!IsShortcutIconPath(path))
            continue

        cacheText .= "PATH`t" EncodeCacheField(path) "`n"
    }

    if (WriteAtomicCacheFile(cacheFile, cacheText))
        HFE_CACHE.ShortcutIconPathDiskCacheDirty := false
}

GetShortcutIconPathDiskCachePath() {
    return GetMenuEntryDiskCacheDir() "\shortcut-icon-paths.tsv"
}
