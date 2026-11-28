// 文件名兜底元数据：从文件名推断 title / artist。
// ROADMAP 6.1 节：真实中文 LRC 普遍无 [ti][ar] 标签，歌名与歌手全在文件名中。
//
// 设计要点：
// - parseFileName 为独立纯函数，不依附于 Lyrics，可单独测试/使用
// - 切分方向由调用方显式指定（FileNameOrder），库内不做启发式猜测
// - 分隔符按优先级从具体到宽松依次尝试；出现 ≥2 次不切分（保守策略）
// - 不解析目录名（平台路径差异，与库定位不符）
package lrc4cj.model

// 文件名切分顺序约定。
public enum FileNameOrder {
    | TitleFirst // 歌名在前，歌手在后（网易云/QQ音乐主流格式）
    | ArtistFirst // 歌手在前，歌名在后
    | NoSplit // 显式禁用切分：整体作为 title，artist 留空
}

// 文件名推断结果。
public struct FileNameGuess {
    public let title: String // 可能为 ""
    public let artist: String // 可能为 ""

    public init(title: String, artist: String) {
        this.title = title
        this.artist = artist
    }
}

// 从文件路径推断 title / artist。
//
// 处理流程：
// 1. 提取文件名（剥离目录路径与扩展名）
// 2. 剥离音轨序号前缀（如 "01 - "、"[04] "，可关闭）
// 3. NoSplit 或空文件名 → 整体作为 title，artist 留空
// 4. 按分隔符优先级依次尝试：出现恰好 1 次 → 切分；0 次或 ≥2 次 → 跳过
// 5. 所有分隔符均未命中 → 不切分，整体作为 title
//
// 分隔符优先级（从最具体到最宽松）：
//   " - " (space+U+002D+space) → "–" (U+2013) → "—" (U+2014) → "－" (U+FF0D) → "-" (U+002D)
//
// order: 切分方向约定（见 FileNameOrder）
// stripTrackNumber: 是否剥离音轨序号前缀（默认开启）
//   剥离规则：开头 2~3 位纯数字（可能被 [] 或 () 包裹）+ 强分隔符，且剩余非空
//   已知误伤：`21 Guns - Green Day` 会被剥离为 `Guns - Green Day`（标题少了 `21 `）
//   可通过 stripTrackNumber: false 关闭
public func parseFileName(
    path: String,
    order: FileNameOrder,
    stripTrackNumber!: Bool = true
): FileNameGuess {
    var baseName = stripExtension(extractFileName(path))
    if (baseName.isEmpty()) {
        return FileNameGuess("", "")
    }
    // 剥离音轨序号前缀（在切分之前执行）
    if (stripTrackNumber) {
        baseName = stripTrackNumberPrefix(baseName)
    }
    match (order) {
        case FileNameOrder.NoSplit => return FileNameGuess(baseName, "")
        case _ => ()
    }
    // 分隔符优先级：从最具体到最宽松
    let separators = [" - ", "\u{2013}", "\u{2014}", "\u{FF0D}", "-"]
    for (sep in separators) {
        let cnt = baseName.count(sep)
        if (cnt == Int64(1)) {
            match (baseName.indexOf(sep)) {
                case Some(idx) =>
                    let left = baseName[0..idx].trimAscii()
                    let right = baseName[(idx + sep.size)..baseName.size].trimAscii()
                    match (order) {
                        case FileNameOrder.TitleFirst => return FileNameGuess(left, right)
                        case FileNameOrder.ArtistFirst => return FileNameGuess(right, left)
                        case FileNameOrder.NoSplit => return FileNameGuess(baseName, "")
                    }
                case None => () // 不会发生（count == 1 但 indexOf 返回 None）
            }
        }
    }
    // 所有分隔符均未命中（0 次或 ≥2 次），不切分
    return FileNameGuess(baseName, "")
}

// 从完整路径提取文件名部分（不含目录路径）。
// 同时处理 / 和 \ 两种路径分隔符。
func extractFileName(path: String): String {
    let normalized = path.replace("\\", "/")
    match (normalized.lastIndexOf("/")) {
        case Some(idx) => return normalized[(idx + 1)..normalized.size]
        case None => return path
    }
}

