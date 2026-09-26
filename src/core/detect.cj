// 格式探测、解析器统一接口、共用 IO 与文本工具。
// 设计方案第 9 节：DocumentParser 为 docparser4cj / epub4cj 预留抽象。
package lrc4cj.core

import std.regex.*
import std.deriving.*
import std.fs.*
import lrc4cj.encoding.decodeText
import lrc4cj.model.LrcException
import lrc4cj.model.ParseError
import lrc4cj.model.NoPosition

// 歌词/字幕格式种类
@Derive[Equatable]
public enum LyricFormat {
    | Lrc
    | Srt
    | WebVtt
    | Ass
    | Unknown
}

// LRC 特征：行内含 [mm:ss.xx] 时间标签（ASCII 结构，正则安全）
private let LRC_HINT = Regex(#"\[\d{1,3}:\d{1,2}[.:]\d{1,3}\]"#)

// 解析器统一接口（设计方案第 9 节预留抽象）。
// parse 从文件路径读取并解析，可能抛 LrcException；
// detect 判断字节流是否为该解析器支持的格式。
public interface DocumentParser<T> {
    func parse(path: String): T
    func detect(content: Array<UInt8>): Bool
}

// 探测字节流的歌词/字幕格式。
// 编码问题（UTF-16 BOM、非法 UTF-8）不抛异常，返回 Unknown；
// 调用方如需严格解码应使用 LrcParser/SrtParser.parse，那里会抛 EncodingError。
public func detectFormat(content: Array<UInt8>): LyricFormat {
    let text = match (decodeTextCatch(content)) {
        case Some(t) => t
        case None => return LyricFormat.Unknown
    }
    // SRT 特征：含 "-->"
    if (text.contains("-->")) {
        // WebVTT 特征：首行以 "WEBVTT" 开头
        let firstLine = match (text.lines().iterator().next()) {
            case Some(line) => line.trimAscii()
            case None => ""
        }
        if (firstLine.startsWith("WEBVTT")) {
            return LyricFormat.WebVtt
        }
        return LyricFormat.Srt
    }
    // LRC 特征：含 [mm:ss.xx] 时间标签
    if (let Some(_) <- LRC_HINT.find(text)) {
        return LyricFormat.Lrc
    }
    // ASS/SSA 特征：含 [Script Info] 区段头
    if (text.contains("[Script Info]")) {
        return LyricFormat.Ass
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
func normalizeLineEndings(text: String): String {
    return text.replace("\r\n", "\n").replace("\r", "\n")
}

// 包装 decodeText，捕获异常转 Option（探测场景不抛错）。
// 启用 GBK 回落：GBK 编码文件也能被正确探测格式。
func decodeTextCatch(content: Array<UInt8>): ?String {
    try {
        return Some(decodeText(content, fallbackGbk: true))
    } catch (_) {
        return None
    }
}
