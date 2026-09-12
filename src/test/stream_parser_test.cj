// 流式解析单元测试。
package lrc4cj.test

import std.collection.*
import lrc4cj.core.*
import lrc4cj.model.*

@Test
class StreamParserTests {

    // LRC 流式解析
    @TestCase
    func parseLrcStreamBasic() {
        let text = "[ti:海底]\n[ar:凤凰传奇]\n[00:12.46]海风吹过沙滩\n[00:16.28]浪花拍打海岸\n"
        let collected = ArrayList<LyricLine>()
        let meta = parseLrcStream(text, {
            line: LyricLine => collected.add(line)
        })
        @Expect(meta.title, "海底")
        @Expect(meta.artist, "凤凰传奇")
        @Expect(collected.size, Int64(2))
        @Expect(collected[0].start, 12460)
        @Expect(collected[0].text, "海风吹过沙滩")
    }

    // LRC 流式解析不排序（保持原始顺序）
    @TestCase
    func parseLrcStreamUnsorted() {
        let text = "[00:16.28]后出现的行\n[00:12.46]先出现的行\n"
        let collected = ArrayList<LyricLine>()
        parseLrcStream(text, {
            line: LyricLine => collected.add(line)
        })
        // 流式模式不排序，保持原始顺序
        @Expect(collected[0].start, 16280)
        @Expect(collected[1].start, 12460)
    }

    // SRT 流式解析
    @TestCase
    func parseSrtStreamBasic() {
        let text = "1\n00:00:01,000 --> 00:00:02,000\n第一行\n\n2\n00:00:03,000 --> 00:00:04,000\n第二行\n\n"
        let collected = ArrayList<LyricLine>()
        let meta = parseSrtStream(text, {
            line: LyricLine => collected.add(line)
        })
        @Expect(collected.size, Int64(2))
        @Expect(collected[0].start, 1000)
        @Expect(collected[0].text, "第一行")
        @Expect(collected[1].start, 3000)
    }

    // WebVTT 流式解析
    @TestCase
    func parseWebVttStreamBasic() {
        let text = "WEBVTT\n\n00:00:01.000 --> 00:00:02.000\n第一行\n\n00:00:03.000 --> 00:00:04.000\n第二行\n\n"
        let collected = ArrayList<LyricLine>()
        parseWebVttStream(text, {
            line: LyricLine => collected.add(line)
        })
        @Expect(collected.size, Int64(2))
        @Expect(collected[0].start, 1000)
        @Expect(collected[0].text, "第一行")
    }

    // WebVTT 流式解析跳过 NOTE 块
    @TestCase
    func parseWebVttStreamNote() {
        let text = "WEBVTT\n\nNOTE\n注释\n\n00:00:01.000 --> 00:00:02.000\n正文\n\n"
        let collected = ArrayList<LyricLine>()
        parseWebVttStream(text, {
            line: LyricLine => collected.add(line)
        })
        @Expect(collected.size, Int64(1))
        @Expect(collected[0].text, "正文")
    }

    // 空文本流式解析
    @TestCase
    func parseStreamEmpty() {
        let collected = ArrayList<LyricLine>()
        parseLrcStream("", {
            line: LyricLine => collected.add(line)
        })
        @Expect(collected.size, Int64(0))
    }
}
