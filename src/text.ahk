TrayText(key) {
    chinese := IsChineseSystemLanguage()

    switch key {
        case "enabled":
            return chinese ? "启用悬停展开" : "Enable hover"
        case "startup":
            return chinese ? "开机自启" : "Start with Windows"
        case "infotips":
            return chinese ? "资源管理器提示" : "Explorer InfoTips"
        case "quicklookAvailable":
            return chinese ? "QuickLook 空格预览" : "QuickLook preview"
        case "quicklookMissing":
            return chinese ? "QuickLook：不可用" : "QuickLook: Missing"
        case "openCache":
            return chinese ? "打开菜单缓存文件" : "Open menu cache file"
        case "openIconPathCache":
            return chinese ? "打开图标路径缓存" : "Open icon path cache"
        case "diagnostics":
            return chinese ? "诊断信息" : "Diagnostics"
        case "startupFailed":
            return chinese ? "开机自启设置失败" : "Start with Windows failed"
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
    }

    return key
}

IsChineseSystemLanguage() {
    static cached := ""
    if (cached = "")
        cached := RegExMatch(A_Language, "i)^(0004|0404|0804|0C04|1004|1404)$") ? "Y" : "N"
    return cached = "Y"
}
