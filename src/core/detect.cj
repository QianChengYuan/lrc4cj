// 格式探测、解析器统一接口、共用 IO 与文本工具。
// 设计方案第 9 节：DocumentParser 为 docparser4cj / epub4cj 预留抽象。
package lrc4cj.core

import std.regex.*
import std.fs.*
import lrc4cj.encoding.decodeText
import lrc4cj.model.LrcException
import lrc4cj.model.ParseError
import lrc4cj.model.NoPosition

// 歌词/字幕格式种类
// 手写 Equatable 而非 @Derive[Equatable]：避免 IDE 语言服务器无法展开 Derive 宏时，
// 把所有引用该枚举的位置误报为「类型未声明 / 语法错误」。
public enum LyricFormat <: Equatable<LyricFormat> & ToString {
    | Lrc
    | Srt
    | WebVtt
    | Ass
    | Smi    // v0.8.0 新增：SAMSI / SMI（三星老字幕格式）
    | Ttml   // v0.8.0 新增：TTML / DFXP（XML 定时文本）
    | Unknown

    public operator func ==(rhs: LyricFormat): Bool {
        match ((this, rhs)) {
            case (LyricFormat.Lrc, LyricFormat.Lrc) => true
            case (LyricFormat.Srt, LyricFormat.Srt) => true
            case (LyricFormat.WebVtt, LyricFormat.WebVtt) => true
            case (LyricFormat.Ass, LyricFormat.Ass) => true
            case (LyricFormat.Smi, LyricFormat.Smi) => true
            case (LyricFormat.Ttml, LyricFormat.Ttml) => true
            case (LyricFormat.Unknown, LyricFormat.Unknown) => true
            case _ => false
        }
    }

    public func toString(): String {
        match (this) {
            case LyricFormat.Lrc => "LRC"
            case LyricFormat.Srt => "SRT"
            case LyricFormat.WebVtt => "WebVTT"
            case LyricFormat.Ass => "ASS/SSA"
            case LyricFormat.Smi => "SMI/SAMI"
            case LyricFormat.Ttml => "TTML/DFXP"
            case LyricFormat.Unknown => "Unknown"
        }
    }
}

// LRC 特征：行内含 [mm:ss.xx] 时间标签（ASCII 结构，正则安全）
private let LRC_HINT = Regex(#"\[\d{1,3}:\d{1,2}[.:]\d{1,3}\]"#)
// LRC 特征（无小数）：[mm:ss]
private let LRC_HINT_NOFRAC = Regex(#"\[\d{1,3}:\d{1,2}\]"#)
// SMI 特征：<SAMI 根标签（大小写不敏感）
private let SMI_HINT = Regex(#"<[Ss][Aa][Mm][Ii]\b"#)
// TTML 特征：<tt 根标签（可带 tt: 前缀），且含 begin 属性
private let TTML_HINT = Regex(#"<[Tt][Tt](?::[Tt][Tt])?[\s>]"#)

// 解析器统一接口（设计方案第 9 节预留抽象）。
// parse 从文件路径读取并解析，可能抛 LrcException；
// detect 判断字节流是否为该解析器支持的格式。
public interface DocumentParser<T> {
    func parse(path: String): T
    func detect(content: Array<UInt8>): Bool
}

// 探测字节流的歌词/字幕格式。
// 内部对非法 UTF-8 / UTF-16 BOM 使用自动编码检测，仅当完全无法解码时返回 Unknown；
// 解析器 parse 已同步启用 autoDetect，因此探测成功的格式通常可直接解析。
public func detectFormat(content: Array<UInt8>): LyricFormat {
    let text = match (decodeTextCatch(content)) {
        case Some(t) => t
        case None => return LyricFormat.Unknown
    }
    // WebVTT 特征：首行以 "WEBVTT" 开头（须先于 LRC/SRT 判定）
    let firstLine = match (text.lines().iterator().next()) {
        case Some(line) => line.trimAscii()
        case None => ""
    }
    if (firstLine.startsWith("WEBVTT")) {
        return LyricFormat.WebVtt
    }
    // LRC 特征：含 [mm:ss.xx] 或 [mm:ss] 时间标签。
    // 先于 "-->" 判定：LRC 正文里出现 "-->" 时不应被误判为 SRT。
    if (let Some(_) <- LRC_HINT.find(text)) {
        return LyricFormat.Lrc
    }
    if (let Some(_) <- LRC_HINT_NOFRAC.find(text)) {
        return LyricFormat.Lrc
    }
    // SRT 特征：含 "-->"
    if (text.contains("-->")) {
        return LyricFormat.Srt
    }
    // ASS/SSA 特征：含 [Script Info] 区段头
    if (text.contains("[Script Info]")) {
        return LyricFormat.Ass
    }
    // SMI 特征：<SAMI> 根标签 + <SYNC Start=...>
    if (let Some(_) <- SMI_HINT.find(text)) {
        return LyricFormat.Smi
    }
    // TTML 特征：<tt> 根标签 + begin 属性（避免与 HTML <title> 等混淆）
    if (text.contains("begin=") || text.contains("begin =")) {
        if (let Some(_) <- TTML_HINT.find(text)) {
            return LyricFormat.Ttml
        }
    }
    return LyricFormat.Unknown
}

// 读取文件全部字节。失败抛 LrcException(IoError)。
func readAllBytes(path: String): Array<UInt8> {
    try {
        return File.readFrom(Path(path))
    } catch (e: Exception) {
        throw LrcException(ParseError.IoError("读取文件失败: ${path} (${e.message})", NoPosition))
    }
}

// 规范换行：CRLF / CR 统一为 LF。
// 大文件优化（v0.8.0）：LF-only 输入（绝大多数 LRC/字幕）直接返回原串，
// 避免两次全量 replace 产生的两份临时拷贝。
func normalizeLineEndings(text: String): String {
    if (!text.contains("\r")) {
        return text
    }
    return text.replace("\r\n", "\n").replace("\r", "\n")
}

// 包装 decodeText，捕获异常转 Option（探测场景不抛错）。
// 启用 GBK 回落：GBK 编码文件也能被正确探测格式。
// v0.7.0：严格路径失败后再试 autoDetect，使 UTF-16/Big5/Shift_JIS 文件也能被探测到格式。
func decodeTextCatch(content: Array<UInt8>): ?String {
    try {
        let strict = decodeText(content, fallbackGbk: true)
        // 无 BOM 的 UTF-16 ASCII 字节流也是合法 UTF-8，严格路径不会抛错，
        // 但解出的文本夹带 NUL —— 此时必须走自动检测，否则格式探测会失败。
        if (!strict.contains("\u{0000}")) {
            return Some(strict)
        }
    } catch (_) {
    }
    try {
        return Some(decodeText(content, autoDetect: true))
    } catch (_) {
        return None
    }
}
