// SRT 字幕解析器。
// 设计方案：SRT 序号缺失/不连续容错；结束时间解析进 LyricLine.end，
// 序列化时直接回写（缺失时按下一行/默认时长估算）。
package lrc4cj.core

import std.collection.*
import lrc4cj.model.*
import lrc4cj.encoding.decodeText

public class SrtParser <: DocumentParser<Lyrics> {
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
        return detectFormat(content) == LyricFormat.Srt
    }

    // 从文本解析。按空行分块，每块：序号行（容错忽略）+ 时间行 + 正文行（可多行）。
    // fileName：可选的文件路径，用于 bestTitle()/bestArtist() 兜底推断。
    public func parseText(text: String, fileName!: ?String = None, strict!: Bool = false): Lyrics {
        let meta = LyricMeta()
        let lines = ArrayList<LyricLine>()
        let normalized = normalizeLineEndings(text)
        let blocks = splitByBlankLine(normalized)
        for (block in blocks) {
            if (block.isEmpty()) {
                continue
            }
            parseBlock(block, lines, strict)
        }
        return Lyrics(meta, lines, fileName: fileName)
    }

    // 解析一个 SRT 块
    private func parseBlock(block: ArrayList<String>, lines: ArrayList<LyricLine>, strict: Bool): Unit {
        // 找时间行（含 "-->"）
        var timeLineIdx = -1
        var i = 0
        while (i < block.size) {
            if (block[i].contains("-->")) {
                timeLineIdx = i
                break
            }
            i += 1
        }
        if (timeLineIdx < 0) {
            if (strict) {
                throw LrcException(ParseError.MalformedLine(block[0], NoPosition))
            }
            return // 无时间行，跳过
        }
        let timeLine = block[timeLineIdx]
        let parts = timeLine.split("-->")
        if (parts.size < 2) {
            return
        }
        match (parseSrtTime(parts[0].trimAscii())) {
            case Some(start) =>
                // 结束时间取 --> 右侧第一个时间标记（后代样式坐标 `X1:...` 等忽略）
                var end = Int64(-1)
                let endToken = parts[1].trimAscii().split(" ")[0]
                match (parseSrtTime(endToken)) {
                    case Some(e) => end = e
                    case None => ()
                }
                // 正文 = 时间行之后的所有行，用 \n 连接
                let textSb = StringBuilder()
                var first = true
                var j = timeLineIdx + 1
                while (j < block.size) {
                    if (!first) {
                        textSb.append("\n")
                    }
                    textSb.append(block[j])
                    first = false
                    j += 1
                }
                lines.add(LyricLine(start, textSb.toString(), ArrayList<LyricWord>(), end: end))
            case None =>
                if (strict) {
                    throw LrcException(ParseError.InvalidTimestamp(parts[0].trimAscii(), NoPosition))
                }
                return
        }
    }
}

// 按空行分块。连续非空行归入同一块，空行作为分隔。
func splitByBlankLine(text: String): ArrayList<ArrayList<String>> {
    let blocks = ArrayList<ArrayList<String>>()
    var current = ArrayList<String>()
    for (rawLine in text.lines()) {
        let line = rawLine.trimAscii()
        if (line.isEmpty()) {
            if (!current.isEmpty()) {
                blocks.add(current)
                current = ArrayList<String>()
            }
        } else {
            current.add(line)
        }
    }
    if (!current.isEmpty()) {
        blocks.add(current)
    }
    return blocks
}
