OpenPendingSearchWindow(*) {

    rootPath := HFE_SEARCH.PendingRootPath
    HFE_SEARCH.PendingRootPath := ""
    if (!rootPath || !DirExist(rootPath))
        return

    OpenSearchWindow(rootPath)
}

OpenSearchWindow(rootPath) {

    CloseSearchWindow()
    HFE_SEARCH.RootPath := rootPath
    HFE_SEARCH.LastSearchError := ""
    HFE_SEARCH.Items := []
    HFE_SEARCH.PendingDirs := []
    HFE_SEARCH.ScannedCount := 0
    HFE_SEARCH.Finished := false
    HFE_SEARCH.Active := true
    HFE_SEARCH.SearchBackend := "everything"
    HFE_SEARCH.RowPathByIndex := Map()

    searchGui := Gui("+AlwaysOnTop +Resize", MenuText("searchTitle"))
    searchGui.MarginX := 10
    searchGui.MarginY := 10
    searchGui.OnEvent("Close", (*) => CloseSearchWindow())
    searchGui.OnEvent("Escape", (*) => CloseSearchWindow())
    searchGui.OnEvent("Size", SearchGuiSizeChanged)

    edit := searchGui.Add("Edit", "vSearchQuery")
    edit.OnEvent("Change", SearchQueryChanged)
    listView := searchGui.Add("ListView", "AltSubmit", [MenuText("searchName"), MenuText("searchType"), MenuText("searchRelativePath")])
    listView.OnEvent("DoubleClick", SearchOpenSelected)
    try listView.OnEvent("ItemFocus", SearchSelectionChanged)
    try listView.OnEvent("Click", SearchSelectionChanged)
    statusText := searchGui.Add("Text", "", "")
    openButton := searchGui.Add("Button", "Disabled Default", MenuText("searchOpen"))
    openButton.OnEvent("Click", SearchOpenSelected)

    HFE_SEARCH.Gui := searchGui
    HFE_SEARCH.Edit := edit
    HFE_SEARCH.ListView := listView
    HFE_SEARCH.StatusText := statusText
    HFE_SEARCH.OpenButton := openButton
    HFE_SEARCH.LayoutReady := true

    searchGui.Show("w" HFE_CFG.SEARCH_WINDOW_DEFAULT_W " h" HFE_CFG.SEARCH_WINDOW_DEFAULT_H)
    ApplySearchWindowLayout(HFE_CFG.SEARCH_WINDOW_DEFAULT_W, HFE_CFG.SEARCH_WINDOW_DEFAULT_H)
    edit.Focus()
    QueueEverythingSearch()
}

SearchGuiSizeChanged(guiObj, minMax, width, height) {

    if (!HFE_SEARCH.LayoutReady)
        return

    if (width < HFE_CFG.SEARCH_WINDOW_MIN_W || height < HFE_CFG.SEARCH_WINDOW_MIN_H) {
        width := Max(width, HFE_CFG.SEARCH_WINDOW_MIN_W)
        height := Max(height, HFE_CFG.SEARCH_WINDOW_MIN_H)
        try guiObj.Show("w" width " h" height)
    }

    ApplySearchWindowLayout(width, height)
}

ApplySearchWindowLayout(width, height) {

    margin := HFE_CFG.SEARCH_WINDOW_MARGIN
    footerH := HFE_CFG.SEARCH_WINDOW_FOOTER_H
    buttonW := HFE_CFG.SEARCH_OPEN_BUTTON_W
    buttonH := HFE_CFG.SEARCH_OPEN_BUTTON_H
    contentW := Max(240, width - margin * 2)
    editH := 24
    listY := margin + editH + 10
    listH := Max(120, height - listY - footerH - margin)
    footerY := listY + listH + 10

    HFE_SEARCH.Edit.Move(margin, margin, contentW, editH)
    HFE_SEARCH.ListView.Move(margin, listY, contentW, listH)
    HFE_SEARCH.StatusText.Move(margin, footerY + 5, Max(120, contentW - buttonW - 16), buttonH)
    HFE_SEARCH.OpenButton.Move(width - margin - buttonW, footerY, buttonW, buttonH)
    HFE_SEARCH.ListWidth := contentW
    UpdateSearchListColumns(contentW)
}

UpdateSearchListColumns(width) {

    nameW := Max(160, Round(width * 0.28))
    typeW := 84
    pathW := Max(220, width - nameW - typeW - 36)
    HFE_SEARCH.ListView.ModifyCol(1, nameW)
    HFE_SEARCH.ListView.ModifyCol(2, typeW)
    HFE_SEARCH.ListView.ModifyCol(3, pathW)
}

