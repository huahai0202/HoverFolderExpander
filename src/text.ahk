TrayText(key) {
    chinese := IsChineseSystemLanguage()

    switch key {
        case "enabled":
            return chinese ? "启用" : "Enabled"
        case "startup":
            return chinese ? "开机自启" : "Start with Windows"
        case "infotips":
            return chinese ? "资源管理器提示" : "Explorer InfoTips"
        case "quicklookAvailable":
            return chinese ? "QuickLook：可用" : "QuickLook: Available"
        case "quicklookMissing":
            return chinese ? "QuickLook：不可用" : "QuickLook: Missing"
        case "openCache":
            return chinese ? "打开菜单缓存文件" : "Open menu cache file"
        case "openIconPathCache":
            return chinese ? "打开图标路径缓存" : "Open icon path cache"
        case "reload":
            return chinese ? "重新加载" : "Reload"
        case "exit":
            return chinese ? "退出" : "Exit"
    }

    return key
}

MenuText(key, params*) {
    chinese := IsChineseSystemLanguage()

    switch key {
        case "openFolder":
            return chinese ? "打开此文件夹" : "Open this folder"
        case "readError":
            return chinese ? "无法读取此文件夹" : "Unable to read this folder"
        case "page":
            return chinese ? "第 " params[1] " / " params[2] " 页" : "Page " params[1] " / " params[2]
        case "nextPage":
            return chinese ? "下一页(&N)" : "&Next page"
        case "empty":
            return chinese ? "空" : "Empty"
        case "loading":
            return chinese ? "正在加载..." : "Loading..."
        case "search":
            return chinese ? "搜索..." : "Search..."
        case "searchTitle":
            return chinese ? "Hover Folder 搜索" : "Hover Folder Search"
        case "searchName":
            return chinese ? "名称" : "Name"
        case "searchType":
            return chinese ? "类型" : "Type"
        case "searchRelativePath":
            return chinese ? "相对路径" : "Relative path"
        case "searchOpen":
            return chinese ? "打开" : "Open"
        case "searchFolder":
            return chinese ? "文件夹" : "Folder"
        case "searchFile":
            return chinese ? "文件" : "File"
        case "searchStatus":
            return chinese ? "显示 " params[1] " 项，已扫描 " params[2] " 项" : params[1] " shown, " params[2] " scanned"
        case "searchStatusEverything":
            return chinese ? "显示 " params[1] " 项，Everything 返回 " params[2] " 项" : params[1] " shown, " params[2] " from Everything"
        case "searchStatusLimit":
            return chinese ? "，已到上限" : ", limit reached"
        case "searchStatusScanning":
            return chinese ? "，正在扫描..." : ", scanning..."
        case "searchStatusComplete":
            return chinese ? "，完成" : ", complete"
        case "searchStatusSearching":
            return chinese ? "，Everything 查询中..." : ", querying Everything..."
        case "searchStatusStartingEverything":
            return chinese ? "，正在启动 Everything..." : ", starting Everything..."
        case "searchStatusFallback":
            detail := params.Length >= 1 && params[1] ? "（" params[1] "）" : ""
            return chinese ? "，Everything 不可用，使用兜底扫描..." detail : ", Everything unavailable, fallback scanning..." detail
        case "searchStatusEverythingFailed":
            detail := params.Length >= 1 && params[1] ? "（" params[1] "）" : ""
            return chinese ? "，Everything 查询失败" detail : ", Everything query failed" detail
        case "searchErrorEsMissing":
            return chinese ? "未找到 es.exe" : "es.exe not found"
        case "searchErrorEverythingExeMissing":
            return chinese ? "未找到 Everything.exe" : "Everything.exe not found"
        case "searchErrorEverythingStartFailed":
            return chinese ? "Everything 启动失败" : "Everything start failed"
        case "searchErrorIpcNotFound":
            return chinese ? "Everything IPC 未找到" : "Everything IPC not found"
        case "searchErrorExitCode":
            return chinese ? "ES 退出码 " params[1] : "ES exit code " params[1]
        case "searchErrorNoOutput":
            return chinese ? "ES 未生成结果文件" : "ES did not write output"
        case "searchErrorRunFailed":
            return chinese ? "ES 启动失败" : "ES launch failed"
    }

    return key
}

IsChineseSystemLanguage() {
    static cached := ""
    if (cached = "")
        cached := RegExMatch(A_Language, "i)^(0004|0404|0804|0C04|1004|1404)$") ? "Y" : "N"
    return cached = "Y"
}
