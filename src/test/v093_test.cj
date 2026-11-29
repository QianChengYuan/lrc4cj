// v0.9.3 增强项测试：
// 1. TTML 逐字时间（<span begin>）、译文 span 与 amll:meta 元数据；
// 2. LRC 序列化保留毫秒（非整十毫秒输出三位）；
// 3. WebVTT 块内多条时间行 / 正文含 "-->" 的容错（批量与流式一致）；
// 4. ID3 去同步（标签级与 v2.4 帧级）与空歌词帧跳过；
// 5. 异步解析支持注入自定义 ParserRegistry。
package lrc4cj.test

import std.collection.*
import std.fs.*
import lrc4cj.core.*
import lrc4cj.model.*
import lrc4cj.id3.*
import lrc4cj.plugin.*
import lrc4cj.async.*

@Test
class EnhancementsTests {

    // ── 1. TTML 逐字 / 译文 / 元数据 ──

    @TestCase
    func ttmlSpanWords() {
        let text = "<tt><body><div>" +
            "<p begin=\"1.278\" end=\"3.5\">" +
            "<span begin=\"1.278\" end=\"1.5\">I</span> " +
            "<span begin=\"1.5\" end=\"2.0\">was</span></p>" +
            "</div></body></tt>"
        let lyrics = TtmlParser().parseText(text)
        @Expect(lyrics.lines.size, 1)
        @Expect(lyrics.lines[0].start, 1278)
        @Expect(lyrics.lines[0].text, "I was")
        @Expect(lyrics.lines[0].words.size, 2)
        @Expect(lyrics.lines[0].words[0].start, 1278)
        @Expect(lyrics.lines[0].words[0].text, "I")
        @Expect(lyrics.lines[0].words[1].start, 1500)
        @Expect(lyrics.enhanced, true)
    }

    @TestCase
    func ttmlTranslationSpan() {
        let text = "<tt><body><div><p begin=\"1.0\">" +
            "<span begin=\"1.0\">Hello</span>" +
            "<span ttm:role=\"x-translation\">你好</span>" +
            "</p></div></body></tt>"
        let lyrics = TtmlParser().parseText(text)
        @Expect(lyrics.lines.size, 1)
        // 译文以换行附在原文之后，不丢失
        @Expect(lyrics.lines[0].text, "Hello\n你好")
        @Expect(lyrics.lines[0].words.size, 1)
        @Expect(lyrics.lines[0].words[0].text, "Hello")
    }

    @TestCase
    func ttmlAmllMeta() {
        let text = "<tt><head>" +
            "<amll:meta key=\"musicName\" value=\"History Has Its Eyes on You\"/>" +
            "<amll:meta key=\"artists\" value=\"Christopher Jackson\"/>" +
            "<amll:meta key=\"album\" value=\"Hamilton\"/>" +
            "</head><body><div><p begin=\"0\">x</p></div></body></tt>"
        let lyrics = TtmlParser().parseText(text)
        @Expect(lyrics.meta.title, "History Has Its Eyes on You")
        @Expect(lyrics.meta.artist, "Christopher Jackson")
        @Expect(lyrics.meta.album, "Hamilton")
        @Expect(lyrics.lines.size, 1)
    }

    // ── 2. LRC 毫秒无损 ──

    @TestCase
    func lrcKeepsMilliseconds() {
        let src = "[00:15.525]a\n[00:16.280]b"
        let parsed = LrcParser().parseText(src)
        let out = serializeLrc(parsed)
        @Expect(out.contains("[00:15.525]a"), true)
        // 整十毫秒仍用两位厘秒
        @Expect(out.contains("[00:16.28]b"), true)
        let reparsed = LrcParser().parseText(out)
        @Expect(reparsed.lines[0].start, 15525)
        @Expect(reparsed.lines[1].start, 16280)
    }

    // ── 3. WebVTT 容错 ──

    @TestCase
    func vttMultipleCuesInOneBlock() {
        let text = "WEBVTT\n\n" +
            "00:00:00.000 --> 00:00:01.000\ntext0\n" +
            "00:00:01.000 --> 00:00:02.000\ntext1\n" +
            "00:00:02.000 --> 00:00:03.000\ntext2"
        let lyrics = WebVttParser().parseText(text)
        @Expect(lyrics.lines.size, 3)
        @Expect(lyrics.lines[0].text, "text0")
        @Expect(lyrics.lines[2].text, "text2")
        @Expect(lyrics.lines[2].start, 2000)
    }

    @TestCase
    func vttTextContainingArrow() {
        let text = "WEBVTT\n\n00:00:03.000 --> 00:00:04.000\nfoo --> bar"
        let lyrics = WebVttParser().parseText(text)
        @Expect(lyrics.lines.size, 1)
        @Expect(lyrics.lines[0].text, "foo --> bar")
    }

