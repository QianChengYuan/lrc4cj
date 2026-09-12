// WebVTT 解析器与序列化器单元测试。
package lrc4cj.test

import std.collection.*
import lrc4cj.core.*
import lrc4cj.model.*

@Test
class WebVttParserTests {

    // 标准 WebVTT 解析
    @TestCase
    func parseBasic() {
        let p = WebVttParser()
        let text = "WEBVTT\n\n00:00:01.000 --> 00:00:02.000\n第一行\n\n00:00:03.500 --> 00:00:05.000\n第二行\n\n"
        let lyrics = p.parseText(text)
        @Expect(lyrics.lines.size, Int64(2))
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(lyrics.lines[0].text, "第一行")
        @Expect(lyrics.lines[1].start, 3500)
        @Expect(lyrics.lines[1].text, "第二行")
    }

    // 省略小时格式 MM:SS.mmm
    @TestCase
    func parseShortTime() {
        let p = WebVttParser()
        let text = "WEBVTT\n\n00:01.000 --> 00:02.000\n短格式\n\n"
        let lyrics = p.parseText(text)
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(lyrics.lines[0].text, "短格式")
    }

    // cue identifier（可选首行）
    @TestCase
    func parseCueIdentifier() {
        let p = WebVttParser()
        let text = "WEBVTT\n\nintro\n00:00:01.000 --> 00:00:02.000\n有标识符\n\n"
        let lyrics = p.parseText(text)
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].text, "有标识符")
    }

    // NOTE 块跳过
    @TestCase
    func parseNoteBlock() {
        let p = WebVttParser()
        let text = "WEBVTT\n\nNOTE\n这是注释\n\n00:00:01.000 --> 00:00:02.000\n正文\n\n"
        let lyrics = p.parseText(text)
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].text, "正文")
    }

    // 多行正文
    @TestCase
    func parseMultiLineText() {
        let p = WebVttParser()
        let text = "WEBVTT\n\n00:00:01.000 --> 00:00:02.000\n第一行\n第二行\n\n"
        let lyrics = p.parseText(text)
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].text, "第一行\n第二行")
    }

    // 空文本
    @TestCase
    func parseEmpty() {
        let p = WebVttParser()
        let lyrics = p.parseText("WEBVTT\n\n")
        @Expect(lyrics.lines.size, Int64(0))
    }

    // 序列化往返
    @TestCase
    func serializeRoundtrip() {
        let p = WebVttParser()
        let text = "WEBVTT\n\n00:00:01.000 --> 00:00:02.000\n第一行\n\n00:00:03.000 --> 00:00:04.000\n第二行\n\n"
        let lyrics = p.parseText(text)
        let output = serializeWebVtt(lyrics)
        let reparsed = p.parseText(output)
        @Expect(reparsed.lines.size, Int64(2))
        @Expect(reparsed.lines[0].start, 1000)
        @Expect(reparsed.lines[0].text, "第一行")
        @Expect(reparsed.lines[1].start, 3000)
        @Expect(reparsed.lines[1].text, "第二行")
    }

    // LRC → WebVTT 转换
    @TestCase
    func lrcToWebVttConversion() {
        let lrcText = "[00:01.00]第一行\n[00:03.00]第二行\n"
        let lyrics = LrcParser().parseText(lrcText)
        let vttText = lrcToWebVtt(lyrics)
        @Expect(vttText.startsWith("WEBVTT"), true)
        let reparsed = WebVttParser().parseText(vttText)
        @Expect(reparsed.lines.size, Int64(2))
        @Expect(reparsed.lines[0].start, 1000)
        @Expect(reparsed.lines[0].text, "第一行")
    }
}

@Test
class WebVttTimeTests {

    // 完整格式 HH:MM:SS.mmm
    @TestCase
    func parseFullTime() {
        match (parseWebVttTime("01:02:03.456")) {
            case Some(ms) => @Expect(ms, 3723456)
            case None => @Expect(true, false)
        }
    }

    // 省略小时 MM:SS.mmm
    @TestCase
    func parseShortTime() {
        match (parseWebVttTime("02:03.456")) {
            case Some(ms) => @Expect(ms, 123456)
            case None => @Expect(true, false)
        }
    }

    // 格式化
    @TestCase
    func formatWebVttTimeBasic() {
        @Expect(formatWebVttTime(3723456), "01:02:03.456")
        @Expect(formatWebVttTime(0), "00:00:00.000")
    }

    // 负值截断
    @TestCase
    func formatNegative() {
        @Expect(formatWebVttTime(-100), "00:00:00.000")
    }
}
