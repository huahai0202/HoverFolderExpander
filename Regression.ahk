#Requires AutoHotkey v2.0
#Include HoverFolderExpander.ahk

Check(value, description) {
    if !value
        throw Error(description)
    FileAppend "PASS " description "`n", "*"
}

HFE_CFG.PREF_FILE := A_Temp "\HFE-test-" GetOwnPid() ".ini"
HFE_CACHE.MenuEntryDiskCacheLoaded := true
HFE_CACHE.ShortcutIconPathDiskCacheLoaded := true
try {
    LoadPreferences()
    Check(HFE_STATE.Enabled && HFE_CFG.HOVER_MS = 220, "defaults")
    Check(!HoverReady("X", 0, 0, 100) && !HoverReady("X", 12, 0, 320)
        && !HoverReady("X", 14, 0, 510) && HoverReady("X", 14, 0, 540), "motion and dwell")
    Check(CompareNames("file2", "file10") < 0, "natural order")
    Check(MakeMenuLabel("12345678901😀abcdefghijklm😀12345678901") = "12345678901…12345678901", "surrogate-safe truncation")
    SetupTray()
    HFE_STATE.QuickLookAvailable := true
    UpdateQuickLookTrayStatus()
    ToggleQuickLook()
    LoadPreferences()
    Check(!HFE_STATE.QuickLookEnabled, "QuickLook toggle")
    TogglePause()
    Check(HFE_STATE.Paused, "pause")
    ResumeHover()
    Check(!HFE_STATE.Paused, "resume")
    OpenPreferences(true)
    panel := HFE_STATE.Settings
    panel["HOVER_MS"].Value := "345"
    panel["Skip"].Value := 1
    PutRule(panel,"C:\测试=目录")
    PutRule(panel,"D:\Demo")
    panel["Skip"].Value := 0
    panel["Delay"].Value := 555
    panel["Order"].Choose(3)
    PutRule(panel,"D:\Project")
    SavePreferences(panel)
    Check(HFE_CFG.HOVER_MS = 345 && HFE_STATE.Excluded.Has("c:\测试=目录") && HFE_STATE.Excluded.Count = 2, "settings round trip")
    Check(HFE_STATE.Rules["d:\project"].Delay = 555 && HFE_STATE.Rules["d:\project"].Sort = 3, "per-folder settings")
    Check(!HoverReady("D:\Project",1,1,1000) && !HoverReady("D:\Project",1,1,1400) && HoverReady("D:\Project",1,1,1555), "per-folder delay")
    OpenPreferences(true)
    panel := HFE_STATE.Settings
    panel["SMAX_ITEMS_PER_MENU"].Value := 31
    SyncField(panel,"MAX_ITEMS_PER_MENU",true)
    Check(panel["MAX_ITEMS_PER_MENU"].Value = 31, "slider edit sync")
    panel["MENU_LABEL_MAX_WIDTH"].Value := 20
    SyncField(panel,"MENU_LABEL_MAX_WIDTH",false)
    Check(panel["SMENU_LABEL_MAX_WIDTH"].Value = 20 && InStr(panel["Preview"].Text,"…"), "live preview")
    DropRules(panel,0,[A_ScriptDir])
    Check(panel.DraftRules.Has(NormalizePathForCompare(A_ScriptDir)), "drop folder")
    ResetDraft(panel)
    Check(!panel.DraftRules.Count && !panel.DraftPaths.Count && panel["HOVER_MS"].Value = 220, "reset draft")
    ClosePreferences(panel)
    Check(HFE_STATE.Rules.Count = 1 && HFE_CFG.HOVER_MS = 345, "cancel draft")
    Check(InitChannel(GetOwnPid()), "open IPC")
    Loop 100 {
        WriteWatcherState("D:\目录" A_Index,{Left:-340,Right:1,Top:-60,Bottom:70})
        state := ReadWatcherState()
        if (!state || state.Path != "D:\目录" A_Index || state.OwnerHwnd != A_ScriptHwnd || state.Rect.Left != -340)
            throw Error("IPC data")
        ClearWatcherState()
        if ReadWatcherState()
            throw Error("IPC reset")
    }
    CloseChannel()
    Check(true,"100 publish and reset cycles")
    Check(PageCapacity({Bottom:720,Top:0,Row:30}) = 18, "fit work area")
    Check(TowardEdge(15,20,{X:0,Y:5},100,50,150) && !TowardEdge(-15,20,{X:0,Y:5},100,50,150), "diagonal direction")
    HFE_CFG.SHOW_EXT := 1
    Check(MakeMenuLabel("Demo.exe") = "Demo.exe", "show extension")
    HFE_CFG.SHOW_EXT := 0
    HFE_STATE.Enabled := false
    SaveTrayPreferences()
    LoadPreferences()
    Check(!HFE_STATE.Enabled && HFE_STATE.Excluded.Count = 2, "enabled persistence")
    names := ["Demo.exe","Demo.lnk","Demo.url","1234567890123_A_123456789.txt","1234567890123_B_123456789.txt",
        MenuText("openFolder"), "A&B.txt","file2","file10","1&","other"]
    entries := {Folders: [], Files: [], ReadError: false}
    for name in names
        entries.Files.Push({Name: name, Path: A_ScriptDir "\" name})
    RememberMenuEntriesInMemory(GetMenuEntryCacheKey(A_ScriptDir), "test", entries, GetFileSignature(A_ScriptDir))
    items := OrderedItems(A_ScriptDir, entries)
    Check(items.Length = names.Length && items[1].Path = entries.Files[1].Path, "all entries in original order")
    Check(!HandleBrowseInput(0x100, 0), "keyboard input passes through")
    RememberRecent("C:\A")
    RememberRecent("C:\B")
    RememberRecent("C:\A")
    LoadPreferences()
    Check(HFE_STATE.Recent.Length = 2 && HFE_STATE.Recent[1] = "C:\A", "recent deduplication")
    ClearRecent()
    Check(!HFE_STATE.Recent.Length, "clear history")
    HFE_CFG.INFO := 0
    HFE_CFG.MAX_ITEMS_PER_MENU := 5
    Loop 3 {
        page := A_Index
        m := CreateFolderMenu(A_ScriptDir, 1, true, page)
        offset := page = 2 ? 6 : 5
        length := page = 3 ? 1 : 5
        Check(DllCall("GetMenuItemCount", "Ptr", m.Handle, "Int") = offset + length, "page " page " count")
        Loop length {
            item := entries.Files[(page - 1) * 5 + A_Index]
            key := MenuPreviewKey("pos", m.Handle, offset + A_Index - 1)
            Check(HFE_MENU.MenuPreviewByKey[key] = item.Path, "position " A_Index)
        }
    }
    Check(HFE_MENU.Tips.Count = 2, "long name tips")
    Check(!HandleBrowseInput(0x204, 0) && !HandleBrowseInput(0x205, 0), "right button passes through")
    DestroyActiveMenuHandles()
    DestroyIconHandleCache()
    HFE_CFG.MENU_ENTRY_DISK_CACHE_WRITE_DELAY_MS := 60000
    dir := A_Temp "\HFE-fixture-" GetOwnPid() "-" A_TickCount
    DirCreate dir
    try {
        FileAppend "abcdef", dir "\large.zzz"
        FileAppend "z", dir "\small.aaa"
        FileSetTime "20230101010000", dir "\large.zzz"
        HFE_MENU.MenuShowing := true
        real := CollectMenuEntries(dir)
        for mode in [2,3,4] {
            HFE_CFG.SORT := mode
            Check(OrderedItems(dir,real)[1].Name = (mode=4 ? "large.zzz" : "small.aaa"),"sort mode " mode)
        }
        HFE_CFG.INFO := 1
        Check(InStr(ItemDetails(dir "\large.zzz","large.zzz"),"6 B"),"file details")
        FileSetAttrib "+H",dir "\small.aaa"
        Sleep 50
        Check(CollectMenuEntries(dir).Files.Length = 1,"directory attribute notification")
    } finally {
        CloseDirectoryWatches()
        try FileDelete dir "\large.zzz"
        try FileDelete dir "\small.aaa"
        try DirDelete dir
    }
    HFE_CACHE.MenuEntryDiskCacheDirty := false
    SetTimer FlushMenuEntryDiskCache, 0
} catch as err {
    FileAppend "FAIL " err.Message " " err.Extra "`n" err.Stack, "*"
    try FileDelete HFE_CFG.PREF_FILE
    ExitApp 1
} finally {
    try FileDelete HFE_CFG.PREF_FILE
}
ExitApp 0