    @TestCase
    func vttStreamMultipleCues() {
        let text = "WEBVTT\n\n" +
            "00:00:00.000 --> 00:00:01.000\ntext0\n" +
            "00:00:01.000 --> 00:00:02.000\ntext1"
        let collected = ArrayList<LyricLine>()
        parseWebVttStream(text, {line: LyricLine => collected.add(line)})
        @Expect(collected.size, 2)
        @Expect(collected[1].text, "text1")
    }

    // ── 4. ID3 unsync 与空帧跳过 ──

    @TestCase
    func id3TagLevelUnsynchronisation() {
        // 干净载荷：拉丁编码 + eng + 空描述 + 正文（末尾含 0xFF）
        let cleanBody = ArrayList<UInt8>()
        cleanBody.add(UInt8(0))
        appendBytes(cleanBody, "eng".toArray())
        cleanBody.add(UInt8(0))
        appendBytes(cleanBody, "[00:01.00]a".toArray())
        cleanBody.add(UInt8(0xFF))
        // 存储形态：0xFF 后插入 0x00
        let storedBody = ArrayList<UInt8>()
        for (b in cleanBody) {
            storedBody.add(b)
        }
        storedBody.add(UInt8(0x00))
        let frame = id3FrameV4("USLT", UInt8(0), UInt8(0), storedBody.toArray())
        // 标签级 unsync 标志 0x80
        let data = id3TagWithFlags(UInt8(4), UInt8(0x80), frame)
        let result = parseId3LyricsBytes(data).getOrThrow()
        // 0xFF 还原为 Latin-1 的 'ÿ'
        let y = String([Rune(UInt32(0xFF))])
        @Expect(result.text, "[00:01.00]a" + y)
        @Expect(result.lyrics.lines.size, 1)
        @Expect(result.lyrics.lines[0].text, "a" + y)
    }

    @TestCase
    func id3SkipsEmptyLyricsFrame() {
        let emptyFrame = id3FrameV4("USLT", UInt8(0), UInt8(0), lrcFrameBody(""))
        let validFrame = id3FrameV4("USLT", UInt8(0), UInt8(0), lrcFrameBody("[00:02.00]second"))
        let frames = ArrayList<UInt8>()
        appendBytes(frames, emptyFrame)
        appendBytes(frames, validFrame)
        let data = id3TagWithFlags(UInt8(4), UInt8(0), frames.toArray())
        let result = parseId3LyricsBytes(data).getOrThrow()
        @Expect(result.text, "[00:02.00]second")
        @Expect(result.lyrics.lines.size, 1)
    }

    // ── 5. 异步注册表注入 ──

    @TestCase
    func asyncUsesInjectedRegistry() {
        let registry = ParserRegistry()
        registry.register(LyricFormat.Lrc, TaggingLrcParser())
        let path = Path("v093_async_custom.lrc")
        File.writeTo(path, "[00:01.00]a".toArray())
        try {
            let lyrics = parseAsyncWith(registry, path.toString()).get()
            @Expect(lyrics.meta.title, "custom")
            @Expect(lyrics.lines.size, 1)
        } finally {
            remove(path)
        }
    }
}

// 覆盖 LRC 解析器，用于验证异步入口确实使用了注入的注册表。
class TaggingLrcParser <: DocumentParser<Lyrics> {
    public init() {}

    public func parse(path: String): Lyrics {
        let lyrics = LrcParser().parse(path)
        lyrics.meta.title = "custom"
        return lyrics
    }

    public func detect(content: Array<UInt8>): Bool {
        return false
    }
}

// 构造 v2.4 帧（含两个标志字节）。
func id3FrameV4(id: String, flags1: UInt8, flags2: UInt8, body: Array<UInt8>): Array<UInt8> {
    let frame = ArrayList<UInt8>()
    appendBytes(frame, id.toArray())
    appendBytes(frame, syncSafeBytes(body.size))
    frame.add(flags1)
    frame.add(flags2)
    appendBytes(frame, body)
    return frame.toArray()
}

// 构造 USLT 帧体（Latin-1 + eng + 空描述 + 正文）。
func lrcFrameBody(text: String): Array<UInt8> {
    let b = ArrayList<UInt8>()
    b.add(UInt8(0))
    appendBytes(b, "eng".toArray())
    b.add(UInt8(0))
    appendBytes(b, text.toArray())
    return b.toArray()
}

// 构造带标签级标志的 ID3v2 标签，末尾补 MPEG 音频字节以验证帧边界。
func id3TagWithFlags(version: UInt8, flags: UInt8, frames: Array<UInt8>): Array<UInt8> {
    let tag = ArrayList<UInt8>()
    tag.add(UInt8(0x49))
    tag.add(UInt8(0x44))
    tag.add(UInt8(0x33))
    tag.add(version)
    tag.add(UInt8(0))
    tag.add(flags)
    appendBytes(tag, syncSafeBytes(frames.size))
    appendBytes(tag, frames)
    tag.add(UInt8(0xFF))
    tag.add(UInt8(0xFB))
    return tag.toArray()
}
