// v0.10.0 行结束时间（end）支持测试。
//
// 覆盖：
// - SRT / WebVTT / ASS / SMI / TTML 解析出 LyricLine.end；
// - SRT/VTT 序列化优先使用解析到的 end，LRC 等无 end 时仍按下一行估算；
// - Editor 的 offset / updateLineStart / merge 保持 end 一致；
// - 字幕格式 parse → serialize → parse 时长不变。
package lrc4cj.test

import std.collection.*
import lrc4cj.core.*
import lrc4cj.model.*

@Test
class LineEndTests {

    // ── 解析 ──

    @TestCase
    func srtParsesEnd() {
        let src = "1\n00:00:01,000 --> 00:00:03,500\nhello\n"
        let lyrics = SrtParser().parseText(src)
        @Expect(lyrics.lines.size, 1)
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(lyrics.lines[0].end, 3500)
        @Expect(lyrics.lines[0].durationMs(), Some(2500))
    }

    @TestCase
    func vttParsesEnd() {
        let src = "WEBVTT\n\n00:00:01.000 --> 00:00:02.500\nhello\n"
        let lyrics = WebVttParser().parseText(src)
        @Expect(lyrics.lines.size, 1)
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(lyrics.lines[0].end, 2500)
    }

    @TestCase
    func assParsesEnd() {
        let src = "[Script Info]\nTitle: t\n[Events]\n" +
            "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n" +
            "Dialogue: 0,0:00:01.50,0:00:03.00,Default,,0,0,0,,hi\n"
        let lyrics = AssParser().parseText(src)
        @Expect(lyrics.lines.size, 1)
        @Expect(lyrics.lines[0].start, 1500)
        @Expect(lyrics.lines[0].end, 3000)
    }

    @TestCase
    func assAcceptsThreeDigitFraction() {
        // 非标准但真实工具会输出 .500，按毫秒而非百分秒解释
        let src = "[Events]\n" +
            "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n" +
            "Dialogue: 0,0:00:01.500,0:00:03.250,Default,,0,0,0,,hi\n"
        let lyrics = AssParser().parseText(src)
        @Expect(lyrics.lines[0].start, 1500)
        @Expect(lyrics.lines[0].end, 3250)
    }

    @TestCase
    func smiInfersEndFromNextSync() {
        let src = "<SAMI><BODY>\n<SYNC Start=0><P>a</P>\n<SYNC Start=2000><P>b</P>\n</BODY></SAMI>"
        let lyrics = SmiParser().parseText(src)
        @Expect(lyrics.lines.size, 2)
        @Expect(lyrics.lines[0].start, 0)
        @Expect(lyrics.lines[0].end, 2000)
        @Expect(lyrics.lines[1].end, -1)
    }

    @TestCase
    func ttmlParsesEnd() {
        let src = "<tt><body><p begin=\"1.0\" end=\"2.500\">x</p></body></tt>"
        let lyrics = TtmlParser().parseText(src)
        @Expect(lyrics.lines.size, 1)
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(lyrics.lines[0].end, 2500)
    }

    @TestCase
    func lrcHasUnknownEnd() {
        let lyrics = LrcParser().parseText("[00:01.00]a")
        @Expect(lyrics.lines[0].end, -1)
        @Expect(lyrics.lines[0].durationMs(), None)
    }

    // ── 序列化 ──

    @TestCase
    func srtSerializerKeepsParsedEnd() {
        let src = "1\n00:00:01,000 --> 00:00:03,500\nhello\n"
        let lyrics = SrtParser().parseText(src)
        let out = serializeSrt(lyrics)
        @Expect(out.contains("00:00:01,000 --> 00:00:03,500"), true)
    }

    @TestCase
    func srtSerializerFallsBackForLrc() {
        let lyrics = LrcParser().parseText("[00:01.00]a\n[00:02.00]b")
        let out = serializeSrt(lyrics)
        // 无 end：第一行用下一行 start，末行用默认 3 秒
        @Expect(out.contains("00:00:01,000 --> 00:00:02,000"), true)
        @Expect(out.contains("00:00:02,000 --> 00:00:05,000"), true)
    }

