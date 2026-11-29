// WebVTT 字幕解析器。
// WebVTT 规范要点：
// - 首行以 "WEBVTT" 开头（必须），可跟空格和注释
// - 空行分隔 cue，每个 cue 含可选 identifier + 时间行 + 正文行
// - 时间格式 HH:MM:SS.mmm 或 MM:SS.mmm（毫秒分隔符为 "."）
// - NOTE 块为注释，STYLE 块为样式定义，均跳过
// - cue settings（align/position/size/line）在时间行后，解析侧丢弃
// - 正文中的样式标签（<c>/<b>/<i>/<u>）原样保留在 text 中
package lrc4cj.core

import std.collection.*
import lrc4cj.model.*
import lrc4cj.encoding.decodeText

public class WebVttParser <: DocumentParser<Lyrics> {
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
        return detectFormat(content) == LyricFormat.WebVtt
    }

    // 从文本解析。
    // 按空行分块：首块通常为 "WEBVTT" 头，后续块为 cue / NOTE / STYLE。
    // 容错：WEBVTT 头与首个 cue 之间缺少空行时，头与 cue 同块，
    // 此时仍在本块内查找 "-->" 时间行并解析，避免吞掉首条字幕。
    // fileName：可选的文件路径，用于 bestTitle()/bestArtist() 兜底推断。
    public func parseText(text: String, fileName!: ?String = None, strict!: Bool = false): Lyrics {
        let meta = LyricMeta()
        let lines = ArrayList<LyricLine>()
        let normalized = normalizeLineEndings(text)
        let blocks = splitByBlankLine(normalized)
        var firstBlock = true
        for (block in blocks) {
            if (block.isEmpty()) {
                continue
            }
            if (firstBlock) {
                firstBlock = false
                // 首块可能只有头，也可能头与首条 cue 同块（无空行）。
                // parseCueBlock 会自行定位 "-->" 行，无时间行则安全跳过。
                parseCueBlock(block, lines, strict)
                continue
            }
            // NOTE 块跳过
            if (block[0].startsWith("NOTE")) {
                continue
            }
            // STYLE 块跳过
            if (block[0].startsWith("STYLE")) {
                continue
            }
            parseCueBlock(block, lines, strict)
        }
        return Lyrics(meta, lines, fileName: fileName)
    }

    // 解析一个 cue 块。
    // 结构：[identifier?] + 时间行（含 "-->"） + 正文行（可多行）。
    // 容错：不要求块内只有一条时间行；同一块里出现多条时间行时按顺序切成多个 cue，
    // 用于解析 cue 之间缺少空行、甚至正文里出现 "-->" 的畸形文件（WPT 边界样本）。
    private func parseCueBlock(block: ArrayList<String>, lines: ArrayList<LyricLine>, strict: Bool): Unit {
        let before = lines.size
        parseVttCues(block, {line: LyricLine => lines.add(line)})
        if (strict && lines.size == before) {
            // 块内有时间行却没有任何 cue 解析成功 → 严格模式报错
            var hasArrow = false
            for (row in block) {
                if (row.contains("-->")) {
                    hasArrow = true
                    break
                }
            }
            if (hasArrow) {
                throw LrcException(ParseError.MalformedLine(block[0], NoPosition))
            }
        }
    }
}

// 把一个块内的所有 cue 解析出来并回调。
// 只有"两侧都能解析成 WebVTT 时间"的行才被当作时间行，因此正文里的 "-->" 不会被误判。
// 时间行之前的行（WEBVTT 头 / cue identifier / 垃圾行）忽略；时间行之后的行累积为正文，
// 直到遇到下一条时间行或块结束。
func parseVttCues(block: ArrayList<String>, onLine: (LyricLine) -> Unit): Unit {
    var currentStart: ?Int64 = None
    var currentEnd = Int64(-1)
    var textRows = ArrayList<String>()
    for (row in block) {
        match (tryParseVttTimingLine(row)) {
            case Some(timing) =>
                flushVttCue(currentStart, currentEnd, textRows, onLine)
                textRows = ArrayList<String>()
                currentStart = Some(timing[0])
                currentEnd = timing[1]
            case None =>
                match (currentStart) {
                    case Some(_) => textRows.add(row)
                    case None => ()
                }
        }
    }
    flushVttCue(currentStart, currentEnd, textRows, onLine)
}

// 时间行解析：返回 (起始毫秒, 结束毫秒)；只有两侧都是合法时间才算时间行。
func tryParseVttTimingLine(row: String): ?(Int64, Int64) {
    let parts = row.split("-->")
    if (parts.size < 2) {
        return None
    }
    let startText = parts[0].trimAscii()
    let endAndSettings = parts[1].trimAscii()
    // cue settings 以空格分隔，结束时间取第一段
    let endText = endAndSettings.split(" ")[0]
    match (parseWebVttTime(startText)) {
        case Some(start) =>
            match (parseWebVttTime(endText)) {
                case Some(end) => return Some((start, end))
                case None => return None
            }
        case None => return None
    }
}

func flushVttCue(start: ?Int64, end: Int64, textRows: ArrayList<String>,
    onLine: (LyricLine) -> Unit): Unit {
    match (start) {
        case Some(s) =>
            if (!textRows.isEmpty()) {
                let sb = StringBuilder()
                var first = true
                for (row in textRows) {
                    if (!first) {
                        sb.append("\n")
                    }
                    sb.append(row)
                    first = false
                }
                onLine(LyricLine(s, sb.toString(), ArrayList<LyricWord>(), end: end))
            }
        case None => ()
    }
}
