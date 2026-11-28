// SMI / TTML 解析器单元测试（v0.8.0 新增）。
//
// 覆盖：格式探测、时间形式（时钟/偏移/帧）、标题兜底、标记剥离与实体还原、
// 无 begin 的容错，以及 serializeBytes 对解析-only 格式的拒绝。
package lrc4cj.test

import std.collection.*
import lrc4cj.core.*
import lrc4cj.model.*

let smiSample =
    "<SAMI>\n" +
    "<HEAD>\n" +
    "<TITLE>测试歌曲</TITLE>\n" +
    "<STYLE Type=\"text/css\">.P { color: white }</STYLE>\n" +
    "</HEAD>\n" +
    "<BODY>\n" +
    "<SYNC Start=0><P Class=SRoc>第一行</P>\n" +
    "<SYNC Start=2000><P Class=SRoc>第二行<br>第二行续</P>\n" +
    "<SYNC Start=3500><P Class=SRoc>第三行 &amp; 结尾</P>\n" +
    "</BODY>\n" +
    "</SAMI>"

let ttmlSample =
    "<tt xmlns=\"...\" ttp:frameRate=\"30\">\n" +
    "  <head><metadata><title>测试字幕</title></metadata></head>\n" +
    "  <body><div>\n" +
    "    <p begin=\"00:00:01.000\" end=\"00:00:03.000\">第一行</p>\n" +
    "    <p begin=\"00:02.500\">第二行</p>\n" +
    "    <p begin=\"1.5s\">第三行</p>\n" +
    "    <p begin=\"1500ms\">第四行</p>\n" +
    "    <p begin=\"1m2s\">第五行</p>\n" +
    "    <p begin=\"10f\"><span>第六行</span></p>\n" +
    "    <p>无 begin 应跳过</p>\n" +
    "  </div></body>\n" +
    "</tt>"

@Test
class SmiParserTests {
    @TestCase
    func detectSmi() {
        @Expect(detectFormat(smiSample.toArray()), LyricFormat.Smi)
        @Expect(SmiParser().detect(smiSample.toArray()), true)
    }

    @TestCase
    func parseTimeline() {
        let lyrics = SmiParser().parseText(smiSample)
        @Expect(lyrics.lines.size, 3)
        @Expect(lyrics.lines[0].start, 0)
        @Expect(lyrics.lines[0].text, "第一行")
        @Expect(lyrics.lines[1].start, 2000)
        @Expect(lyrics.lines[1].text, "第二行\n第二行续")
        @Expect(lyrics.lines[2].start, 3500)
        @Expect(lyrics.lines[2].text, "第三行 & 结尾")
    }

    @TestCase
    func parseTitle() {
        let lyrics = SmiParser().parseText(smiSample)
        @Expect(lyrics.meta.title, "测试歌曲")
    }

    @TestCase
    func quotedStartAttribute() {
        let text = "<SAMI><BODY><SYNC Start=\"500\"><P>被引号包裹的时间</P></BODY></SAMI>"
        let lyrics = SmiParser().parseText(text)
        @Expect(lyrics.lines.size, 1)
        @Expect(lyrics.lines[0].start, 500)
    }

    @TestCase
    func skipInvalidStart() {
        let text = "<SAMI><BODY><SYNC Start=abc><P>无效时间</P><SYNC Start=100><P>有效</P></BODY></SAMI>"
        let lyrics = SmiParser().parseText(text)
        @Expect(lyrics.lines.size, 1)
        @Expect(lyrics.lines[0].text, "有效")
    }

    @TestCase
    func fileNameFallback() {
        let text = "<SAMI><BODY><SYNC Start=0><P>歌词</P></BODY></SAMI>"
        let lyrics = SmiParser().parseText(text, fileName: Some("海底 - 凤凰传奇.smi"))
        @Expect(lyrics.bestTitle(), "海底")
        @Expect(lyrics.bestArtist(), "凤凰传奇")
    }
}

@Test
class TtmlParserTests {
    @TestCase
    func detectTtml() {
        @Expect(detectFormat(ttmlSample.toArray()), LyricFormat.Ttml)
        @Expect(TtmlParser().detect(ttmlSample.toArray()), true)
    }

