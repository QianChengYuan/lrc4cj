// ASS/SSA 字幕基础解析器。
//
// ASS (Advanced SubStation Alpha) / SSA (SubStation Alpha) 格式：
// - 区段结构 [Script Info] / [V4+ Styles] / [Events]
// - [Events] 含 Format: 和 Dialogue: 行
// - 时间格式 H:MM:SS.cc（百分之一秒）
// - 文本可能含样式标签 {\b1}粗体{\b0} 等，基础解析原样保留
//
// 本解析器仅做基础解析：
// - 提取 [Events] 区段的 Dialogue 行
// - 解析 Start 时间 → LyricLine.start（毫秒）
// - End 时间丢弃（与 SRT 一致，Lyrics 模型仅含 start）
// - 文本原样保留（含样式标签），不渲染
// - [Script Info] 的 Title 写入 meta.title
package lrc4cj.core

import std.collection.*
import std.convert.*
import lrc4cj.model.*
import lrc4cj.encoding.decodeText

// ASS/SSA 字幕解析器。
public class AssParser <: DocumentParser<Lyrics> {
    public init() {}

    // 从文件解析：读字节 → 解码（自动检测编码，GBK 回落）→ parseText
    public func parse(path: String): Lyrics {
        return parse(path, strict: false)
    }

    // 从文件解析（可指定严格模式）
    public func parse(path: String, strict!: Bool): Lyrics {
        let bytes = readAllBytes(path)
        let text = decodeText(bytes, fallbackGbk: true, autoDetect: true)
        return parseText(text, fileName: Some(path), strict: strict)
    }

    public func detect(content: Array<UInt8>): Bool {
        return detectFormat(content) == LyricFormat.Ass
    }

    // 从文本解析。
    // fileName：可选的文件路径，用于 bestTitle()/bestArtist() 兜底推断。
    public func parseText(text: String, fileName!: ?String = None, strict!: Bool = false): Lyrics {
        let meta = LyricMeta()
        let lines = ArrayList<LyricLine>()
        let normalized = normalizeLineEndings(text)
        parseAssInto(normalized, meta, strict, {line => lines.add(line)})
        return Lyrics(meta, lines, fileName: fileName)
    }
}

// 单趟扫描 ASS/SSA 文本，每命中一条 Dialogue 即回调。
// 批量解析与流式解析共用此实现，避免两套逻辑漂移；不排序、不应用 offset。
func parseAssInto(normalized: String, meta: LyricMeta, strict: Bool, onLine: (LyricLine) -> Unit): Unit {
        // 解析区段
        var currentSection = ""
        // Format 行定义的字段名列表
        var formatFields = ArrayList<String>()
        // Start / End / Text 字段的索引
        var startIdx = Int64(-1)
        var endIdx = Int64(-1)
        var textIdx = Int64(-1)

        for (line in normalized.lines()) {
            let trimmed = line.trimAscii()
            if (trimmed.isEmpty()) {
                continue
            }
            // 区段头 [Section]
            if (trimmed.startsWith("[") && trimmed.endsWith("]")) {
                currentSection = trimmed
                continue
            }
            // [Script Info] 区段：提取 Title
            if (currentSection == "[Script Info]") {
                if (trimmed.startsWith("Title:")) {
                    meta.title = trimmed.removePrefix("Title:").trimAscii()
                }
                continue
            }
            if (currentSection != "[Events]") {
                continue
            }
            // Format 行
            if (trimmed.startsWith("Format:")) {
                let formatStr = trimmed.removePrefix("Format:").trimAscii()
                formatFields = splitComma(formatStr)
                // 查找 Start 和 Text 字段索引
                for (i in 0..formatFields.size) {
                    let field = formatFields[i].trimAscii()
                    if (field == "Start") {
                        startIdx = i
                    } else if (field == "End") {
                        endIdx = i
                    } else if (field == "Text") {
                        textIdx = i
                    }
                }
                continue
            }
            // Dialogue 行
            if (trimmed.startsWith("Dialogue:")) {
                let dialogueStr = trimmed.removePrefix("Dialogue:").trimAscii()
                // 按字段数分割（Text 字段可能含逗号，不分割）
                let fields = splitFields(dialogueStr, formatFields.size)
                if (!(startIdx >= 0 && textIdx >= 0 && startIdx < fields.size && textIdx < fields.size)) {
                    if (strict) {
                        throw LrcException(ParseError.MalformedLine(dialogueStr, NoPosition))
                    }
                } else {
                    let startStr = fields[startIdx].trimAscii()
                    let textStr = fields[textIdx].trimAscii()
                    match (parseAssTime(startStr)) {
                        case Some(startMs) =>
                            var endMs = Int64(-1)
                            if (endIdx >= 0 && endIdx < fields.size) {
                                match (parseAssTime(fields[endIdx].trimAscii())) {
                                    case Some(e) => endMs = e
                                    case None => ()
                                }
                            }
                            onLine(LyricLine(startMs, textStr, ArrayList<LyricWord>(), end: endMs))
                        case None =>
                            if (strict) {
                                throw LrcException(ParseError.InvalidTimestamp(startStr, NoPosition))
                            } // 时间解析失败，跳过
                    }
                }
            }
            // Comment 行跳过
        }
}

