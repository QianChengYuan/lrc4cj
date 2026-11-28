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
        let bytes = readAllBytes(path)
        let text = decodeText(bytes, fallbackGbk: true, autoDetect: true)
        return parseText(text, fileName: Some(path))
    }

    public func detect(content: Array<UInt8>): Bool {
        return detectFormat(content) == LyricFormat.WebVtt
    }

    // 从文本解析。
    // 按空行分块：首块通常为 "WEBVTT" 头，后续块为 cue / NOTE / STYLE。
    // 容错：WEBVTT 头与首个 cue 之间缺少空行时，头与 cue 同块，
    // 此时仍在本块内查找 "-->" 时间行并解析，避免吞掉首条字幕。
    // fileName：可选的文件路径，用于 bestTitle()/bestArtist() 兜底推断。
    public func parseText(text: String, fileName!: ?String = None): Lyrics {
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
                parseCueBlock(block, lines)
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
            parseCueBlock(block, lines)
        }
        return Lyrics(meta, lines, fileName: fileName)
    }

    // 解析一个 cue 块。
    // 结构：[identifier?] + 时间行（含 "-->"） + 正文行（可多行）
    private func parseCueBlock(block: ArrayList<String>, lines: ArrayList<LyricLine>): Unit {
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
            return // 无时间行，跳过
        }
        let timeLine = block[timeLineIdx]
        let parts = timeLine.split("-->")
        if (parts.size < 2) {
            return
        }
        // 解析起始时间（忽略 cue settings，取 parts[0] 即可）
        match (parseWebVttTime(parts[0].trimAscii())) {
            case Some(start) =>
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
                lines.add(LyricLine(start, textSb.toString(), ArrayList<LyricWord>()))
            case None => return
        }
    }
}
