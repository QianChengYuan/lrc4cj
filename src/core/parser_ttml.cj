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
// - begin 支持时钟形式（HH:MM:SS.mmm / MM:SS.mmm，可省略小数）、
//   偏移形式（1.5s / 1500ms / 1m30s / 2h）与帧形式（10f）；
// - 帧率从 ttp:frameRate 读取，缺省 30fps（无帧率信息的 TTML 以 30 为行业常见默认值）；
// - end / dur 丢弃（Lyrics 模型仅含 start）；
// - 行内 <span>/<br> 仅剥标记，<br> 转换行，不渲染样式；
// - <title> 写入 meta.title；本版只做解析，不支持序列化。
package lrc4cj.core

import std.regex.*
import std.collection.*
import std.convert.*
import lrc4cj.model.*
import lrc4cj.encoding.decodeText

private let TTML_P_TAG = Regex(#"<[Pp]\b[^>]*>(.*?)</[Pp]>"#)
private let TTML_TIME_UNIT = Regex(#"(\d+(?:\.\d+)?)[hmsf]"#)
private let TTML_FRAME_RATE = Regex(#"frameRate\s*=\s*["']?(\d+)["']?"#)
private let TTML_TITLE_TAG = Regex(#"<(?:[Tt][Tt]:)?[Tt][Ii][Tt][Ll][Ee][^>]*>"#)

// 缺省帧率：TTML 未声明 ttp:frameRate 时按 30fps 换算帧偏移。
private let DEFAULT_FRAME_RATE: Int64 = 30

public class TtmlParser <: DocumentParser<Lyrics> {
    public init() {}

    // 从文件解析：读字节 → 解码（自动检测编码，GBK 回落）→ parseText
    public func parse(path: String): Lyrics {
        let bytes = readAllBytes(path)
        let text = decodeText(bytes, fallbackGbk: true, autoDetect: true)
        return parseText(text, fileName: Some(path))
    }

    public func detect(content: Array<UInt8>): Bool {
        return detectFormat(content) == LyricFormat.Ttml
    }

    // 从文本解析。fileName 用于 bestTitle()/bestArtist() 兜底推断。
    public func parseText(text: String, fileName!: ?String = None): Lyrics {
        let meta = LyricMeta()
        let lines = ArrayList<LyricLine>()
        let normalized = normalizeLineEndings(text)
        // <p> 正文通常是单行内联文本；折叠换行后可用非 DOTALL 正则安全匹配。
        let flat = normalized.replace("\n", " ")

        match (extractTagContent(flat, TTML_TITLE_TAG)) {
            case Some(t) => meta.title = t
            case None => ()
        }

        let frameRate = match (TTML_FRAME_RATE.find(flat, group: true)) {
            case Some(md) =>
                match (Int64.tryParse(md.matchString(1))) {
                    case Some(v) where v > 0 => v
                    case _ => DEFAULT_FRAME_RATE
                }
            case None => DEFAULT_FRAME_RATE
        }

        for (md in TTML_P_TAG.findAll(flat, group: true)) {
            let tag = md.matchString()
            let beginOpt: ?Int64 = match (attributeValue(tag, "begin")) {
                case Some(v) => parseTtmlTime(v, frameRate)
                case None => None
            }
            if (let Some(start) <- beginOpt) {
                let body = stripMarkup(md.matchString(1)).trimAscii()
                if (!body.isEmpty()) {
                    lines.add(LyricLine(start, body, ArrayList<LyricWord>()))
                }
            }
        }
        return Lyrics(meta, lines, fileName: fileName)
    }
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