// 解析 ASS/SSA 时间格式 H:MM:SS.cc → 毫秒。
// 例：0:00:01.00 → 1000, 1:23:45.67 → 5025670
// 小数位容错：1 位按 0.1s，2 位按 0.01s，3 位及以上按毫秒（部分工具会输出 .500）。
// 失败返回 None。
func parseAssTime(s: String): ?Int64 {
    // 格式 H:MM:SS.cc
    let parts = s.split(":")
    if (parts.size != 3) {
        return None
    }
    // H
    var h = Int64(0)
    match (Int64.tryParse(parts[0])) {
        case Some(v) => h = v
        case None => return None
    }
    // MM
    var m = Int64(0)
    match (Int64.tryParse(parts[1])) {
        case Some(v) => m = v
        case None => return None
    }
    // SS.cc
    let secParts = parts[2].split(".")
    if (secParts.size < 1 || secParts.size > 2) {
        return None
    }
    var sec = Int64(0)
    match (Int64.tryParse(secParts[0])) {
        case Some(v) => sec = v
        case None => return None
    }
    var fractionMs = Int64(0)
    if (secParts.size == 2) {
        let frac = secParts[1]
        var fracValue = Int64(0)
        match (Int64.tryParse(frac)) {
            case Some(v) => fracValue = v
            case None => return None
        }
        if (frac.size <= 1) {
            fractionMs = fracValue * 100
        } else if (frac.size == 2) {
            fractionMs = fracValue * 10
        } else {
            // 3 位及以上：按毫秒，超出 3 位的部分截断
            var divisor = Int64(1)
            var digits = 3
            while (digits < frac.size) {
                divisor *= 10
                digits += 1
            }
            fractionMs = fracValue / divisor
        }
    }
    // 转换为毫秒
    let totalMs = h * 3600000 + m * 60000 + sec * 1000 + fractionMs
    return Some(totalMs)
}

// 按逗号分割字符串。
func splitComma(s: String): ArrayList<String> {
    let result = ArrayList<String>()
    for (part in s.split(",")) {
        result.add(part)
    }
    return result
}

// 按字段数分割 Dialogue 行。
// 前 n-1 个字段按逗号分割，第 n 个字段（Text）保留剩余部分（可能含逗号）。
// 手动实现以避免 split maxSplits 参数语义歧义。
func splitFields(s: String, n: Int64): ArrayList<String> {
    let result = ArrayList<String>()
    if (n <= 0) {
        return result
    }
    // 逐字符扫描，按逗号分割前 n-1 个字段
    var fieldStart = Int64(0)
    var fieldCount = Int64(0)
    let bytes = s.toArray()
    let len = bytes.size
    var i = Int64(0)
    while (i < len && fieldCount < n - 1) {
        if (bytes[i] == UInt8(44)) { // 逗号 ','
            result.add(s[fieldStart..i])
            fieldStart = i + 1
            fieldCount += 1
        }
        i += 1
    }
    // 剩余部分作为最后一个字段
    if (fieldStart <= len) {
        result.add(s[fieldStart..len])
    }
    return result
}
