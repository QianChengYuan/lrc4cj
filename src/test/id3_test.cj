// ID3v2 内嵌歌词读取单元测试（v0.8.0 新增）。
//
// 用内存字节构造 ID3v2.2 / 2.3 / 2.4 标签，覆盖 USLT/ULT 帧、
// 四种文本编码、无标签/无歌词帧的容错，以及解析后歌词的格式分派。
//
// 断言使用普通函数而非 @Expect 宏：IDE 语言服务器对本文件尚未建立测试宏索引，
// 会把 @Expect 误报为未声明标识符；编译器与 cjpm test 两种方式均可正常运行。
package lrc4cj.test

import std.collection.*
import lrc4cj.id3.*
import lrc4cj.core.*
import lrc4cj.model.*

func expectEq<T>(actual: T, expected: T, label: String): Unit where T <: Equatable<T> & ToString {
    if (actual != expected) {
        throw IllegalArgumentException("断言失败 ${label}: 实际 ${actual}，期望 ${expected}")
    }
}

func appendBytes(dst: ArrayList<UInt8>, src: Array<UInt8>): Unit {
    for (b in src) {
        dst.add(b)
    }
}

func syncSafeBytes(size: Int64): Array<UInt8> {
    return [
        UInt8((size >> 21) & 0x7F),
        UInt8((size >> 14) & 0x7F),
        UInt8((size >> 7) & 0x7F),
        UInt8(size & 0x7F)
    ]
}

func bigEndianBytes(size: Int64, count: Int64): Array<UInt8> {
    let arr = ArrayList<UInt8>()
    var shift = (count - 1) * 8
    while (shift >= 0) {
        arr.add(UInt8((size >> shift) & 0xFF))
        shift -= 8
    }
    return arr.toArray()
}

// 构造 ID3v2 标签：version 为 2/3/4，frames 为已构造好的帧字节
func id3Tag(version: UInt8, frames: Array<UInt8>): Array<UInt8> {
    let tag = ArrayList<UInt8>()
    tag.add(UInt8(0x49)) // I
    tag.add(UInt8(0x44)) // D
    tag.add(UInt8(0x33)) // 3
    tag.add(version)
    tag.add(UInt8(0))
    tag.add(UInt8(0))
    appendBytes(tag, syncSafeBytes(frames.size))
    appendBytes(tag, frames)
    // 末尾补一点 MPEG 音频数据，验证帧边界按标签大小而非文件末尾计算
    tag.add(UInt8(0xFF))
    tag.add(UInt8(0xFB))
    return tag.toArray()
}

// 构造 USLT（v2.3/v2.4）或 ULT（v2.2）帧
func lyricsFrame(version: UInt8, encoding: UInt8, language: Array<UInt8>, description: Array<UInt8>,
    text: Array<UInt8>): Array<UInt8> {
    let body = ArrayList<UInt8>()
    body.add(encoding)
    appendBytes(body, language)
    appendBytes(body, description)
    if (encoding == UInt8(1) || encoding == UInt8(2)) {
        body.add(UInt8(0))
        body.add(UInt8(0))
    } else {
        body.add(UInt8(0))
    }
    appendBytes(body, text)

    let frame = ArrayList<UInt8>()
    if (version == UInt8(2)) {
        appendBytes(frame, "ULT".toArray())
        appendBytes(frame, bigEndianBytes(body.size, 3))
    } else {
        appendBytes(frame, "USLT".toArray())
        if (version == UInt8(4)) {
            appendBytes(frame, syncSafeBytes(body.size))
        } else {
            appendBytes(frame, bigEndianBytes(body.size, 4))
        }
        frame.add(UInt8(0))
        frame.add(UInt8(0))
    }
    appendBytes(frame, body.toArray())
    return frame.toArray()
}

// 断言解析成功并取出结果；None 时 getOrThrow 抛异常，测试即失败。
func mustParse(data: Array<UInt8>): Id3Lyrics {
    return parseId3LyricsBytes(data).getOrThrow()
}

let lrcText = "[ti:内嵌标题]\n[00:01.00]第一行\n[00:02.50]第二行"
let langEng = [UInt8(0x65), UInt8(0x6E), UInt8(0x67)]

