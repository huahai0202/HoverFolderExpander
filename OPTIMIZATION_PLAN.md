# HoverFolderExpander 代码优化计划

> 基于 2694 行单文件 AutoHotkey v2 代码（`HoverFolderExpander.ahk`）的审查结果。
> 生成日期：2026-06-14

> 当前状态：除 #2 全局变量架构重构外，其余计划项已完成或已通过 profiling 验证收敛。Shell 图标更激进的延迟/后台化优化暂不继续推进。

---

## 当前完成情况

- **已完成**：#1 菜单国际化、#3 缓存裁剪抽取、#4 桌面命中 profiling/调优、#5 Shell 常量提升、#6 原子写缓存文件、#7 菜单回调共享、#8 FNV/目录扫描优化、#9 语言检测缓存、#10 扩展名集合、#11 空 catch 注释、#12 路径标准化审查与增强
- **暂缓**：#2 全局变量重构。该项风险高、收益偏长期，后续如做应独立成架构重构批次。

---

## 一、高优先级（性能 / 稳定性 / 用户体验）

### 1. 菜单 UI 文字硬编码英文 — 应跟随系统语言

- **位置**：`PopulateFolderMenu()`（行 1498-1549）、`AddLazyMenuPlaceholder()`（行 1475）
- **问题**：以下字符串全部硬编码英文
  - `"Open this folder"`
  - `"Unable to read this folder"`
  - `"Page " page " / " totalPages`
  - `"&Next page"`
  - `"Empty"`
  - `"Loading..."`
- **影响**：托盘菜单已通过 `TrayText()` + `IsChineseSystemLanguage()` 实现双语切换，但菜单内文案仍为英文，中文用户体验不一致
- **建议**：抽取通用 `MenuText(key)` 函数，复用 `IsChineseSystemLanguage()` 逻辑统一管理菜单字符串

### 2. 全局变量泛滥（60+ 个 global）

- **位置**：行 9-108 配置常量，函数内大量 `global` 声明
- **问题**：60+ 个全局变量分散在文件各处，函数签名中频繁出现 `global` 关键字，可维护性差
- **建议**：将相关变量分组为对象（如 `config.*`、`state.*`、`cache.*`）
- **风险评估**：单文件 AHK v2 项目的常见限制，重构工作量大且容易引入回归，建议谨慎分阶段进行

### 3. 缓存清理逻辑重复 3 次（DRY 违反）

- **位置**：
  - `TrimDesktopResolveCache()`（行 1381-1389）
  - `TrimMenuEntryCache()`（行 1807-1815）
  - `TrimShortcutIconPathCache()`（行 2219-2227）
- **问题**：三个函数结构完全相同
  ```ahk
  while (keys.Length > LIMIT) {
      key := keys.RemoveAt(1)
      if (map.Has(key))
          map.Delete(key)
  }
  ```
- **建议**：抽取通用 `TrimCacheToLimit(keys, map, limit)` 工具函数，三处调用统一复用。当前实现按插入顺序删除旧 key，命中时不刷新顺序，因此不要命名为 LRU，除非同步实现真正的 LRU 行为。

### 4. `GetDesktopFolderUnderMouse()` 跨进程通信频繁

- **位置**：行 971-1037
- **问题**：已有 `DESKTOP_HIT_CACHE_MS = 180` 缓存机制，并且同一桌面图标矩形内会复用结果；是否仍然频繁失效需要用实测数据确认。
- **建议**：先记录/观察 `GetDesktopFolderUnderMouse()` 的调用耗时和缓存命中情况。如确认仍有抖动，再评估将 `DESKTOP_HIT_CACHE_MS` 调整为 250-300ms，或优化图标矩形复用策略。
- **风险评估**：参数微调，风险低，需要实际使用验证体验

---

## 二、中优先级（代码质量 / 可维护性）

### 5. 重复的 Shell 常量声明

- **位置**：`GetShellIconHandle()`（行 2043-2047）和 `GetGenericShellIconHandle()`（行 2075-2078）
- **问题**：以下常量在两个函数中分别声明为 `static`
  - `SHGFI_ICON`、`SHGFI_SMALLICON`、`SHGFI_USEFILEATTRIBUTES`
  - `FILE_ATTRIBUTE_NORMAL`
- **建议**：将这些常量提升为全局常量，与文件头部 Windows API 常量（行 27-33）风格保持一致

### 6. 磁盘缓存 flush 逻辑重复

