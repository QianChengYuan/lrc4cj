// TTML / DFXP 字幕解析器（v0.8.0 新增）。
//
// TTML（Timed Text Markup Language）是 XML 定时文本标准，WebVTT/SRT 之外的主流 interchange 格式：
//   <tt xmlns="..." ttp:frameRate="30">
//     <head><metadata><title>标题</title></metadata></head>
//     <body><div>
//       <p begin="00:00:01.000" end="00:00:03.000">第一行</p>
//       <p begin="1.5s">第二行</p>
//       <p begin="1500ms">第三行</p>
//     </div></body>
//   </tt>
//
// 解析约定：
// - begin 支持时钟形式（HH:MM:SS.mmm / MM:SS.mmm，可省略小数）、裸秒（1.278，Apple Music/AMLL）、
//   偏移形式（1.5s / 1500ms / 1m30s / 2h）与帧形式（10f）；
// - 帧率从 ttp:frameRate 读取，缺省 30fps（无帧率信息的 TTML 以 30 为行业常见默认值）；
// - end（或 begin+dur）写入 LyricLine.end，供序列化/渲染使用；
// - 行内 <span> 带 begin 时产出逐字时间（增强行）；<br> 转换行，不渲染样式；
// - ttm:role="x-translation" 的译文从原文中剔除，附在本行 text 之后（以换行分隔），
//   因此双语 TTML 会得到"原文\n译文"的单行文本，不丢失译文；
// - amll:meta 的 musicName / artists / album 在无 <title> 时补全 meta；
// - <title> 写入 meta.title；本版只做解析，不支持序列化。
package lrc4cj.core

import std.regex.*
import std.collection.*
import std.convert.*
import std.sort.*
import std.unicode.*
import lrc4cj.model.*
import lrc4cj.encoding.decodeText