@Test
class Id3ParserTests {
    @TestCase
    func v23Utf8Lrc() {
        let frame = lyricsFrame(UInt8(3), UInt8(3), langEng, Array<UInt8>(), lrcText.toArray())
        let found = mustParse(id3Tag(UInt8(3), frame))
        expectEq(found.version, 3, "version")
        expectEq(found.language, "eng", "language")
        expectEq(found.description, "", "description")
        expectEq(found.text, lrcText, "text")
        expectEq(found.lyrics.lines.size, 2, "lines.size")
        expectEq(found.lyrics.lines[0].start, 1000, "lines[0].start")
        expectEq(found.lyrics.lines[0].text, "第一行", "lines[0].text")
        expectEq(found.lyrics.meta.title, "内嵌标题", "meta.title")
    }

    @TestCase
    func v24SyncSafeSize() {
        let frame = lyricsFrame(UInt8(4), UInt8(3), langEng, "desc".toArray(), lrcText.toArray())
        let found = mustParse(id3Tag(UInt8(4), frame))
        expectEq(found.version, 4, "version")
        expectEq(found.description, "desc", "description")
        expectEq(found.lyrics.lines.size, 2, "lines.size")
    }

    @TestCase
    func v22UltFrame() {
        let frame = lyricsFrame(UInt8(2), UInt8(3), langEng, Array<UInt8>(), lrcText.toArray())
        let found = mustParse(id3Tag(UInt8(2), frame))
        expectEq(found.version, 2, "version")
        expectEq(found.lyrics.lines.size, 2, "lines.size")
    }

    @TestCase
    func latin1Encoding() {
        let asciiText = "[00:01.00]hello"
        let frame = lyricsFrame(UInt8(3), UInt8(0), langEng, Array<UInt8>(), asciiText.toArray())
        let found = mustParse(id3Tag(UInt8(3), frame))
        expectEq(found.text, asciiText, "text")
        expectEq(found.lyrics.lines[0].text, "hello", "lines[0].text")
    }

    // UTF-16BE with BOM（编码字节 1）：你好 → FE FF 4F 60 59 7D
    @TestCase
    func utf16BeWithBom() {
        let textBytes = [UInt8(0xFE), UInt8(0xFF), UInt8(0x4F), UInt8(0x60), UInt8(0x59), UInt8(0x7D)]
        let frame = lyricsFrame(UInt8(3), UInt8(1), langEng, Array<UInt8>(), textBytes)
        let found = mustParse(id3Tag(UInt8(3), frame))
        expectEq(found.text, "你好", "text")
        expectEq(found.lyrics.lines.size, 1, "lines.size")
    }

    // UTF-16BE without BOM（编码字节 2）
    @TestCase
    func utf16BeWithoutBom() {
        let textBytes = [UInt8(0x4F), UInt8(0x60), UInt8(0x59), UInt8(0x7D)]
        let frame = lyricsFrame(UInt8(3), UInt8(2), langEng, Array<UInt8>(), textBytes)
        let found = mustParse(id3Tag(UInt8(3), frame))
        expectEq(found.text, "你好", "text")
    }

    @TestCase
    func plainTextFallback() {
        let frame = lyricsFrame(UInt8(3), UInt8(3), langEng, Array<UInt8>(), "无时间轴的纯歌词".toArray())
        let found = mustParse(id3Tag(UInt8(3), frame))
        expectEq(found.lyrics.lines.size, 1, "lines.size")
        expectEq(found.lyrics.lines[0].start, 0, "lines[0].start")
    }

    @TestCase
    func noId3Header() {
        expectEq(parseId3LyricsBytes("plain text".toArray()).isNone(), true, "no header")
    }

    @TestCase
    func noLyricsFrame() {
        let frame = ArrayList<UInt8>()
        appendBytes(frame, "TIT2".toArray())
        appendBytes(frame, bigEndianBytes(4, 4))
        frame.add(UInt8(0))
        frame.add(UInt8(0))
        appendBytes(frame, "title".toArray())
        expectEq(parseId3LyricsBytes(id3Tag(UInt8(3), frame.toArray())).isNone(), true, "no lyrics frame")
    }
}