CloseSearchWindow(*) {

    SetTimer SearchScanStep, 0
    SetTimer RunQueuedEverythingSearch, 0
    if (HFE_SEARCH.Gui) {
        try HFE_SEARCH.Gui.Destroy()
    }

    HFE_SEARCH.Gui := 0
    HFE_SEARCH.Edit := 0
    HFE_SEARCH.ListView := 0
    HFE_SEARCH.StatusText := 0
    HFE_SEARCH.OpenButton := 0
    HFE_SEARCH.LayoutReady := false
    HFE_SEARCH.ListWidth := 0
    HFE_SEARCH.RootPath := ""
    HFE_SEARCH.PendingRootPath := ""
    HFE_SEARCH.LastSearchError := ""
    HFE_SEARCH.Items := []
    HFE_SEARCH.PendingDirs := []
    HFE_SEARCH.ScannedCount := 0
    HFE_SEARCH.Finished := false
    HFE_SEARCH.Active := false
    HFE_SEARCH.SearchBackend := ""
    HFE_SEARCH.RowPathByIndex := Map()
}

SearchQueryChanged(*) {
    QueueEverythingSearch()
}

SearchSelectionChanged(*) {
    UpdateSearchOpenButton()
}

QueueEverythingSearch() {

    if (!HFE_SEARCH.Active)
        return

    HFE_SEARCH.Finished := false
    UpdateSearchStatus(0, MenuText("searchStatusSearching"))
    SetTimer RunQueuedEverythingSearch, -HFE_CFG.SEARCH_QUERY_DELAY_MS
}

RunQueuedEverythingSearch(*) {

    if (!HFE_SEARCH.Active)
        return

    result := QueryEverythingSearch()
    if (result.Success) {
        HFE_SEARCH.Items := result.Items
        HFE_SEARCH.PendingDirs := []
        HFE_SEARCH.ScannedCount := result.ScannedCount
        HFE_SEARCH.Finished := true
        UpdateSearchResults()
        return
    }

    ShowEverythingSearchFailure()
}

StartFallbackSearch() {

    HFE_SEARCH.Items := []
    HFE_SEARCH.PendingDirs := [HFE_SEARCH.RootPath]
    HFE_SEARCH.ScannedCount := 0
    HFE_SEARCH.Finished := false
    HFE_SEARCH.SearchBackend := "fallback"
    UpdateSearchResults(MenuText("searchStatusFallback", HFE_SEARCH.LastSearchError))
    SetTimer SearchScanStep, -1
}

ShowEverythingSearchFailure() {

    HFE_SEARCH.Items := []
    HFE_SEARCH.PendingDirs := []
    HFE_SEARCH.ScannedCount := 0
    HFE_SEARCH.Finished := true
    HFE_SEARCH.SearchBackend := "everything"
    UpdateSearchResults(MenuText("searchStatusEverythingFailed", HFE_SEARCH.LastSearchError))
}

QueryEverythingSearch() {

    esPath := GetEverythingEsPath()
    if (!esPath) {
        HFE_SEARCH.LastSearchError := MenuText("searchErrorEsMissing")
        return { Success: false, Items: [], ScannedCount: 0 }
    }

    queryText := Trim(HFE_SEARCH.Edit.Text)
    result := RunEverythingQuery(esPath, queryText)
    if (result.Success || result.ExitCode != 8)
        return result

    if (!StartEverythingForSearch())
        return result

    waitUntil := A_TickCount + HFE_CFG.EVERYTHING_START_WAIT_MS
    while (A_TickCount < waitUntil && HFE_SEARCH.Active) {
        Sleep HFE_CFG.EVERYTHING_START_RETRY_MS
        result := RunEverythingQuery(esPath, queryText)
        if (result.Success || result.ExitCode != 8)
            return result
    }

    HFE_SEARCH.LastSearchError := MenuText("searchErrorIpcNotFound")
    return { Success: false, Items: [], ScannedCount: 0, ExitCode: 8 }
}

RunEverythingQuery(esPath, queryText) {

    outputPath := GetEverythingSearchOutputPath()
    try FileDelete outputPath

    args := BuildEverythingEsArgs(esPath, outputPath, HFE_SEARCH.RootPath, queryText)
    try {
        exitCode := RunWait(args, , "Hide")
        if (exitCode != 0) {
            HFE_SEARCH.LastSearchError := GetEverythingExitErrorText(exitCode)
            return { Success: false, Items: [], ScannedCount: 0, ExitCode: exitCode }
        }
        if (!FileExist(outputPath)) {
            HFE_SEARCH.LastSearchError := MenuText("searchErrorNoOutput")
            return { Success: false, Items: [], ScannedCount: 0, ExitCode: -1 }
        }

        result := ReadEverythingSearchOutput(outputPath)
        result.ExitCode := 0
        return result
    } catch {
        HFE_SEARCH.LastSearchError := MenuText("searchErrorRunFailed")
        return { Success: false, Items: [], ScannedCount: 0, ExitCode: -1 }
    } finally {
        try FileDelete outputPath
    }
}

