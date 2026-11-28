// 编码输入侧扩展与自动检测单元测试（v0.7.0）。
//
// 覆盖三件事：
// 1. `detectEncoding` —— BOM / UTF-8 / UTF-16 无 BOM 启发式 / 统计打分；
// 2. `decodeWithCharset` —— UTF-16LE/BE（含 BOM 剥离）、Big5、Shift_JIS、GBK 往返；
// 3. `decodeText(autoDetect: true)` 与 `detectFormat` 对新编码的联动。
//
// 全部为纯内存用例：不读 testcase、不落盘。
package lrc4cj.test

import std.collection.*
import lrc4cj.encoding.*
import lrc4cj.core.*
import lrc4cj.model.*

// 在正文前拼接 UTF-8 BOM
func withUtf8Bom(body: Array<UInt8>): Array<UInt8> {
    let arr = ArrayList<UInt8>()
    arr.add(0xEF)
    arr.add(0xBB)
    arr.add(0xBF)
    for (b in body) {
        arr.add(b)
    }
    return arr.toArray()
}

// 在正文前拼接 UTF-16 BOM；le=true 为 FF FE，否则为 FE FF
func withUtf16Bom(body: Array<UInt8>, le: Bool): Array<UInt8> {
    let arr = ArrayList<UInt8>()
    if (le) {
        arr.add(0xFF)
        arr.add(0xFE)
    } else {
        arr.add(0xFE)
        arr.add(0xFF)
    }
    for (b in body) {
        arr.add(b)
    }
    return arr.toArray()
}

@Test
class EncodingDetectionTests {
    @TestCase
    func utf8NoBom() {
        @Expect(detectEncoding("中文abc".toArray()), DetectedEncoding.Utf8)
    }

    @TestCase
    func utf8WithBom() {
        @Expect(detectEncoding(withUtf8Bom("中文".toArray())), DetectedEncoding.Utf8)
    }

    @TestCase
    func emptyIsUtf8() {
        @Expect(detectEncoding(Array<UInt8>()), DetectedEncoding.Utf8)
    }

    @TestCase
    func utf16LeWithBom() {
        let bytes = withUtf16Bom(encodeText("中文", charsetName: "utf-16le"), true)
        @Expect(detectEncoding(bytes), DetectedEncoding.Utf16Le)
    }

    @TestCase
    func utf16BeWithBom() {
        let bytes = withUtf16Bom(encodeText("中文", charsetName: "utf-16be"), false)
        @Expect(detectEncoding(bytes), DetectedEncoding.Utf16Be)
    }

    @TestCase
    func gbkBytesPreferGb18030() {
        let bytes = encodeText("中文歌词", charsetName: "gbk")
        @Expect(detectEncoding(bytes), DetectedEncoding.Gb18030)
    }

    // 无 BOM 的 UTF-16：ASCII 文本每两字节含一个 NUL，占比 50% ≥ 20% 阈值
    @TestCase
    func utf16LeNoBomHeuristic() {
        @Expect(detectEncoding(encodeText("hello world", charsetName: "utf-16le")), DetectedEncoding.Utf16Le)
    }

    @TestCase
    func utf16BeNoBomHeuristic() {
        @Expect(detectEncoding(encodeText("hello world", charsetName: "utf-16be")), DetectedEncoding.Utf16Be)
    }

    @TestCase
    func nameMapping() {
        @Expect(detectedEncodingName(DetectedEncoding.Utf16Le), "utf-16le")
        @Expect(detectedEncodingName(DetectedEncoding.ShiftJis), "shift_jis")
        @Expect(detectedEncodingName(DetectedEncoding.Unknown), "")
    }
}

@Test
class DecodeWithCharsetTests {
    // UTF-16LE BOM 必须被剥离，否则正文会多出 U+FEFF
    @TestCase
    func utf16LeStripsBom() {
        let text = "[00:12.46]中文歌词"
        let bytes = withUtf16Bom(encodeText(text, charsetName: "utf-16le"), true)
        @Expect(decodeWithCharset(bytes, charsetName: "utf-16le"), text)
    }

    @TestCase
    func utf16BeStripsBom() {
        let text = "[00:12.46]中文歌词"
        let bytes = withUtf16Bom(encodeText(text, charsetName: "utf-16be"), false)
        @Expect(decodeWithCharset(bytes, charsetName: "utf-16be"), text)
    }

    @TestCase
    func utf16LeNoBom() {
        let text = "abcXYZ"
        @Expect(decodeWithCharset(encodeText(text, charsetName: "utf-16le"), charsetName: "utf-16le"), text)
    }

    // 编码名大小写不敏感（内部 toLower）
    @TestCase
    func charsetNameCaseInsensitive() {
        let text = "abc"
        let bytes = encodeText(text, charsetName: "utf-16le")
        @Expect(decodeWithCharset(bytes, charsetName: "UTF-16LE"), text)
    }

