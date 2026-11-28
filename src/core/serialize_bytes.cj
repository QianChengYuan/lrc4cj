// 序列化的字节出口：把"格式序列化"与"输出编码"合成一步，直接产出可写盘的字节流。
//
// 为什么单独一层：`serializer.cj` 的出口一律是 `String`，刻意不假设落盘编码（库内不做
// 隐式 UTF-8 假设）；而真实场景里"输出成 GBK 的 LRC 给车机/老播放器"是高频需求。
// 两者分开后，调用方要么拿 String（自己决定编码），要么直接拿字节（在这里指定编码）。
//
// 对偶关系：本文件 ≈ core 层的 `encodeText`，`encoding.decodeText` ≈ 解析入口的解码侧。
package lrc4cj.core

import lrc4cj.model.*
import lrc4cj.encoding.encodeText

// 按 format 序列化 lyrics，再按 outputEncoding 编码为字节流。
//
// format: `LyricFormat.Lrc` / `.Srt` / `.WebVtt`；
//         `.Ass` / `.Smi` / `.Ttml`（当前只支持解析，不支持序列化）与 `.Unknown` 抛 LrcException(UnsupportedFormat)。
// outputEncoding: 见 `encodeText`（"utf-8" / "gbk" / "gb18030" / "utf-16le" / "big5" / "shift_jis" …）。
// defaultLastDurationMs: 末行结束时间的估算时长，仅 SRT / WebVTT 输出用到。
//
// 输出不含 BOM（与 `encodeText` 一致）。UTF-8 带 BOM 或 UTF-16 需要 BOM 时由调用方自行前置。
//
// 抛出：LrcException —— 格式不支持序列化，或编码名无法识别。
public func serializeBytes(lyrics: Lyrics, format!: LyricFormat, outputEncoding!: String = "utf-8",
    defaultLastDurationMs!: Int64 = DEFAULT_LAST_DURATION_MS): Array<UInt8> {
    let text = match (format) {
        case LyricFormat.Lrc => serializeLrc(lyrics)
        case LyricFormat.Srt => serializeSrt(lyrics, defaultLastDurationMs: defaultLastDurationMs)
        case LyricFormat.WebVtt => serializeWebVtt(lyrics, defaultLastDurationMs: defaultLastDurationMs)
        case LyricFormat.Ass => throw LrcException(
            ParseError.UnsupportedFormat("ASS/SSA 目前仅支持解析，不支持序列化", NoPosition))
        case LyricFormat.Smi => throw LrcException(
            ParseError.UnsupportedFormat("SMI/SAMI 目前仅支持解析，不支持序列化", NoPosition))
        case LyricFormat.Ttml => throw LrcException(
            ParseError.UnsupportedFormat("TTML/DFXP 目前仅支持解析，不支持序列化", NoPosition))
        case LyricFormat.Unknown => throw LrcException(
            ParseError.UnsupportedFormat("格式未知（Unknown），无法序列化", NoPosition))
    }
    return encodeText(text, charsetName: outputEncoding)
}
