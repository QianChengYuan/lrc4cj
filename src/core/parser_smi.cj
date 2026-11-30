// SMI / SAMI 字幕解析器（v0.8.0 新增）。
//
// SMI（Synchronized Accessible Media Interchange）是 Windows Media Player / 早期播放器
// 广泛支持的字幕格式，结构上接近 HTML：
//   <SAMI>
//     <HEAD><TITLE>标题</TITLE><STYLE>...</STYLE></HEAD>
//     <BODY>
//       <SYNC Start=0><P Class=SRoc>第一行</P>
//       <SYNC Start=2000><P Class=SRoc>第二行</P>
//     </BODY>
//   </SAMI>
//
// 解析约定：
// - Start 单位为毫秒（SMI 标准），直接作为 LyricLine.start；
// - 每段正文取相邻 <SYNC> 之间的内容，剥离 <P>/<FONT> 等结构标签、<br> 转换行、还原实体；
// - <TITLE> 写入 meta.title；无标题时由文件名兜底；
// - End 时间由下一条 <SYNC> 的 Start 推出，写入 LyricLine.end（末条为 -1 未知）；
// - 本版只做解析，不支持序列化。
package lrc4cj.core

import std.regex.*
import std.collection.*
import std.convert.*
import lrc4cj.model.*
import lrc4cj.encoding.decodeText

private let SMI_SYNC_TAG = Regex(#"<[Ss][Yy][Nn][Cc]\s+[^>]*>"#)
private let SMI_TITLE_TAG = Regex(#"<[Tt][Ii][Tt][Ll][Ee][^>]*>"#)

public class SmiParser <: DocumentParser<Lyrics> {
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
        return detectFormat(content) == LyricFormat.Smi
    }

    // 从文本解析。fileName 用于 bestTitle()/bestArtist() 兜底推断。
    public func parseText(text: String, fileName!: ?String = None, strict!: Bool = false): Lyrics {
        let meta = LyricMeta()
        let lines = ArrayList<LyricLine>()
        let normalized = normalizeLineEndings(text)
        parseSmiInto(normalized, meta, strict, {line => lines.add(line)})
        return Lyrics(meta, lines, fileName: fileName)
    }
}

// 单趟扫描 SMI/SAMI 文本，每命中一段 <SYNC> 正文即回调。
// 批量与流式共用；正文取相邻 SYNC 之间的区间，end 用下一条 SYNC 的 Start 推出。
func parseSmiInto(normalized: String, meta: LyricMeta, strict: Bool, onLine: (LyricLine) -> Unit): Unit {
        match (extractTagContent(normalized, SMI_TITLE_TAG)) {
            case Some(t) => meta.title = t
            case None => ()
        }

        let matches = SMI_SYNC_TAG.findAll(normalized, group: true)
        for (i in 0..matches.size) {
            let md = matches[i]
            let tag = md.matchString()
            let startOpt: ?Int64 = match (attributeValue(tag, "Start")) {
                case Some(v) => Int64.tryParse(v)
                case None => None
            }
            if (let None <- startOpt) {
                if (strict) {
                    throw LrcException(ParseError.InvalidTimestamp(tag, NoPosition))
                }
            }
            if (let Some(start) <- startOpt) {
                let from = md.matchPosition().end
                let to = if (i + 1 < matches.size) {
                    matches[i + 1].matchPosition().start
                } else {
                    normalized.size
                }
                if (to > from) {
                    let body = stripMarkup(normalized[from..to]).trimAscii()
                    if (!body.isEmpty()) {
                        // 结束时间 = 下一条 SYNC 的 Start（SAMI 用区间表示持续时间）
                        var endMs = Int64(-1)
                        if (i + 1 < matches.size) {
                            match (attributeValue(matches[i + 1].matchString(), "Start")) {
                                case Some(v) =>
                                    match (Int64.tryParse(v)) {
                                        case Some(e) => endMs = e
                                        case None => ()
                                    }
                                case None => ()
                            }
                        }
                        onLine(LyricLine(start, body, ArrayList<LyricWord>(), end: endMs))
                    }
                }
            }
        }
}

// 取指定开标签之后的正文，直到对应的闭标签或文本结束。
func extractTagContent(text: String, openTag: Regex): ?String {
    match (openTag.find(text)) {
        case Some(md) =>
            let from = md.matchPosition().end
            let rest = text[from..text.size]
            match (rest.indexOf("</")) {
                case Some(relEnd) =>
                    if (relEnd > 0) {
                        return Some(stripMarkup(rest[0..relEnd]).trimAscii())
                    }
                    return None
                case None => return None
            }
        case None => return None
    }
}