// 剥离已知的媒体/歌词/字幕扩展名（大小写不敏感）。
// 仅剥离白名单扩展名，避免把 "Mr. Blue Sky" 这类含点的标题误截断。
func stripExtension(fileName: String): String {
    let known = [
        ".lrc", ".srt", ".vtt", ".ass", ".ssa", ".smi", ".sami", ".ttml", ".dfxp", ".txt",
        ".json", ".csv", ".mp3", ".flac", ".m4a", ".ogg", ".wav", ".aac", ".opus", ".wma",
        ".mp4", ".mkv", ".webm"
    ]
    let lower = fileName.toAsciiLower()
    for (ext in known) {
        if (lower.endsWith(ext)) {
            return fileName[0..(fileName.size - ext.size)]
        }
    }
    return fileName
}
// 剥离音轨序号前缀。
//
// 四条须全满足才剥：
// 1. 开头是纯数字（可能被 [] 或 () 包裹）
// 2. 数字位数为 2~3（排除 1 位如 "7 Years" 与 4 位如 "1984"）
// 3. 后跟强分隔符之一：" - " / ". " / "_" / " "（括号形式后跟空格即可）
// 4. 剥离后剩余内容非空
//
// 匹配示例：
//   "01 - 海底"       → "海底"
//   "02.月亮之上"     → "月亮之上"
//   "03 荷塘月色"     → "荷塘月色"
//   "[04] 自由飞翔"   → "自由飞翔"
//   "7 Years"         → 不剥（1 位）
//   "1984"            → 不剥（4 位）
func stripTrackNumberPrefix(fileName: String): String {
    if (fileName.isEmpty()) {
        return fileName
    }

    // 尝试括号形式：[NN] 或 (NN) 后跟空格
    if (fileName.startsWith("[")) {
        match (fileName.indexOf("]")) {
            case Some(closeIdx) =>
                let inner = fileName[1..closeIdx]
                if (inner.size >= 2 && inner.size <= 3 && isPureDigits(inner)) {
                    // ] 后须跟空格
                    let afterClose = fileName[(closeIdx + 1)..fileName.size]
                    if (afterClose.startsWith(" ")) {
                        let remaining = afterClose[1..afterClose.size].trimAscii()
                        if (!remaining.isEmpty()) {
                            return remaining
                        }
                    }
                }
            case None => ()
        }
    }
    if (fileName.startsWith("(")) {
        match (fileName.indexOf(")")) {
            case Some(closeIdx) =>
                let inner = fileName[1..closeIdx]
                if (inner.size >= 2 && inner.size <= 3 && isPureDigits(inner)) {
                    let afterClose = fileName[(closeIdx + 1)..fileName.size]
                    if (afterClose.startsWith(" ")) {
                        let remaining = afterClose[1..afterClose.size].trimAscii()
                        if (!remaining.isEmpty()) {
                            return remaining
                        }
                    }
                }
            case None => ()
        }
    }

    // 尝试裸数字形式：NN<sep>
    if (fileName.size >= 3 && startsWithDigit(fileName)) {
        let digitCount = countLeadingDigits(fileName)
        // 位数为 2~3
        if (digitCount >= 2 && digitCount <= 3) {
            let afterDigits = fileName[digitCount..fileName.size]
            // 强分隔符列表（按长度降序，先匹配长的避免短分隔符误匹配）
            // "." 匹配点号（不论后跟空格与否），覆盖 "02.歌名" 与 "02. 歌名" 两种形式
            let separators = [" - ", ".", "_", " "]
            for (sep in separators) {
                if (afterDigits.startsWith(sep)) {
                    let remaining = afterDigits[sep.size..afterDigits.size].trimAscii()
                    if (!remaining.isEmpty()) {
                        return remaining
                    }
                    // 匹配到了但剩余为空，不再尝试更短的分隔符
                    break
                }
            }
        }
    }

    return fileName
}

// 检查字符串是否全由数字字符组成。
func isPureDigits(s: String): Bool {
    if (s.isEmpty()) {
        return false
    }
    for (r in s.runes()) {
        if (!isDigitRune(r)) {
            return false
        }
    }
    return true
}

// 检查 Rune 是否为数字字符。
func isDigitRune(r: Rune): Bool {
    match (r) {
        case r"0" => true
        case r"1" => true
        case r"2" => true
        case r"3" => true
        case r"4" => true
        case r"5" => true
        case r"6" => true
        case r"7" => true
        case r"8" => true
        case r"9" => true
        case _ => false
    }
}

// 检查字符串是否以数字字符开头。
func startsWithDigit(s: String): Bool {
    let runes = s.toRuneArray()
    if (runes.size > 0) {
        return isDigitRune(runes[0])
    }
    return false
}

// 统计字符串开头的连续数字字符位数。
func countLeadingDigits(s: String): Int64 {
    let runes = s.toRuneArray()
    var count = Int64(0)
    while (count < runes.size && isDigitRune(runes[count])) {
        count += 1
    }
    return count
}
