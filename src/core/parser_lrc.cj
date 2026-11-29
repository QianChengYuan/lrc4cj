// LRC 解析器：基础 LRC + 增强 LRC（逐字）+ 元数据 + 多标签展开 + offset。
// 设计方案第 6 节解析流程。
package lrc4cj.core

import std.collection.*
import std.convert.*
import lrc4cj.model.*
import lrc4cj.encoding.decodeText

public class LrcParser <: DocumentParser<Lyrics> {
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
        return detectFormat(content) == LyricFormat.Lrc
    }

    // 从文本解析（标准模式）：无时间轴行跳过。
    // fileName：可选的文件路径，用于 bestTitle()/bestArtist() 兜底推断。
    public func parseText(text: String, fileName!: ?String = None, strict!: Bool = false): Lyrics {
        return parseImpl(text, false, fileName, strict)
    }

    // 从文本解析（plain 模式）：忽略时间标签与元数据，
    // 每行非空文本作为一行（start=0），保持文件行序。
    public func parsePlain(text: String, fileName!: ?String = None): Lyrics {
        return parseImpl(text, true, fileName, false)
    }

    // 解析实现
    private func parseImpl(text: String, plain: Bool, fileName: ?String, strict: Bool): Lyrics {
        let meta = LyricMeta()
        let lines = ArrayList<LyricLine>()
        let normalized = normalizeLineEndings(text)
        var lineNo = Int64(0)
        var byteOffset = Int64(0)
        for (rawLine in normalized.lines()) {
            lineNo += 1
            let lineStart = byteOffset
            byteOffset += rawLine.size + 1
            let line = rawLine.trimAscii()
            if (line.isEmpty()) {
                continue
            }
            if (plain) {
                lines.add(LyricLine(0, line, ArrayList<LyricWord>()))
                continue
            }
            // 扫描行首标签：时间戳 / 元数据
            let (timestamps, remaining, isMeta) = scanLeadingTags(line, meta)
            if (isMeta) {
                continue
            }
            if (timestamps.isEmpty()) {
                // 严格模式：无法解析的行不再静默跳过
                if (strict) {
                    let pos = ErrorPosition(line: lineNo, byteOffset: lineStart)
                    if (line.startsWith("[")) {
                        throw LrcException(ParseError.InvalidTimestamp(line, pos))
                    }
                    throw LrcException(ParseError.MalformedLine(line, pos))
                }
                // 无时间标签且非元数据 → 跳过
                continue
            }
            // 解析增强词
            let (words, plainText) = parseEnhancedWords(remaining)
            // 多时间戳 → 多行，每行拷贝 words 避免引用共享
            for (ts in timestamps) {
                let wordsCopy = ArrayList<LyricWord>(words)
                lines.add(LyricLine(ts, plainText, wordsCopy))
            }
        }
        // 应用 offset（设计方案第 6 节流程：构造 Lyrics 前应用）
        if (meta.offset != 0) {
            applyOffsetToLines(lines, meta.offset)
        }
        return Lyrics(meta, lines, fileName: fileName)
    }
}

// 扫描行首连续的 [xxx] 标签。
// 返回 (时间戳列表, 剩余文本, 是否纯元数据行)。
// - 时间标签 [mm:ss.xx] → 记入 timestamps
// - 元数据标签 [key:value] → 写入 meta（key 须为 ASCII 字母）
// - 未知标签 → 跳过该标签继续扫描（容错）
// meta 为 class 引用，函数内修改直接生效。
func scanLeadingTags(line: String, meta: LyricMeta): (ArrayList<Int64>, String, Bool) {
    let timestamps = ArrayList<Int64>()
    var rest = line
    var hadMeta = false
    while (rest.startsWith("[")) {
        match (rest.indexOf("]")) {
            case Some(closeIdx) =>
                let tagContent = substring(rest, 1, closeIdx)
                let afterTag = substring(rest, closeIdx + 1, rest.size)
                match (parseTimestamp(tagContent)) {
                    case Some(ts) => timestamps.add(ts)
                    case None =>
                        if (tryParseMetaTag(tagContent, meta)) {
                            hadMeta = true
                        }
                    // 未知标签：跳过该标签继续扫描
                }
                rest = afterTag
            case None => break
        }
    }
    return (timestamps, rest, hadMeta && timestamps.isEmpty())
}

// 尝试解析元数据标签 key:value，成功写入 meta 并返回 true。
// key 须非空且全为 ASCII 字母；value 为任意文本（trim 后）。
func tryParseMetaTag(tag: String, meta: LyricMeta): Bool {
    match (tag.indexOf(":")) {
        case Some(colonIdx) =>
            if (colonIdx == 0) {
                return false
            }
            let key = substring(tag, 0, colonIdx).toAsciiLower()
            let value = substring(tag, colonIdx + 1, tag.size).trimAscii()
            if (!isAsciiLetters(key)) {
                return false
            }
            applyMeta(key, value, meta)
            return true
        case None => return false
    }
}

