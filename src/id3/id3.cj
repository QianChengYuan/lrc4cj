// ID3v2 内嵌歌词读取（v0.8.0 新增）。
//
// 目标：从 MP3 的 ID3v2 标签中提取 USLT（v2.3/v2.4）/ ULT（v2.2）帧的歌词文本，
// 复用本库已有的格式探测与解析器，得到与普通歌词文件一致的 `Lyrics`。
// 本版只读，不写回 ID3 标签。
//
// 支持的 ID3v2 版本：2.2 / 2.3 / 2.4。
// 帧文本编码：Latin-1(0) / UTF-16 with BOM(1) / UTF-16BE(2) / UTF-8(3)。
// 支持 unsynchronisation（标签级 0x80 标志与 v2.4 帧级标志），空歌词帧会跳过继续找下一帧。
package lrc4cj.id3

import std.collection.*
import std.fs.*
import lrc4cj.core.*
import lrc4cj.model.*
import lrc4cj.encoding.decodeWithCharset

// 从 MP3 文件读取 ID3v2 内嵌歌词。IO 失败抛 LrcException(IoError)；无标签/无歌词帧返回 None。
public func parseId3Lyrics(path: String): ?Id3Lyrics {
    let bytes = try {
        File.readFrom(Path(path))
    } catch (e: Exception) {
        throw LrcException(ParseError.IoError("读取 MP3 文件失败: ${path} (${e.message})", NoPosition))
    }
    return parseId3LyricsBytes(bytes)
}

// 从内存中的 MP3 字节解析 ID3v2 内嵌歌词。无标签/无歌词帧/解码失败返回 None。
public func parseId3LyricsBytes(data: Array<UInt8>): ?Id3Lyrics {
    let header = match (parseId3Header(data)) {
        case Some(h) => h
        case None => return None
    }
    let (major, flags, tagSize) = header

    var offset = 10
    let frameEnd = if (10 + tagSize < data.size) { 10 + tagSize } else { data.size }

    // 扩展头：v2.3 长度为 4 字节普通整数；v2.4 为 syncsafe 且包含自身长度。
    if ((flags & UInt8(0x40)) != UInt8(0) && offset + 4 <= frameEnd) {
        let extLen = if (major == 4) {
            syncSafeInt(data, offset)
        } else {
            bigEndianInt(data, offset, 4)
        }
        if (extLen > 0 && offset + extLen <= frameEnd) {
            offset += extLen
        }
    }

    let idLen = if (major == 2) { 3 } else { 4 }
    let headerLen = if (major == 2) { 6 } else { 10 }
    let tagUnsync = (flags & UInt8(0x80)) != UInt8(0)
    while (offset + headerLen <= frameEnd) {
        let id = String.fromUtf8(data[offset..offset + idLen])
        let frameSize = if (major == 4) {
            syncSafeInt(data, offset + idLen)
        } else if (major == 3) {
            bigEndianInt(data, offset + idLen, 4)
        } else {
            bigEndianInt(data, offset + idLen, 3)
        }
        // 帧体不得越过标签边界（frameEnd），否则说明是伪造/损坏帧
        if (frameSize <= 0 || offset + headerLen + frameSize > frameEnd) {
            return None
        }
        if (id == "USLT" || id == "ULT") {
            // ID3v2.4 允许帧级 unsynchronisation（帧标志第二字节 0x02）；
            // v2.3 只有标签级标志，标签级 unsync 作用于整个标签，但实现上按帧还原即可。
            let frameUnsync = tagUnsync || (major == 4 && (data[offset + idLen + 4 + 1] & UInt8(0x02)) != UInt8(0))
            var payload = data[offset + headerLen..offset + headerLen + frameSize]
            if (frameUnsync) {
                payload = deUnsynchronize(payload)
            }
            match (parseLyricsFrame(payload, major)) {
                case Some(result) =>
                    // 空歌词帧（有些文件用空 USLT 占位）继续找下一帧
                    if (!result.text.trimAscii().isEmpty()) {
                        return Some(result)
                    }
                case None => ()
            }
        }
        offset += headerLen + frameSize
    }
    return None
}

// unsynchronisation 还原：把 0xFF 0x00 还原为 0xFF（ID3v2 规定的字节填充）。
func deUnsynchronize(bytes: Array<UInt8>): Array<UInt8> {
    let out = ArrayList<UInt8>()
    var i = 0
    while (i < bytes.size) {
        out.add(bytes[i])
        if (bytes[i] == UInt8(0xFF) && i + 1 < bytes.size && bytes[i + 1] == UInt8(0x00)) {
            i += 2
        } else {
            i += 1
        }
    }
    return out.toArray()
}

