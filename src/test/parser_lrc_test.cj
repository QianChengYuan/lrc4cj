// LRC 解析器单元测试。
// 设计方案第 8 节：元数据 / offset / 多标签 / 增强 / 乱序 / 序列化往返。
package lrc4cj.test

import std.collection.*
import lrc4cj.core.*
import lrc4cj.model.*

@Test
class LrcParserTests {

    // 基础 LRC：单时间标签
    @TestCase
    func parseBasic() {
        let p = LrcParser()
        let lyrics = p.parseText("[00:01.00]第一行\n[00:03.50]第二行\n")
        @Expect(lyrics.lines.size, Int64(2))
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(lyrics.lines[0].text, "第一行")
        @Expect(lyrics.lines[1].start, 3500)
        @Expect(lyrics.lines[1].text, "第二行")
    }

    // 元数据解析（标准字段）
    @TestCase
    func parseMetaStandard() {
        let p = LrcParser()
        let lyrics = p.parseText("[ti:歌曲名]\n[ar:歌手]\n[al:专辑]\n[by:制作]\n[length:200000]\n[00:01.00]行\n")
        @Expect(lyrics.meta.title, "歌曲名")
        @Expect(lyrics.meta.artist, "歌手")
        @Expect(lyrics.meta.album, "专辑")
        @Expect(lyrics.meta.author, "制作")
        @Expect(lyrics.meta.length, 200000)
        @Expect(lyrics.lines.size, Int64(1))
    }

    // 元数据解析（非标准标签存入 extra）
    @TestCase
    func parseMetaExtra() {
        let p = LrcParser()
        let lyrics = p.parseText("[re:player]\n[ve:1.0]\n[00:01.00]行\n")
        match (lyrics.meta.extra.get("re")) {
            case Some(v) => @Expect(v, "player")
            case None => @Assert(false)
        }
        match (lyrics.meta.extra.get("ve")) {
            case Some(v) => @Expect(v, "1.0")
            case None => @Assert(false)
        }
    }

    // 多时间戳标签展开：同一行多个 [mm:ss.xx] → 多行
    @TestCase
    func parseMultiTimestamp() {
        let p = LrcParser()
        let lyrics = p.parseText("[00:01.00][00:03.00]重复行\n")
        @Expect(lyrics.lines.size, Int64(2))
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(lyrics.lines[0].text, "重复行")
        @Expect(lyrics.lines[1].start, 3000)
        @Expect(lyrics.lines[1].text, "重复行")
    }

    // 增强 LRC：逐字 <mm:ss.cc>word
    @TestCase
    func parseEnhanced() {
        let p = LrcParser()
        let lyrics = p.parseText("[00:01.00]<00:01.00>你<00:01.50>好\n")
        @Expect(lyrics.lines.size, Int64(1))
        let line = lyrics.lines[0]
        @Expect(line.start, 1000)
        @Expect(line.text, "你好")
        @Expect(line.isEnhanced(), true)
        @Expect(line.words.size, Int64(2))
        @Expect(line.words[0].start, 1000)
        @Expect(line.words[0].text, "你")
        @Expect(line.words[1].start, 1500)
        @Expect(line.words[1].text, "好")
        @Expect(lyrics.enhanced, true)
    }