StartEverythingForSearch() {
    if (!FileExist(HFE_CFG.EVERYTHING_EXE)) {
        HFE_SEARCH.LastSearchError := MenuText("searchErrorEverythingExeMissing")
        return false
    }

    UpdateSearchStatus(0, MenuText("searchStatusStartingEverything"))
    try {
        Run QuoteCommandArg(HFE_CFG.EVERYTHING_EXE) " -instance " QuoteCommandArg(HFE_CFG.EVERYTHING_INSTANCE_NAME) " -startup", , "Hide"
        return true
    } catch {
        HFE_SEARCH.LastSearchError := MenuText("searchErrorEverythingStartFailed")
        return false
    }
}

GetEverythingExitErrorText(exitCode) {
    if (exitCode = 8)
        return MenuText("searchErrorIpcNotFound")
    return MenuText("searchErrorExitCode", exitCode)
}

GetEverythingEsPath() {
    if (FileExist(HFE_CFG.EVERYTHING_ES_EXE))
        return HFE_CFG.EVERYTHING_ES_EXE
    if (FileExist(HFE_CFG.EVERYTHING_ES_FALLBACK_EXE))
        return HFE_CFG.EVERYTHING_ES_FALLBACK_EXE
    return ""
}

GetEverythingSearchOutputPath() {
    return A_Temp "\HoverFolderExpander.everything." GetOwnPid() ".txt"
}