// ID3 内嵌歌词的解析结果。
public struct Id3Lyrics {
    public let version: Int64          // ID3v2 主版本号：2 / 3 / 4
    public let language: String        // ISO-639-2 语言码，如 "eng" / "zho"
    public let description: String     // 帧的描述字段（可能为空）
    public let text: String            // 原始歌词文本
    public let lyrics: Lyrics          // 解析后的歌词（按文本格式自动分派）

    public init(version: Int64, language: String, description: String, text: String, lyrics: Lyrics) {
        this.version = version
        this.language = language
        this.description = description
        this.text = text
        this.lyrics = lyrics
    }
}

// 解析 ID3v2 头，返回 (主版本, 标志, 标签大小)。syncsafe 整数不含头部的 10 字节。
func parseId3Header(data: Array<UInt8>): ?(Int64, UInt8, Int64) {
    if (data.size < 10) {
        return None
    }
    if (data[0] != UInt8(0x49) || data[1] != UInt8(0x44) || data[2] != UInt8(0x33)) {
        return None
    }
    let major = Int64(data[3])
    if (major != 2 && major != 3 && major != 4) {
        return None
    }
    return Some((major, data[5], syncSafeInt(data, 6)))
}

// syncsafe 整数：每字节仅低 7 位有效，共 28 位。ID3v2.4 的标签大小与帧大小使用此编码。
func syncSafeInt(data: Array<UInt8>, offset: Int64): Int64 {
    var value: Int64 = 0
    for (i in 0..4) {
        value = (value << 7) | Int64(data[offset + i] & UInt8(0x7F))
    }
    return value
}

// 普通大端整数。
func bigEndianInt(data: Array<UInt8>, offset: Int64, count: Int64): Int64 {
    var value: Int64 = 0
    for (i in 0..count) {
        value = (value << 8) | Int64(data[offset + i])
    }
    return value
}

// 解析 USLT / ULT 帧：编码字节 + 3 字节语言 + 描述（以 0/00 结束）+ 歌词正文。
func parseLyricsFrame(frame: Array<UInt8>, version: Int64): ?Id3Lyrics {
    if (frame.size < 4) {
        return None
    }
    let frameEnd = frame.size
    let encoding = frame[0]
    let language = String.fromUtf8(frame[1..4])

    var descEnd = 4
    if (encoding == 1 || encoding == 2) {
        while (descEnd + 1 < frameEnd && !(frame[descEnd] == UInt8(0) && frame[descEnd + 1] == UInt8(0))) {
            descEnd += 2
        }
        if (descEnd + 1 >= frameEnd) {
            return None
        }
        descEnd += 2
    } else {
        while (descEnd < frameEnd && frame[descEnd] != UInt8(0)) {
            descEnd += 1
        }
        if (descEnd >= frameEnd) {
            return None
        }
        descEnd += 1
    }

    let descBytes = frame[4..descEnd - 1]
    let textBytes = frame[descEnd..frameEnd]
    let description = match (decodeId3Text(descBytes, encoding)) {
        case Some(v) => v
        case None => return None
    }
    let text = match (decodeId3Text(textBytes, encoding)) {
        case Some(v) => v
        case None => return None
    }
    let lyrics = parseEmbeddedText(text)
    return Some(Id3Lyrics(version, language, description, text, lyrics))
}

// 按 ID3 文本编码字节解码。Latin-1 手动映射（0x00-0xFF 与 Unicode 码点一一对应）；
// UTF-16 交给 decodeWithCharset 并剥离 BOM。
func decodeId3Text(bytes: Array<UInt8>, encoding: UInt8): ?String {
    try {
        if (encoding == UInt8(0)) {
            let runes = ArrayList<Rune>()
            for (b in bytes) {
                runes.add(Rune(UInt32(b)))
            }
            return Some(String(runes.toArray()))
        }
        if (encoding == UInt8(1)) {
            if (bytes.size >= 2 && bytes[0] == UInt8(0xFE) && bytes[1] == UInt8(0xFF)) {
                return Some(decodeWithCharset(bytes, charsetName: "utf-16be"))
            }
            return Some(decodeWithCharset(bytes, charsetName: "utf-16le"))
        }
        if (encoding == UInt8(2)) {
            return Some(decodeWithCharset(bytes, charsetName: "utf-16be"))
        }
        return Some(decodeWithCharset(bytes, charsetName: "utf-8"))
    } catch (_: Exception) {
        return None
    }
}

// 按文本内容分派解析器；无法识别时按纯文本歌词（时间轴置 0）。
func parseEmbeddedText(text: String): Lyrics {
    match (detectFormat(text.toArray())) {
        case LyricFormat.Lrc => return LrcParser().parseText(text)
        case LyricFormat.Srt => return SrtParser().parseText(text)
        case LyricFormat.WebVtt => return WebVttParser().parseText(text)
        case _ => return LrcParser().parsePlain(text)
    }
}