- **位置**：`FlushMenuEntryDiskCache()`（行 1900-1938）和 `FlushShortcutIconPathDiskCache()`（行 2298-2329）
- **问题**：两个函数的「临时文件写入 → 重命名」原子写入模式完全相同，仅数据格式不同
- **建议**：抽取 `WriteAtomicCacheFile(path, content)` 辅助函数，统一处理 temp file 创建、写入、`FileMove` 替换、异常清理

### 7. `OpenPathCallback` 为每个菜单项创建闭包

- **位置**：行 2402-2404
  ```ahk
  OpenPathCallback(path) {
      return (*) => OpenPath(path)
  }
  ```
- **问题**：为每个菜单项创建新闭包对象，大量菜单项时产生 GC 压力
- **建议**：仅改用 `BoundFunc` 不能根本减少每项一个回调对象的分配。若实测存在 GC 压力，应考虑共享菜单回调，并通过菜单句柄/位置查回路径；该方案复杂度更高。
- **风险评估**：菜单为临时创建，实际影响有限，可暂缓

### 8. FNV-1a 哈希使用 AHK 解释执行

- **位置**：`UpdateFnv1a32()`（行 1749-1756）
- **问题**：逐字符 XOR + 乘法，纯 AHK 解释执行。目录内文件较多（数百个）时可能较慢
- **建议**：先 benchmark `GetDirectoryEntryContentSignature()`。Windows 没有现成本地 FNV-1a API，若为此引入自定义 DLL，会增加发布和兼容成本，只有确认哈希本身是瓶颈后才值得考虑。
- **风险评估**：仅在缓存未命中时计算，实际影响有限

---

## 三、低优先级（微小改善）

### 9. `IsChineseSystemLanguage()` 每次调用都执行正则匹配

- **位置**：行 2542-2544，被每个 `TrayText()` 调用
- **建议**：将语言检测结果缓存为 `static` 变量，避免重复正则匹配
  ```ahk
  IsChineseSystemLanguage() {
      static cached := ""
      if (cached = "")
          cached := RegExMatch(A_Language, "i)^(0004|0404|0804|0C04|1004|1404)$") ? "Y" : "N"
      return cached = "Y"
  }
  ```

### 10. `ShouldUsePathSpecificIcon()` 和 `IsShortcutIconExt()` 可用 Set 统一管理

- **位置**：行 2106-2114
- **建议**：两个函数分别做字符串比较，可改为 Map/Set 查找，扩展性更好
  ```ahk
  global PATH_SPECIFIC_ICON_EXTS := Map(".exe", 1, ".lnk", 1, ".ico", 1, ".url", 1)
  ShouldUsePathSpecificIcon(ext) {
      return PATH_SPECIFIC_ICON_EXTS.Has(StrLower(ext))
  }
  ```

### 11. 空 catch 块无注释

- **位置**：行 1444、206-241 等多处 `catch { }`
- **建议**：至少添加注释说明为何忽略异常（例如 `; 忽略：菜单已关闭，无需处理`），便于后续调试

### 12. `NormalizePathForCompare` 路径标准化逻辑

- **建议**：审查该函数确保统一处理大小写、反斜杠、UNC 路径等问题

---

## 实施优先级建议

| 优先级 | 项目 | 工作量 | 影响范围 | 风险 |
|--------|------|--------|----------|------|
| **P0** | #1 菜单 UI 国际化 | 中 | 用户体验显著提升 | 低 |
| **P1** | #3 抽取通用缓存清理函数 | 小 | 代码质量提升 | 低 |
| **P1** | #5 Shell 常量提升为全局 | 小 | 代码一致性 | 低 |
| **P2** | #6 抽取原子写入辅助函数 | 小 | 减少重复 | 低 |
| **P2** | #9 缓存语言检测结果 | 小 | 微优化 | 低 |
| **P2** | #11 空 catch 块加注释 | 小 | 可调试性 | 无 |
| **P3** | #2 全局变量重构 | 大 | 架构改善 | 高 |
| **P3** | #4 缓存参数微调 | 小 | 需实测验证 | 低 |
| **P3** | #7 闭包优化 | 中 | 性能微改善 | 中 |
| **P3** | #8 FNV-1a 哈希优化 | 中 | 性能微改善 | 中 |

---

## 推荐实施顺序

1. **第一阶段（P0-P1，高收益低风险）**：菜单国际化 + 缓存清理函数抽取 + Shell 常量提升 + 语言检测缓存
2. **第二阶段（P2，代码清理）**：原子写入辅助函数 + catch 块注释
3. **第三阶段（P3，按需进行）**：全局变量重构、缓存参数微调、性能微优化
