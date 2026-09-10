// SRT 解析器单元测试。
// 设计方案第 8 节：标准解析 / 序号容错 / 多行正文 / 互转 / 末行估算。
package lrc4cj.test

import std.collection.*
import lrc4cj.core.*
import lrc4cj.model.*

@Test
class SrtParserTests {

    // 标准 SRT 解析
    @TestCase
    func parseBasic() {
        let p = SrtParser()
        let text = "1\n00:00:01,000 --> 00:00:02,000\n第一行\n\n2\n00:00:03,500 --> 00:00:05,000\n第二行\n\n"
        let lyrics = p.parseText(text)
        @Expect(lyrics.lines.size, Int64(2))
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(lyrics.lines[0].text, "第一行")
        @Expect(lyrics.lines[1].start, 3500)
        @Expect(lyrics.lines[1].text, "第二行")
    }

    // 序号缺失容错
    @TestCase
    func parseNoIndex() {
        let p = SrtParser()
        let text = "00:00:01,000 --> 00:00:02,000\n没有序号\n\n"
        let lyrics = p.parseText(text)
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(lyrics.lines[0].text, "没有序号")
    }

    // 序号不连续容错
    @TestCase
    func parseNonSequential() {
        let p = SrtParser()
        let text = "5\n00:00:01,000 --> 00:00:02,000\n行一\n\n99\n00:00:03,000 --> 00:00:04,000\n行二\n\n"
        let lyrics = p.parseText(text)
        @Expect(lyrics.lines.size, Int64(2))
        @Expect(lyrics.lines[0].text, "行一")
        @Expect(lyrics.lines[1].text, "行二")
    }

    // 多行正文
    @TestCase
    func parseMultiLineText() {
        let p = SrtParser()
        let text = "1\n00:00:01,000 --> 00:00:02,000\n第一行\n继续\n\n"
        let lyrics = p.parseText(text)
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].text, "第一行\n继续")
    }

    // 空文本
    @TestCase
    func parseEmpty() {
        let p = SrtParser()
        let lyrics = p.parseText("")
        @Expect(lyrics.lines.size, Int64(0))
    }

    // LRC → SRT 转换：非末行 end = 下一行 start，末行 end = start + 3000
    @TestCase
    func lrcToSrtConversion() {
        let lrc = LrcParser()
        let lyrics = lrc.parseText("[00:01.00]第一\n[00:03.50]第二\n")
        let srt = lrcToSrt(lyrics)
        // 第一行：01,000 --> 03,500（下一行 start）
        @Expect(srt.contains("00:00:01,000 --> 00:00:03,500"), true)
        // 末行：03,500 --> 06,500（start + 3s）
        @Expect(srt.contains("00:00:03,500 --> 00:00:06,500"), true)
        @Expect(srt.contains("第一"), true)
        @Expect(srt.contains("第二"), true)
    }

    // SRT → LRC 转换：end 信息丢弃，仅用 start
    @TestCase
    func srtToLrcConversion() {
        let p = SrtParser()
        let text = "1\n00:00:01,000 --> 00:00:02,000\n行\n\n"
        let lyrics = p.parseText(text)
        let lrc = srtToLrc(lyrics)
        @Expect(lrc.contains("[00:01.00]行"), true)
    }

    // SRT 解析后 Lyrics.indexAt 二分查找可用
    @TestCase
    func indexAtAfterParse() {
        let p = SrtParser()
        let text = "1\n00:00:01,000 --> 00:00:02,000\n行一\n\n2\n00:00:03,000 --> 00:00:04,000\n行二\n\n"
        let lyrics = p.parseText(text)
        match (lyrics.indexAt(1500)) {
            case Some(i) => @Expect(i, 0)
            case None => @Assert(false)
        }
        match (lyrics.indexAt(3500)) {
            case Some(i) => @Expect(i, 1)
            case None => @Assert(false)
        }
        match (lyrics.indexAt(500)) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
    }

    // CRLF 换行容错
    @TestCase
    func parseCrlf() {
        let p = SrtParser()
        let text = "1\r\n00:00:01,000 --> 00:00:02,000\r\n行一\r\n\r\n"
        let lyrics = p.parseText(text)
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].text, "行一")
    }

    // 自定义末行时长：lrcToSrt(defaultLastDurationMs: 5000)
    @TestCase
    func lrcToSrtCustomDuration() {
        let lrc = LrcParser()
        let lyrics = lrc.parseText("[00:01.00]行\n")
        let srt = lrcToSrt(lyrics, defaultLastDurationMs: 5000)
        // 唯一行为末行：01,000 --> 06,000（start + 5s）
        @Expect(srt.contains("00:00:01,000 --> 00:00:06,000"), true)
    }
}