    @TestCase
    func big5RoundTrip() {
        let text = "繁體中文字幕"
        let bytes = encodeText(text, charsetName: "big5")
        @Expect(decodeWithCharset(bytes, charsetName: "big5"), text)
    }

    @TestCase
    func shiftJisRoundTrip() {
        let text = "日本語のテスト"
        let bytes = encodeText(text, charsetName: "shift_jis")
        @Expect(decodeWithCharset(bytes, charsetName: "shift_jis"), text)
    }

    @TestCase
    func gbkRoundTrip() {
        let text = "明月几时有"
        let bytes = encodeText(text, charsetName: "gbk")
        @Expect(decodeWithCharset(bytes, charsetName: "gbk"), text)
    }

    @TestCase
    func utf8BomStripped() {
        @Expect(decodeWithCharset(withUtf8Bom("中文".toArray()), charsetName: "utf-8"), "中文")
    }

    @TestCase
    func emptyInput() {
        @Expect(decodeWithCharset(Array<UInt8>(), charsetName: "utf-8"), "")
    }

    @TestCase
    func unknownCharsetThrows() {
        var caught = false
        try {
            let _ = decodeWithCharset("x".toArray(), charsetName: "no-such-charset")
        } catch (e: LrcException) {
            caught = true
            @Expect(e.error.message().contains("未知编码"), true)
        }
        @Expect(caught, true)
    }
}

@Test
class AutoDetectDecodeTests {
    private let sample = "[ti:测试]\n[00:12.46]第一行歌词\n[00:16.28]第二行歌词"

    @TestCase
    func utf16LeBom() {
        let bytes = withUtf16Bom(encodeText(sample, charsetName: "utf-16le"), true)
        @Expect(decodeText(bytes, autoDetect: true), sample)
    }

    @TestCase
    func utf16BeBom() {
        let bytes = withUtf16Bom(encodeText(sample, charsetName: "utf-16be"), false)
        @Expect(decodeText(bytes, autoDetect: true), sample)
    }

    @TestCase
    func gbkFallback() {
        let bytes = encodeText(sample, charsetName: "gbk")
        @Expect(decodeText(bytes, autoDetect: true), sample)
    }

    // 严格模式（默认）遇到 UTF-16 BOM 仍抛错 —— 保证 v0.6.0 行为不被破坏
    @TestCase
    func strictModeStillThrowsOnUtf16() {
        let bytes = withUtf16Bom(encodeText(sample, charsetName: "utf-16le"), true)
        @ExpectThrows[LrcException](decodeText(bytes))
    }

    // autoDetect 优先于 fallbackGbk
    @TestCase
    func autoDetectTakesPrecedence() {
        let bytes = withUtf16Bom(encodeText(sample, charsetName: "utf-16be"), false)
        @Expect(decodeText(bytes, fallbackGbk: true, autoDetect: true), sample)
    }

    // detectFormat 在严格解码失败后回落到自动检测，UTF-16 文件也能识别为 LRC
    @TestCase
    func formatDetectUtf16() {
        let bytes = withUtf16Bom(encodeText(sample, charsetName: "utf-16le"), true)
        @Expect(detectFormat(bytes), LyricFormat.Lrc)
    }

    @TestCase
    func parseUtf16Lyrics() {
        let bytes = withUtf16Bom(encodeText(sample, charsetName: "utf-16le"), true)
        let lyrics = LrcParser().parseText(decodeText(bytes, autoDetect: true))
        @Expect(lyrics.lines.size, 2)
        @Expect(lyrics.lines[0].start, 12460)
        @Expect(lyrics.lines[0].text, "第一行歌词")
        @Expect(lyrics.meta.title, "测试")
    }

    // 无 BOM 的 UTF-16：NUL 启发式必须先于 UTF-8 校验生效
    @TestCase
    func utf16LeNoBomAutoDetect() {
        let asciiSample = "[00:12.46]first line\n[00:16.28]second line"
        let bytes = encodeText(asciiSample, charsetName: "utf-16le")
        @Expect(decodeText(bytes, autoDetect: true), asciiSample)
    }

    @TestCase
    func utf16BeNoBomAutoDetect() {
        let asciiSample = "[00:12.46]first line\n[00:16.28]second line"
        let bytes = encodeText(asciiSample, charsetName: "utf-16be")
        @Expect(decodeText(bytes, autoDetect: true), asciiSample)
    }

    @TestCase
    func formatDetectUtf16NoBom() {
        let asciiSample = "[00:12.46]first\n[00:16.28]second"
        let bytes = encodeText(asciiSample, charsetName: "utf-16le")
        @Expect(detectFormat(bytes), LyricFormat.Lrc)
    }
}
