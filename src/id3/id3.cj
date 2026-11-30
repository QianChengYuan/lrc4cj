// ID3v2 内嵌歌词读取（v0.8.0 新增）。
//
// 目标：从 MP3 的 ID3v2 标签中提取 USLT（v2.3/v2.4）/ ULT（v2.2）帧的歌词文本，
// 复用本库已有的格式探测与解析器，得到与普通歌词文件一致的 `Lyrics`。
// 本版只读，不写回 ID3 标签。
//
// 支持的 ID3v2 版本：2.2 / 2.3 / 2.4。
// 帧文本编码：Latin-1(0) / UTF-16 with BOM(1) / UTF-16BE(2) / UTF-8(3)。
// 支持 unsynchronisation（标签级 0x80 标志与 v2.4 帧级标志），空歌词帧会跳过继续找下一帧。
// v0.12.0 起也读取 SYLT（v2.2 为 SLT）同步歌词帧，见 parseId3Sylt。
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
    for ((_, major, payload) in collectFrames(data, ["USLT", "ULT"])) {
        match (parseLyricsFrame(payload, major)) {
            case Some(result) =>
                // 空歌词帧（有些文件用空 USLT 占位）继续找下一帧
                if (!result.text.trimAscii().isEmpty()) {
                    return Some(result)
                }
            case None => ()
        }
    }
    return None
}

// 从 MP3 文件读取 ID3v2 SYLT 同步歌词。IO 失败抛 LrcException(IoError)；无帧返回 None。
public func parseId3Sylt(path: String): ?Id3Sylt {
    let bytes = try {
        File.readFrom(Path(path))
    } catch (e: Exception) {
        throw LrcException(ParseError.IoError("读取 MP3 文件失败: ${path} (${e.message})", NoPosition))
    }
    return parseId3SyltBytes(bytes)
}

// 从内存中的 MP3 字节解析 ID3v2 SYLT 同步歌词。
// 帧结构：编码(1) + 语言(3) + 时间戳格式(1) + 内容类型(1) + 描述(终止符) + 重复的 [文本(终止符) + 时间戳(4 字节大端)]。
// 时间戳格式 1 为毫秒（写入 start）；格式 2 为 MPEG 帧号，本库不做声道/帧率换算，
// 此时 start 置 0，调用方可读取 timestampFormat 自行换算。
public func parseId3SyltBytes(data: Array<UInt8>): ?Id3Sylt {
    for ((_, major, payload) in collectFrames(data, ["SYLT", "SLT"])) {
        match (parseSyltFrame(payload, major)) {
            case Some(result) =>
                if (!result.lyrics.lines.isEmpty()) {
                    return Some(result)
                }
            case None => ()
        }
    }
    return None
}

// SYLT 解析结果。
public struct Id3Sylt {
    public let version: Int64          // ID3v2 主版本号：2 / 3 / 4
    public let language: String        // ISO-639-2 语言码
    public let description: String     // 内容描述（常为空）
    public let contentType: Int64      // 1=歌词 2=文本 3=歌词（其它）
    public let timestampFormat: Int64  // 1=毫秒 2=MPEG 帧
    public let lyrics: Lyrics          // 已按 SYLT 条目构造的歌词（timestampFormat=2 时 start 为 0）

    public init(version: Int64, language: String, description: String, contentType: Int64, timestampFormat: Int64, lyrics: Lyrics) {
        this.version = version
        this.language = language
        this.description = description
        this.contentType = contentType
        this.timestampFormat = timestampFormat
        this.lyrics = lyrics
    }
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

// 收集指定 ID 的帧：返回 (帧 ID, 主版本, 已还原 unsync 的帧体)。
// 帧体越界时停止扫描（保留此前已收集的帧），与旧实现的宽松边界策略一致。
func collectFrames(data: Array<UInt8>, wanted: Array<String>): ArrayList<(String, Int64, Array<UInt8>)> {
    let out = ArrayList<(String, Int64, Array<UInt8>)>()
    let header = match (parseId3Header(data)) {
        case Some(h) => h
        case None => return out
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
            return out
        }
        if (wanted.contains(id)) {
            // ID3v2.4 允许帧级 unsynchronisation（帧标志第二字节 0x02）；
            // v2.3 只有标签级标志，标签级 unsync 作用于整个标签，但实现上按帧还原即可。
            let frameUnsync = tagUnsync || (major == 4 && (data[offset + idLen + 4 + 1] & UInt8(0x02)) != UInt8(0))
            var payload = data[offset + headerLen..offset + headerLen + frameSize]
            if (frameUnsync) {
                payload = deUnsynchronize(payload)
            }
            out.add((id, major, payload))
        }
        offset += headerLen + frameSize
    }
    return out
}

// 解析 SYLT 帧体。
func parseSyltFrame(frame: Array<UInt8>, version: Int64): ?Id3Sylt {
    if (frame.size < 6) {
        return None
    }
    let encoding = frame[0]
    let language = String.fromUtf8(frame[1..4])
    let timestampFormat = Int64(frame[4])
    let contentType = Int64(frame[5])

    var pos = Int64(6)
    // 描述字段
    let descPair = match (readTerminatedField(frame, pos, encoding)) {
        case Some(p) => p
        case None => return None
    }
    let descBytes = descPair[0]
    pos = descPair[1]
    let description = match (decodeId3Text(descBytes, encoding)) {
        case Some(v) => v
        case None => ""
    }

    let lines = ArrayList<LyricLine>()
    while (pos + 4 <= frame.size) {
        let textPair = match (readTerminatedField(frame, pos, encoding)) {
            case Some(p) => p
            case None => break
        }
        let textBytes = textPair[0]
        pos = textPair[1]
        if (pos + 4 > frame.size) {
            break
        }
        let timestamp = bigEndianInt(frame, pos, 4)
        pos += 4
        let text = match (decodeId3Text(textBytes, encoding)) {
            case Some(v) => v
            case None => ""
        }
        if (text.isEmpty()) {
            continue
        }
        // 格式 2 为 MPEG 帧号，未做帧率换算，start 留 0 由调用方按 timestampFormat 处理。
        let start = if (timestampFormat == 1) { timestamp } else { Int64(0) }
        lines.add(LyricLine(start, text, ArrayList<LyricWord>()))
    }

    let meta = LyricMeta()
    if (!description.isEmpty()) {
        meta.title = description
    }
    return Some(Id3Sylt(version, language, description, contentType, timestampFormat, Lyrics(meta, lines)))
}

// 读取一个以 0x00（UTF-16 为 0x00 0x00）结尾的字段，返回 (字段字节, 下一位置)。
func readTerminatedField(frame: Array<UInt8>, start: Int64, encoding: UInt8): ?(Array<UInt8>, Int64) {
    let wide = encoding == UInt8(1) || encoding == UInt8(2)
    var i = start
    if (wide) {
        while (i + 1 < frame.size) {
            if (frame[i] == UInt8(0) && frame[i + 1] == UInt8(0)) {
                return Some((frame[start..i], i + 2))
            }
            i += 2
        }
        return None
    }
    while (i < frame.size) {
        if (frame[i] == UInt8(0)) {
            return Some((frame[start..i], i + 1))
        }
        i += 1
    }
    return None
}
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