    // offset 应用：解析时自动应用，正值
    @TestCase
    func parseOffsetPositive() {
        let p = LrcParser()
        let lyrics = p.parseText("[offset:500]\n[00:01.00]行\n")
        @Expect(lyrics.meta.offset, 500)
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].start, 1500) // 1000 + 500
    }

    // offset 应用：负值截断为 0
    @TestCase
    func parseOffsetNegativeClamp() {
        let p = LrcParser()
        let lyrics = p.parseText("[offset:-1500]\n[00:01.00]行\n")
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].start, 0) // 1000 - 1500 = -500 → 0
    }

    // 乱序输入 → Lyrics 构造时按 start 升序排序
    @TestCase
    func parseUnsorted() {
        let p = LrcParser()
        let lyrics = p.parseText("[00:03.00]c\n[00:01.00]a\n[00:02.00]b\n")
        @Expect(lyrics.lines.size, Int64(3))
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(lyrics.lines[0].text, "a")
        @Expect(lyrics.lines[1].start, 2000)
        @Expect(lyrics.lines[1].text, "b")
        @Expect(lyrics.lines[2].start, 3000)
        @Expect(lyrics.lines[2].text, "c")
    }

    // 空文本 → 空行
    @TestCase
    func parseEmpty() {
        let p = LrcParser()
        let lyrics = p.parseText("")
        @Expect(lyrics.lines.size, Int64(0))
    }

    // 无时间标签的纯文本行 → 跳过
    @TestCase
    func parseNoTimestamp() {
        let p = LrcParser()
        let lyrics = p.parseText("纯文本行\n[00:01.00]有标签\n")
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].text, "有标签")
    }

    // plain 模式：忽略时间标签，每行非空文本作为一行 start=0
    @TestCase
    func parsePlain() {
        let p = LrcParser()
        let lyrics = p.parsePlain("[ti:歌]\n[00:01.00]第一\n第二\n")
        @Expect(lyrics.lines.size, Int64(3))
        @Expect(lyrics.lines[0].start, 0)
        @Expect(lyrics.lines[0].text, "[ti:歌]")
        @Expect(lyrics.lines[1].text, "[00:01.00]第一")
        @Expect(lyrics.lines[2].text, "第二")
    }

    // 序列化往返：serializeLrc → parseText，无 offset 时一致
    @TestCase
    func serializeRoundtrip() {
        let p = LrcParser()
        let original = "[ar:歌手]\n[00:01.00]第一\n[00:03.50]第二\n"
        let lyrics = p.parseText(original)
        let serialized = serializeLrc(lyrics)
        let reparsed = p.parseText(serialized)
        @Expect(reparsed.meta.artist, "歌手")
        @Expect(reparsed.lines.size, Int64(2))
        @Expect(reparsed.lines[0].start, 1000)
        @Expect(reparsed.lines[0].text, "第一")
        @Expect(reparsed.lines[1].start, 3500)
        @Expect(reparsed.lines[1].text, "第二")
    }

    // 增强 LRC 序列化往返：words 可还原
    @TestCase
    func enhancedRoundtrip() {
        let p = LrcParser()
        let original = "[00:01.00]<00:01.00>你<00:01.50>好\n"
        let lyrics = p.parseText(original)
        let serialized = serializeLrc(lyrics)
        let reparsed = p.parseText(serialized)
        @Expect(reparsed.lines.size, Int64(1))
        @Expect(reparsed.lines[0].text, "你好")
        @Expect(reparsed.lines[0].isEnhanced(), true)
        @Expect(reparsed.lines[0].words.size, Int64(2))
        @Expect(reparsed.lines[0].words[0].text, "你")
        @Expect(reparsed.lines[0].words[1].text, "好")
    }

    // CRLF 换行容错
    @TestCase
    func parseCrlf() {
        let p = LrcParser()
        let lyrics = p.parseText("[00:01.00]行一\r\n[00:02.00]行二\r\n")
        @Expect(lyrics.lines.size, Int64(2))
        @Expect(lyrics.lines[0].text, "行一")
        @Expect(lyrics.lines[1].text, "行二")
    }

    // Lyrics.indexAt 二分查找：解析后可直接用于播放定位
    @TestCase
    func indexAtAfterParse() {
        let p = LrcParser()
        let lyrics = p.parseText("[00:01.00]第一\n[00:03.00]第二\n")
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

    // 容错：无小数时间标签 [00:01] 正常解析
    @TestCase
    func parseNoFractionTimestamp() {
        let p = LrcParser()
        let lyrics = p.parseText("[00:01]第一行\n[00:03]第二行\n")
        @Expect(lyrics.lines.size, Int64(2))
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(lyrics.lines[0].text, "第一行")
        @Expect(lyrics.lines[1].start, 3000)
    }

    // 容错：负时间截断为 0，不丢失歌词行
    @TestCase
    func parseNegativeTimestampClamped() {
        let p = LrcParser()
        let lyrics = p.parseText("[-00:01.00]负时间行\n[00:02.00]正常行\n")
        @Expect(lyrics.lines.size, Int64(2))
        @Expect(lyrics.lines[0].start, 0)
        @Expect(lyrics.lines[0].text, "负时间行")
        @Expect(lyrics.lines[1].start, 2000)
    }

    // 容错：时间重叠保留所有行（不去重）
    @TestCase
    func parseOverlappingTimestamps() {
        let p = LrcParser()
        let lyrics = p.parseText("[00:01.00]第一行\n[00:01.00]同时间行\n")
        @Expect(lyrics.lines.size, Int64(2))
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(lyrics.lines[0].text, "第一行")
        @Expect(lyrics.lines[1].start, 1000)
        @Expect(lyrics.lines[1].text, "同时间行")
    }

    // 容错：sec >= 60 不判失败，按数值计算
    @TestCase
    func parseSecondsOver60() {
        let p = LrcParser()
        let lyrics = p.parseText("[00:65.00]行\n")
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].start, 65000)
    }
}