BuildEverythingEsArgs(esPath, outputPath, rootPath, queryText) {
    command := QuoteCommandArg(esPath)
        . " -instance " QuoteCommandArg(HFE_CFG.EVERYTHING_INSTANCE_NAME)
        . " -timeout " HFE_CFG.SEARCH_EVERYTHING_TIMEOUT_MS
        . " -sort path"
        . " -path " QuoteCommandArg(TrimTrailingPathSeparators(rootPath) "\")
        . " /a-h-s"
        . " -export-txt " QuoteCommandArg(outputPath)
        . " -utf8-bom"
        . " -no-folder-append-path-separator"

    if (queryText)
        command .= " " QuoteCommandArg(queryText)

    return command
}

ReadEverythingSearchOutput(outputPath) {
    items := []
    scannedCount := 0
    rootKey := NormalizeSearchRootForCompare(HFE_SEARCH.RootPath)
    text := FileRead(outputPath, "UTF-8")
    Loop Parse text, "`n", "`r" {
        itemPath := Trim(A_LoopField)
        if (!itemPath)
            continue

        scannedCount += 1
        if (!IsPathInsideSearchRoot(itemPath, rootKey))
            continue

        if (IsHiddenOrSystem(itemPath))
            continue

        isFolder := DirExist(itemPath) ? true : false
        AddSearchItemTo(items, itemPath, isFolder)
    }

    return { Success: true, Items: items, ScannedCount: scannedCount }
}

NormalizeSearchRootForCompare(rootPath) {
    root := NormalizePathForCompare(rootPath)
    if (root && SubStr(root, StrLen(root), 1) != "\")
        root .= "\"
    return root
}

IsPathInsideSearchRoot(path, rootKey) {
    pathKey := NormalizePathForCompare(path)
    return rootKey && SubStr(pathKey, 1, StrLen(rootKey)) = rootKey
}

SearchScanStep(*) {

    if (!HFE_SEARCH.Active)
        return

    dirsProcessed := 0
    while (HFE_SEARCH.PendingDirs.Length && dirsProcessed < HFE_CFG.SEARCH_SCAN_DIRS_PER_STEP && HFE_SEARCH.ScannedCount < HFE_CFG.SEARCH_SCAN_LIMIT) {
        dirPath := HFE_SEARCH.PendingDirs.RemoveAt(1)
        dirsProcessed += 1
        ScanSearchDirectory(dirPath)
    }

    if (!HFE_SEARCH.PendingDirs.Length || HFE_SEARCH.ScannedCount >= HFE_CFG.SEARCH_SCAN_LIMIT) {
        HFE_SEARCH.Finished := true
        UpdateSearchResults()
        return
    }

    UpdateSearchResults()
    SetTimer SearchScanStep, -HFE_CFG.SEARCH_SCAN_STEP_MS
}

ScanSearchDirectory(dirPath) {

    try {
        Loop Files dirPath "\*", "D" {
            if (HFE_SEARCH.ScannedCount >= HFE_CFG.SEARCH_SCAN_LIMIT)
                return
            if (HasHiddenOrSystemAttrib(A_LoopFileAttrib))
                continue

            HFE_SEARCH.ScannedCount += 1
            AddSearchItem(A_LoopFileFullPath, true)
            HFE_SEARCH.PendingDirs.Push(A_LoopFileFullPath)
        }

        Loop Files dirPath "\*", "F" {
            if (HFE_SEARCH.ScannedCount >= HFE_CFG.SEARCH_SCAN_LIMIT)
                return
            if (HasHiddenOrSystemAttrib(A_LoopFileAttrib))
                continue

            HFE_SEARCH.ScannedCount += 1
            AddSearchItem(A_LoopFileFullPath, false)
        }
    }
}

AddSearchItem(path, isFolder) {
    AddSearchItemTo(HFE_SEARCH.Items, path, isFolder)
}

AddSearchItemTo(items, path, isFolder) {
    SplitPath(path, &name)
    items.Push({
        Name: name,
        Path: path,
        Type: isFolder ? MenuText("searchFolder") : MenuText("searchFile"),
        RelativePath: GetSearchRelativePath(path)
    })
}

GetSearchRelativePath(path) {

    root := TrimTrailingPathSeparators(HFE_SEARCH.RootPath)
    if (SubStr(path, 1, StrLen(root)) = root) {
        rel := SubStr(path, StrLen(root) + 1)
        if (SubStr(rel, 1, 1) = "\")
            rel := SubStr(rel, 2)
        return rel
    }

    return path
}

UpdateSearchResults(statusSuffix := "") {

    if (!HFE_SEARCH.Active || !HFE_SEARCH.ListView)
        return

    query := StrLower(Trim(HFE_SEARCH.Edit.Text))
    listView := HFE_SEARCH.ListView
    selectedPath := GetSelectedSearchPath()
    listView.Delete()
    HFE_SEARCH.RowPathByIndex := Map()

    added := 0
    selectedRow := 0
    for item in HFE_SEARCH.Items {
        if (HFE_SEARCH.PendingDirs.Length && query && !SearchItemMatches(item, query))
            continue

        added += 1
        row := listView.Add("", item.Name, item.Type, item.RelativePath)
        HFE_SEARCH.RowPathByIndex[row] := item.Path
        if (selectedPath && item.Path = selectedPath)
            selectedRow := row
        if (ShouldLimitSearchResults() && added >= HFE_CFG.SEARCH_RESULT_LIMIT)
            break
    }

    if (!selectedRow && added)
        selectedRow := 1
    if (selectedRow)
        listView.Modify(selectedRow, "Select Focus")

    UpdateSearchListColumns(HFE_SEARCH.ListWidth ? HFE_SEARCH.ListWidth : HFE_CFG.SEARCH_WINDOW_DEFAULT_W - HFE_CFG.SEARCH_WINDOW_MARGIN * 2)
    UpdateSearchStatus(added, statusSuffix)
    UpdateSearchOpenButton()
}

ShouldLimitSearchResults() {
    return HFE_SEARCH.SearchBackend != "everything"
}

SearchItemMatches(item, query) {
    name := StrLower(item.Name)
    rel := StrLower(item.RelativePath)
    return InStr(name, query) || InStr(rel, query)
}

UpdateSearchStatus(visibleCount, suffix := "") {

    if (!HFE_SEARCH.StatusText)
        return

    statusKey := HFE_SEARCH.SearchBackend = "everything" ? "searchStatusEverything" : "searchStatus"
    status := MenuText(statusKey, visibleCount, HFE_SEARCH.ScannedCount)
    if (suffix)
        status .= suffix
    else if (ShouldShowSearchLimitReached())
        status .= MenuText("searchStatusLimit")
    else if (!HFE_SEARCH.Finished)
        status .= MenuText("searchStatusScanning")
    else
        status .= MenuText("searchStatusComplete")
    HFE_SEARCH.StatusText.Text := status
}

ShouldShowSearchLimitReached() {
    return HFE_SEARCH.SearchBackend != "everything" && HFE_SEARCH.ScannedCount >= HFE_CFG.SEARCH_SCAN_LIMIT
}

UpdateSearchOpenButton() {
    if (!HFE_SEARCH.OpenButton || !HFE_SEARCH.ListView)
        return

    if (GetSelectedSearchPath())
        HFE_SEARCH.OpenButton.Opt("-Disabled")
    else
        HFE_SEARCH.OpenButton.Opt("+Disabled")
}

GetSelectedSearchPath() {

    if (!HFE_SEARCH.ListView)
        return ""

    row := HFE_SEARCH.ListView.GetNext()
    if (!row || !HFE_SEARCH.RowPathByIndex.Has(row))
        return ""

    return HFE_SEARCH.RowPathByIndex[row]
}

SearchOpenSelected(*) {

    path := GetSelectedSearchPath()
    if (!path)
        return

    CloseSearchWindow()
    OpenPath(path)
}
