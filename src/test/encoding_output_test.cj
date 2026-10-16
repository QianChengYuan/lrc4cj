// 编码输出与字节级序列化单元测试（v0.6.0）。
//
// 覆盖两件事：
// 1. `encodeText(text, charsetName!)` —— decodeText 的对称出口；
// 2. `serializeBytes(lyrics, format!, outputEncoding!)` —— 序列化 + 编码一步到字节。
//
// 全部为纯内存用例：不读 testcase、不落盘。
package lrc4cj.test

import std.collection.*
import lrc4cj.encoding.*
import lrc4cj.core.*
import lrc4cj.model.*
import cangjie_tpc::charset4cj.charset.*

// 构造一份固定歌词，供序列化用例复用
func eoSampleLyrics(): Lyrics {
    return LyricsBuilder()
        .title("海底")
        .artist("凤凰传奇")
        .line(12460, "海风吹过沙滩")
        .line(16280, "浪花拍打海岸")
        .build()
}

@Test
class EncodeTextTests {

    // UTF-8：encodeText 的输出应与 String 自身的 UTF-8 字节一致
    @TestCase
    func utf8MatchesStringBytes() {
        let text = "abc中文"
        let bytes = encodeText(text, charsetName: "utf-8")
        let raw = text.toArray()
        @Expect(bytes.size, raw.size)
        var same = true
        for (i in 0..bytes.size) {
            if (bytes[i] != raw[i]) {
                same = false
            }
        }
        @Expect(same, true)
    }

    // 默认参数即 utf-8
    @TestCase
    func defaultCharsetIsUtf8() {
        let text = "默认编码"
        let a = encodeText(text)
        let b = encodeText(text, charsetName: "utf-8")
        @Expect(a.size, b.size)
        var same = true
        for (i in 0..a.size) {
            if (a[i] != b[i]) {
                same = false
            }
        }
        @Expect(same, true)
    }

    // GBK：中文两字的字节是确定的（D6 D0 CE C4），用它锚定"真的按 GBK 编码了"
    @TestCase
    func gbkKnownBytes() {
        let bytes = encodeText("中文", charsetName: "gbk")
        @Expect(bytes.size, 4)
        @Expect(Int64(bytes[0]), 0xD6)
        @Expect(Int64(bytes[1]), 0xD0)
        @Expect(Int64(bytes[2]), 0xCE)
        @Expect(Int64(bytes[3]), 0xC4)
    }

    // GBK 输出应能被 decodeText 的 GBK 回落路径原样读回
    @TestCase
    func gbkDecodeRoundTrip() {
        let text = "明月几时有，把酒问青天"
        let bytes = encodeText(text, charsetName: "gbk")
        @Expect(decodeText(bytes, fallbackGbk: true), text)
    }

    // GB18030 往返（GBK 超集）
    @TestCase
    func gb18030RoundTrip() {
        let text = "简体中文与繁体中文都可以"
        let bytes = encodeText(text, charsetName: "gb18030")
        @Expect(decodeText(bytes, fallbackGbk: true), text)
    }

    // 编码名大小写不敏感
    @TestCase
    func charsetNameIsCaseInsensitive() {
        let lower = encodeText("中文", charsetName: "gbk")
        let upper = encodeText("中文", charsetName: "GBK")
        @Expect(upper.size, lower.size)
        var same = true
        for (i in 0..lower.size) {
            if (lower[i] != upper[i]) {
                same = false
            }
        }
        @Expect(same, true)
    }

    // UTF-16LE：不写 BOM，字节序按小端（"A中" → 41 00 2D 4E）
    @TestCase
    func utf16LeKnownBytesNoBom() {
        let bytes = encodeText("A中", charsetName: "utf-16le")
        @Expect(bytes.size, 4)
        @Expect(Int64(bytes[0]), 0x41)
        @Expect(Int64(bytes[1]), 0x00)
        @Expect(Int64(bytes[2]), 0x2D)
        @Expect(Int64(bytes[3]), 0x4E)
    }

    // Big5：用 charset4cj 自己的解码器回读，验证字节确为该编码
    @TestCase
    func big5RoundTripViaDecoder() {
        let text = "繁體中文"
        let bytes = encodeText(text, charsetName: "big5")
        @Expect(Charsets.BIG5.newDecoder().decode(bytes), text)
    }

    // Shift_JIS：同上
    @TestCase
    func shiftJisRoundTripViaDecoder() {
        let text = "日本語のテスト"
        let bytes = encodeText(text, charsetName: "shift_jis")
        @Expect(Charsets.SHIFT_JIS.newDecoder().decode(bytes), text)
    }