    @TestCase
    func parseTimeline() {
        let lyrics = TtmlParser().parseText(ttmlSample)
        // 7 个 <p>，其中 1 个无 begin 被跳过；Lyrics 构造时按 start 升序稳定排序
        @Expect(lyrics.lines.size, 6)
        @Expect(lyrics.lines[0].start, 333)
        @Expect(lyrics.lines[0].text, "第六行")
        @Expect(lyrics.lines[1].start, 1000)
        @Expect(lyrics.lines[1].text, "第一行")
        @Expect(lyrics.lines[2].start, 1500)
        @Expect(lyrics.lines[2].text, "第三行")
        @Expect(lyrics.lines[3].start, 1500)
        @Expect(lyrics.lines[3].text, "第四行")
        @Expect(lyrics.lines[4].start, 2500)
        @Expect(lyrics.lines[4].text, "第二行")
        @Expect(lyrics.lines[5].start, 62000)
        @Expect(lyrics.lines[5].text, "第五行")
    }

    // ttp:frameRate=30，10f = 333ms（排序后为第一行）
    @TestCase
    func frameTimeUsesDeclaredFrameRate() {
        let lyrics = TtmlParser().parseText(ttmlSample)
        @Expect(lyrics.lines[0].start, 333)
        @Expect(lyrics.lines[0].text, "第六行")
    }

    // 未声明帧率时按 30fps 默认换算
    @TestCase
    func frameTimeDefaultFrameRate() {
        let text = "<tt><body><div><p begin=\"30f\">默认帧率</p></div></body></tt>"
        let lyrics = TtmlParser().parseText(text)
        @Expect(lyrics.lines.size, 1)
        @Expect(lyrics.lines[0].start, 1000)
    }

    @TestCase
    func differentFrameRate() {
        let text = "<tt ttp:frameRate=\"25\"><body><div><p begin=\"25f\">25帧</p></div></body></tt>"
        let lyrics = TtmlParser().parseText(text)
        @Expect(lyrics.lines.size, 1)
        @Expect(lyrics.lines[0].start, 1000)
    }

    @TestCase
    func parseTitle() {
        let lyrics = TtmlParser().parseText(ttmlSample)
        @Expect(lyrics.meta.title, "测试字幕")
    }

    @TestCase
    func clockWithoutFraction() {
        let text = "<tt><body><div><p begin=\"00:00:05\">无小数</p></div></body></tt>"
        let lyrics = TtmlParser().parseText(text)
        @Expect(lyrics.lines.size, 1)
        @Expect(lyrics.lines[0].start, 5000)
    }

    @TestCase
    func bareSecondsBegin() {
        // Apple Music / AMLL TTML 使用无单位裸秒 begin，应解析为毫秒而不是丢弃
        let text = "<tt><body><div><p begin=\"1.278\">裸秒一</p><p begin=\"59.028\">裸秒二</p><p begin=\"0.5\">裸秒三</p></div></body></tt>"
        let lyrics = TtmlParser().parseText(text)
        @Expect(lyrics.lines.size, 3)
        @Expect(lyrics.lines[0].start, 500)
        @Expect(lyrics.lines[1].start, 1278)
        @Expect(lyrics.lines[2].start, 59028)
    }

    @TestCase
    func entityAndBrHandling() {
        let text = "<tt><body><div><p begin=\"1s\">A<br/>B &amp; C</p></div></body></tt>"
        let lyrics = TtmlParser().parseText(text)
        @Expect(lyrics.lines[0].text, "A\nB & C")
    }

    @TestCase
    func unsupportedSerialization() {
        var caught = false
        try {
            let _ = serializeBytes(smiTtmlSampleLyrics(), format: LyricFormat.Ttml)
        } catch (e: LrcException) {
            caught = true
            @Expect(e.error.message().contains("仅支持解析"), true)
        }
        @Expect(caught, true)
    }
}

// 供不支持序列化断言使用的最小 Lyrics
func smiTtmlSampleLyrics(): Lyrics {
    return Lyrics(LyricMeta(), ArrayList<LyricLine>())
}