// 判断字符串是否非空且全为 ASCII 字母
func isAsciiLetters(s: String): Bool {
    if (s.isEmpty()) {
        return false
    }
    for (r in s.runes()) {
        if (!((r >= r"a" && r <= r"z") || (r >= r"A" && r <= r"Z"))) {
            return false
        }
    }
    return true
}

// 将元数据写入 meta。标准 key 写入对应字段，其余存入 extra。
func applyMeta(key: String, value: String, meta: LyricMeta): Unit {
    match (key) {
        case "ti" => meta.title = value
        case "ar" => meta.artist = value
        case "al" => meta.album = value
        case "by" => meta.author = value
        case "offset" => match (Int64.tryParse(value)) {
            case Some(v) => meta.offset = v
            case None => meta.extra[key] = value
        }
        case "length" => match (Int64.tryParse(value)) {
            case Some(v) => meta.length = v
            case None => meta.extra[key] = value
        }
        case _ => meta.extra[key] = value
    }
}

// 解析增强 LRC 的逐字标记 <mm:ss.xx>word。
// 返回 (words, 纯文本)。
// - 含 < 标记且内部为合法时间 → 逐字解析
// - < 非时间标记或无闭合 > → 当普通字符
// - 不含 < → 返回 (空列表, 原文本)
func parseEnhancedWords(text: String): (ArrayList<LyricWord>, String) {
    let words = ArrayList<LyricWord>()
    if (!text.contains("<")) {
        return (words, text)
    }
    let runes = text.toRuneArray()
    let sb = StringBuilder()
    var i = 0
    let n = runes.size
    while (i < n) {
        if (runes[i] == r"<") {
            match (findChar(runes, r">", i)) {
                case Some(closeIdx) =>
                    let tagContent = runesToString(runes, i + 1, closeIdx)
                    match (parseTimestamp(tagContent)) {
                        case Some(ts) =>
                            // word 文本：从 closeIdx+1 到下一个 < 之前
                            let wordEnd = match (findChar(runes, r"<", closeIdx + 1)) {
                                case Some(idx) => idx
                                case None => n
                            }
                            let wordText = runesToString(runes, closeIdx + 1, wordEnd)
                            words.add(LyricWord(ts, wordText))
                            sb.append(wordText)
                            i = wordEnd
                        case None =>
                            // <...> 非时间标签，当普通字符
                            sb.append(r"<")
                            i += 1
                    }
                case None =>
                    sb.append(r"<")
                    i += 1
            }
        } else {
            sb.append(runes[i])
            i += 1
        }
    }
    return (words, sb.toString())
}

// 在 runes 中从 from 开始查找 target，返回首个匹配索引
func findChar(runes: Array<Rune>, target: Rune, from: Int64): ?Int64 {
    var i = from
    while (i < runes.size) {
        if (runes[i] == target) {
            return Some(i)
        }
        i += 1
    }
    return None
}

// runes[from..to] 转字符串
func runesToString(runes: Array<Rune>, from: Int64, to: Int64): String {
    if (from >= to || from < 0 || to > runes.size) {
        return ""
    }
    let sub = ArrayList<Rune>()
    var i = from
    while (i < to) {
        sub.add(runes[i])
        i += 1
    }
    return String(sub.toArray())
}

// 字符串切片（字节索引，边界安全）
func substring(s: String, from: Int64, to: Int64): String {
    if (from >= to || from < 0 || to > s.size) {
        return ""
    }
    return s[from..to]
}

// 对 lines 原地应用 offset：每行 start 与每个 word.start 均 += offset，负值截断为 0。
// LyricLine 是 struct（let 成员不可变），构造新实例替换；words 复制后平移，
// 保证行时间与逐字时间始终一致（否则开启 offset 后卡拉OK高亮会错位）。
func applyOffsetToLines(lines: ArrayList<LyricLine>, offset: Int64): Unit {
    var i = 0
    while (i < lines.size) {
        let line = lines[i]
        let newStart = line.start + offset
        let clamped = if (newStart < 0) {
            Int64(0)
        } else {
            newStart
        }
        let newWords = ArrayList<LyricWord>()
        for (word in line.words) {
            let ws = word.start + offset
            let wClamped = if (ws < 0) {
                Int64(0)
            } else {
                ws
            }
            newWords.add(LyricWord(wClamped, word.text))
        }
        lines[i] = LyricLine(clamped, line.text, newWords)
        i += 1
    }
}