private let TTML_P_TAG = Regex(#"<[Pp]\b[^>]*>(.*?)</[Pp]>"#)
private let TTML_SPAN_TAG = Regex(#"<[Ss][Pp][Aa][Nn]\b([^>]*)>(.*?)</[Ss][Pp][Aa][Nn]>"#)
private let TTML_TIME_UNIT = Regex(#"(\d+(?:\.\d+)?)[hmsf]"#)
private let TTML_FRAME_RATE = Regex(#"frameRate\s*=\s*["']?(\d+)["']?"#)
private let TTML_TITLE_TAG = Regex(#"<(?:[Tt][Tt]:)?[Tt][Ii][Tt][Ll][Ee][^>]*>"#)
private let AMLL_META_TAG = Regex(#"<amll:meta\b[^>]*>"#)
private let AMLL_META_KEY = Regex(#"key\s*=\s*["']([^"']*)["']"#)
private let AMLL_META_VALUE = Regex(#"value\s*=\s*["']([^"']*)["']"#)

// 缺省帧率：TTML 未声明 ttp:frameRate 时按 30fps 换算帧偏移。
private let DEFAULT_FRAME_RATE: Int64 = 30

public class TtmlParser <: DocumentParser<Lyrics> {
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
        return detectFormat(content) == LyricFormat.Ttml
    }

    // 从文本解析。fileName 用于 bestTitle()/bestArtist() 兜底推断。
    public func parseText(text: String, fileName!: ?String = None, strict!: Bool = false): Lyrics {
        let meta = LyricMeta()
        let lines = ArrayList<LyricLine>()
        let normalized = normalizeLineEndings(text)
        // <p> 正文通常是单行内联文本；折叠换行后可用非 DOTALL 正则安全匹配。
        let flat = normalized.replace("\n", " ")
        pumpTtml(flat, meta, strict, {line => lines.add(line)})
        return Lyrics(meta, lines, fileName: fileName)
    }
}

// 单趟扫描 TTML 扁平文本：先填元数据，再按 <p> 顺序逐条回调。
// 批量与流式共用；flat 需已把换行折叠为空格。
func pumpTtml(flat: String, meta: LyricMeta, strict: Bool, onLine: (LyricLine) -> Unit): Unit {
        fillTtmlMeta(flat, meta)
        let frameRate = ttmlFrameRate(flat)

        for (md in TTML_P_TAG.findAll(flat, group: true)) {
            let tag = md.matchString()
            let beginOpt: ?Int64 = match (attributeValue(tag, "begin")) {
                case Some(v) => parseTtmlTime(v, frameRate)
                case None => None
            }
            if (let None <- beginOpt) {
                if (strict) {
                    throw LrcException(ParseError.MalformedLine(tag, NoPosition))
                }
            }
            if (let Some(start) <- beginOpt) {
                let (bodyText, words) = parseTtmlParagraph(md.matchString(1), frameRate)
                if (!bodyText.isEmpty()) {
                    // 结束时间：优先 end，其次 begin + dur；都没有则为 -1（未知）。
                    var endMs = Int64(-1)
                    match (attributeValue(tag, "end")) {
                        case Some(v) =>
                            match (parseTtmlTime(v, frameRate)) {
                                case Some(e) => endMs = e
                                case None => ()
                            }
                        case None =>
                            match (attributeValue(tag, "dur")) {
                                case Some(v) =>
                                    match (parseTtmlTime(v, frameRate)) {
                                        case Some(d) => endMs = start + d
                                        case None => ()
                                    }
                                case None => ()
                            }
                    }
                    onLine(LyricLine(start, bodyText, words, end: endMs))
                }
            }
        }
}

// 提取 TTML 元数据：<title> 与 amll:meta（缺 title 时补 musicName/artists/album）。
func fillTtmlMeta(flat: String, meta: LyricMeta): Unit {
        match (extractTagContent(flat, TTML_TITLE_TAG)) {
            case Some(t) =>
                if (!t.trimAscii().isEmpty()) {
                    meta.title = t.trimAscii()
                }
            case None => ()
        }

        // amll-ttml-db（Apple Music 逐词歌词库）用 <amll:meta key=".." value=".."/> 描述元数据，
        // 没有 <title>；此处按 key 补全 title / artist / album（值保留原始大小写）。
        for (md in AMLL_META_TAG.findAll(flat)) {
            let tag = md.matchString()
            let key = match (AMLL_META_KEY.find(tag, group: true)) {
                case Some(k) => k.matchString(1)
                case None => continue
            }
            let value = match (AMLL_META_VALUE.find(tag, group: true)) {
                case Some(v) => v.matchString(1).trimAscii()
                case None => continue
            }
            if (value.isEmpty()) {
                continue
            }
            match (key.toLower()) {
                case "musicname" => if (meta.title.isEmpty()) { meta.title = value }
                case "artists" => if (meta.artist.isEmpty()) { meta.artist = value } else { meta.artist += "/" + value }
                case "album" => if (meta.album.isEmpty()) { meta.album = value }
                case _ => ()
            }
        }
}

// 读取 ttp:frameRate，缺省 30fps。
func ttmlFrameRate(flat: String): Int64 {
        match (TTML_FRAME_RATE.find(flat, group: true)) {
            case Some(md) =>
                match (Int64.tryParse(md.matchString(1))) {
                    case Some(v) where v > 0 => v
                    case _ => DEFAULT_FRAME_RATE
                }
            case None => DEFAULT_FRAME_RATE
        }
}

// 解析一个 <p> 的正文：提取逐字 <span begin> 时间与译文 span。
// 返回（行文本，逐字列表）。译文以换行附在行文本末尾；无译文时保持原文。
func parseTtmlParagraph(rawBody: String, frameRate: Int64): (String, ArrayList<LyricWord>) {
    let words = ArrayList<LyricWord>()
    let translations = ArrayList<String>()
    var cleaned = rawBody
    for (sm in TTML_SPAN_TAG.findAll(rawBody, group: true)) {
        let attrs = sm.matchString(1)
        let inner = stripMarkup(sm.matchString(2)).trimAscii()
        if (inner.isEmpty()) {
            continue
        }
        let role = match (attributeValue(attrs, "ttm:role")) {
            case Some(r) => r
            case None => ""
        }
        if (role.contains("translation")) {
            translations.add(inner)
            cleaned = cleaned.replace(sm.matchString(), "")
            continue
        }
        match (attributeValue(attrs, "begin")) {
            case Some(b) =>
                match (parseTtmlTime(b, frameRate)) {
                    case Some(wordStart) => words.add(LyricWord(wordStart, inner))
                    case None => ()
                }
            case None => ()
        }
    }
    var text = stripMarkup(cleaned).trimAscii()
    if (!translations.isEmpty() && !text.isEmpty()) {
        let sb = StringBuilder()
        sb.append(text)
        sb.append("\n")
        var first = true
        for (t in translations) {
            if (!first) {
                sb.append(" / ")
            }
            sb.append(t)
            first = false
        }
        text = sb.toString()
    }
    sort(words, by: {a: LyricWord, b: LyricWord => a.start.compare(b.start)}, stable: true)
    return (text, words)
}

// 解析 TTML begin 偏移为毫秒。
// 时钟形式复用 SRT/WebVTT 解析；无小数时补 ".000" 再解析。
// 偏移形式按 h/m/s/f 分段累加；帧按给定帧率换算。
func parseTtmlTime(raw: String, frameRate: Int64): ?Int64 {
    let s = raw.trimAscii()
    if (s.isEmpty()) {
        return None
    }
    if (s.contains(":")) {
        match (parseSrtTime(s)) {
            case Some(v) => return Some(v)
            case None => ()
        }
        match (parseWebVttTime(s)) {
            case Some(v) => return Some(v)
            case None => ()
        }
        if (!s.contains(".") && !s.contains(",")) {
            match (parseSrtTime(s + ".000")) {
                case Some(v) => return Some(v)
                case None => ()
            }
            match (parseWebVttTime(s + ".000")) {
                case Some(v) => return Some(v)
                case None => ()
            }
        }
        return None
    }
    // "1500ms" 必须先按毫秒处理，否则下面的单位正则会把它拆成 "1500m"（分钟）。
    if (s.endsWith("ms")) {
        if (let Some(num) <- Float64.tryParse(s[0..s.size - 2])) {
            return Some(Int64(num))
        }
    }
    // Apple Music / AMLL 导出的 TTML 直接以秒为单位写 begin（如 begin="1.278"），
    // 没有单位后缀；此处把纯数字按秒解析，否则这些行会被静默丢弃。
    if (let Some(seconds) <- Float64.tryParse(s)) {
        return Some(Int64(seconds * 1000.0 + 0.5))
    }
    var total = Float64(0)
    var count = 0
    for (md in TTML_TIME_UNIT.findAll(s, group: true)) {
        if (let Some(num) <- Float64.tryParse(md.matchString(1))) {
            let whole = md.matchString()
            let unit = whole[whole.size - 1..whole.size]
            let factor = match (unit) {
                case "h" => Float64(3600000)
                case "m" => Float64(60000)
                case "s" => Float64(1000)
                case "f" => Float64(1000) / Float64(frameRate)
                case _ => Float64(0)
            }
            total += num * factor
            count += 1
        }
    }
    if (count == 0) {
        return None
    }
    return Some(Int64(total))
}