    @TestCase
    func srtRoundTripKeepsDuration() {
        let src = "1\n00:00:01,000 --> 00:00:03,500\nhello\n"
        let once = SrtParser().parseText(src)
        let twice = SrtParser().parseText(serializeSrt(once))
        @Expect(twice.lines[0].start, once.lines[0].start)
        @Expect(twice.lines[0].end, once.lines[0].end)
    }

    @TestCase
    func vttSerializerKeepsParsedEnd() {
        let src = "WEBVTT\n\n00:00:01.000 --> 00:00:02.500\nhello\n"
        let lyrics = WebVttParser().parseText(src)
        @Expect(serializeWebVtt(lyrics).contains("00:00:01.000 --> 00:00:02.500"), true)
    }

    // ── 编辑器 ──

    @TestCase
    func editorOffsetShiftsEnd() {
        let lyrics = SrtParser().parseText("1\n00:00:01,000 --> 00:00:03,500\nhello\n")
        let edited = LyricsEditor(lyrics).offset(500).build()
        @Expect(edited.lines[0].start, 1500)
        @Expect(edited.lines[0].end, 4000)
    }

    @TestCase
    func editorUpdateStartShiftsEnd() {
        let lyrics = SrtParser().parseText("1\n00:00:01,000 --> 00:00:03,500\nhello\n")
        let edited = LyricsEditor(lyrics).updateLineStart(0, 2000).build()
        @Expect(edited.lines[0].start, 2000)
        @Expect(edited.lines[0].end, 4500)
    }

    @TestCase
    func editorMergeKeepsLastEnd() {
        let src = "1\n00:00:01,000 --> 00:00:02,000\na\n\n2\n00:00:02,000 --> 00:00:04,000\nb\n"
        let lyrics = SrtParser().parseText(src)
        let edited = LyricsEditor(lyrics).mergeLines(0).build()
        @Expect(edited.lines.size, 1)
        @Expect(edited.lines[0].end, 4000)
    }

    @TestCase
    func builderAcceptsEnd() {
        let lyrics = LyricsBuilder().line(1000, "a", end: 3000).build()
        @Expect(lyrics.lines[0].end, 3000)
        @Expect(serializeSrt(lyrics).contains("00:00:03,000"), true)
    }

// ── 严格模式 ──

    @TestCase
    func strictLrcRejectsPlainTextLine() {
        var thrown = false
        try {
            LrcParser().parseText("no timestamp here", strict: true)
        } catch (e: LrcException) {
            thrown = true
        }
        @Expect(thrown, true)
    }

    @TestCase
    func strictLrcRejectsUnknownTag() {
        var thrown = false
        try {
            LrcParser().parseText("[bogus]x", strict: true)
        } catch (e: LrcException) {
            thrown = true
        }
        @Expect(thrown, true)
    }

    @TestCase
    func lenientLrcStillSkipsBadLines() {
        // 默认宽松：坏行静默跳过，不抛异常
        let lyrics = LrcParser().parseText("no timestamp here\n[00:01.00]ok")
        @Expect(lyrics.lines.size, 1)
    }

    @TestCase
    func strictSrtRejectsBlockWithoutTimeline() {
        var thrown = false
        try {
            SrtParser().parseText("1\nno timeline", strict: true)
        } catch (e: LrcException) {
            thrown = true
        }
        @Expect(thrown, true)
    }

    @TestCase
    func strictAssRejectsBadTimestamp() {
        let src = "[Events]\n" +
            "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n" +
            "Dialogue: 0,bad,0:00:03.00,Default,,0,0,0,,hi\n"
        var thrown = false
        try {
            AssParser().parseText(src, strict: true)
        } catch (e: LrcException) {
            thrown = true
        }
        @Expect(thrown, true)
    }
}