    // 未知编码名应抛 LrcException，而不是静默回落
    @TestCase
    func unknownCharsetThrows() {
        var caught = false
        try {
            let _ = encodeText("x", charsetName: "no-such-charset")
        } catch (e: LrcException) {
            caught = true
            @Expect(e.error.message().contains("未知编码"), true)
        }
        @Expect(caught, true)
    }
}

@Test
class SerializeBytesTests {

    // LRC + GBK：字节解回来应与 String 出口逐字符一致
    @TestCase
    func lrcGbkMatchesStringExit() {
        let lyrics = eoSampleLyrics()
        let bytes = serializeBytes(lyrics, format: LyricFormat.Lrc, outputEncoding: "gbk")
        @Expect(decodeText(bytes, fallbackGbk: true), serializeLrc(lyrics))
    }

    // 默认 utf-8：与 String 出口的 UTF-8 字节一致
    @TestCase
    func lrcDefaultIsUtf8Bytes() {
        let lyrics = eoSampleLyrics()
        let bytes = serializeBytes(lyrics, format: LyricFormat.Lrc)
        let raw = serializeLrc(lyrics).toArray()
        @Expect(bytes.size, raw.size)
        var same = true
        for (i in 0..bytes.size) {
            if (bytes[i] != raw[i]) {
                same = false
            }
        }
        @Expect(same, true)
    }

    // SRT 出口：同样走 encodeText，内容与 serializeSrt 一致
    @TestCase
    func srtMatchesStringExit() {
        let lyrics = eoSampleLyrics()
        let bytes = serializeBytes(lyrics, format: LyricFormat.Srt, outputEncoding: "gbk")
        @Expect(decodeText(bytes, fallbackGbk: true), serializeSrt(lyrics))
    }

    // WebVTT 出口
    @TestCase
    func webVttMatchesStringExit() {
        let lyrics = eoSampleLyrics()
        let bytes = serializeBytes(lyrics, format: LyricFormat.WebVtt)
        @Expect(decodeText(bytes), serializeWebVtt(lyrics))
    }

    // ASS 只支持解析，不支持序列化 → 明确报错
    @TestCase
    func assThrows() {
        var caught = false
        try {
            let _ = serializeBytes(eoSampleLyrics(), format: LyricFormat.Ass)
        } catch (e: LrcException) {
            caught = true
            @Expect(e.error.message().contains("ASS"), true)
        }
        @Expect(caught, true)
    }

    // 未知格式同样明确报错
    @TestCase
    func unknownFormatThrows() {
        var caught = false
        try {
            let _ = serializeBytes(eoSampleLyrics(), format: LyricFormat.Unknown)
        } catch (e: LrcException) {
            caught = true
        }
        @Expect(caught, true)
    }

    // 编码名非法时由 encodeText 报错（序列化本身已成功）
    @TestCase
    func badEncodingNameThrows() {
        var caught = false
        try {
            let _ = serializeBytes(eoSampleLyrics(), format: LyricFormat.Lrc, outputEncoding: "nope")
        } catch (e: LrcException) {
            caught = true
        }
        @Expect(caught, true)
    }
}

@Test
class SrtStylePreservationTests {
    private let styledSrt = "1\n00:00:01,000 --> 00:00:03,000\n<b>粗体</b>与<i>斜体</i>\n\n" +
        "2\n00:00:04,000 --> 00:00:06,000\n<font color=\"#FFFFFF\">白色</font>\n"

    // 解析后样式标签原样进入 text（不渲染、不剥离）
    @TestCase
    func styleTagsSurviveParse() {
        let lyrics = SrtParser().parseText(styledSrt)
        @Expect(lyrics.lines.size, 2)
        @Expect(lyrics.lines[0].text.contains("<b>粗体</b>"), true)
        @Expect(lyrics.lines[0].text.contains("<i>斜体</i>"), true)
        @Expect(lyrics.lines[1].text.contains("<font color=\"#FFFFFF\">"), true)
    }

    // 解析 → 序列化往返后样式标签仍在（SRT 出口不做转义或清洗）
    @TestCase
    func styleTagsSurviveSerialize() {
        let lyrics = SrtParser().parseText(styledSrt)
        let out = serializeSrt(lyrics)
        @Expect(out.contains("<b>粗体</b>"), true)
        @Expect(out.contains("<i>斜体</i>"), true)
        @Expect(out.contains("<font color=\"#FFFFFF\">白色</font>"), true)
    }

    // 再解析一次仍然拿到同样的带标签文本（往返稳定）
    @TestCase
    func styleTagsSurviveRoundTripTwice() {
        let once = serializeSrt(SrtParser().parseText(styledSrt))
        let twice = SrtParser().parseText(once)
        @Expect(twice.lines[0].text, "<b>粗体</b>与<i>斜体</i>")
    }
}
