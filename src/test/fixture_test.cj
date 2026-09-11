// 真实样本端到端测试：UTF-8 / GBK / BOM / CRLF / 乱序 / 脏数据 / SRT。
// 对应 v0.2.0 P0-6 真实样本测试集。
package lrc4cj.test

import lrc4cj.core.*
import lrc4cj.model.*

@Test
class FixtureTests {

    // UTF-8 基础 LRC：元数据 + 12 行歌词
    @TestCase
    func parseBasicUtf8() {
        if (!fixtureExists("01-basic-utf8.lrc")) {
            return
        }
        let p = LrcParser()
        let lyrics = p.parse(fixturePath("01-basic-utf8.lrc"))
        @Expect(lyrics.meta.title, "Amazing Grace")
        @Expect(lyrics.meta.artist, "John Newton")
        @Expect(lyrics.lines.size, Int64(12))
        @Expect(lyrics.lines[0].text, "Amazing grace, how sweet the sound")
    }

    // UTF-8 中文 LRC：元数据 + 19 行歌词
    @TestCase
    func parseChineseUtf8() {
        if (!fixtureExists("02-chinese-utf8.lrc")) {
            return
        }
        let p = LrcParser()
        let lyrics = p.parse(fixturePath("02-chinese-utf8.lrc"))
        @Expect(lyrics.meta.title, "水调歌头")
        @Expect(lyrics.meta.artist, "苏轼")
        @Expect(lyrics.lines.size, Int64(19))
        @Expect(lyrics.lines[0].text, "明月几时有")
        @Expect(lyrics.lines[18].text, "千里共婵娟")
    }

    // GBK 中文 LRC：通过 charset4cj 回落解码
    @TestCase
    func parseChineseGbk() {
        if (!fixtureExists("06-chinese-gbk.lrc")) {
            return
        }
        let p = LrcParser()
        let lyrics = p.parse(fixturePath("06-chinese-gbk.lrc"))
        @Expect(lyrics.meta.title, "水调歌头")
        @Expect(lyrics.meta.artist, "苏轼")
        @Expect(lyrics.lines.size, Int64(19))
        @Expect(lyrics.lines[0].text, "明月几时有")
    }

    // BOM + CRLF：剥离 BOM、规范换行后正确解析
    @TestCase
    func parseBomCrlf() {
        if (!fixtureExists("07-bom-crlf.lrc")) {
            return
        }
        let p = LrcParser()
        let lyrics = p.parse(fixturePath("07-bom-crlf.lrc"))
        @Expect(lyrics.lines.size > Int64(0), true)
    }

    // 乱序时间戳：解析后按 start 升序排列
    @TestCase
    func parseUnsortedTimestamps() {
        if (!fixtureExists("09-unsorted-timestamps.lrc")) {
            return
        }
        let p = LrcParser()
        let lyrics = p.parse(fixturePath("09-unsorted-timestamps.lrc"))
        @Expect(lyrics.meta.title, "Shall I Compare Thee")
        @Expect(lyrics.lines.size, Int64(8))
        // 验证排序：首行 start < 末行 start
        @Expect(lyrics.lines[0].start < lyrics.lines[7].start, true)
        // 验证整体升序
        var i = 0
        while (i < lyrics.lines.size - 1) {
            @Expect(lyrics.lines[i].start <= lyrics.lines[i + 1].start, true)
            i += 1
        }
    }

    // SRT 文件：5 条字幕
    @TestCase
    func parseSrtFile() {
        if (!fixtureExists("10-sample.srt")) {
            return
        }
        let p = SrtParser()
        let lyrics = p.parse(fixturePath("10-sample.srt"))
        @Expect(lyrics.lines.size, Int64(5))
        @Expect(lyrics.lines[0].text, "Amazing grace, how sweet the sound")
        @Expect(lyrics.lines[0].start, 0)
    }

    // 仅元数据：0 行歌词
    @TestCase
    func parseMetadataOnly() {
        if (!fixtureExists("11-metadata-only.lrc")) {
            return
        }
        let p = LrcParser()
        let lyrics = p.parse(fixturePath("11-metadata-only.lrc"))
        @Expect(lyrics.meta.title, "House of the Rising Sun")
        @Expect(lyrics.meta.artist, "Traditional")
        @Expect(lyrics.lines.size, Int64(0))
    }

    // 脏数据混合：注释、非法时间、多时间戳、秒数超 59、空文本、行首空白
    @TestCase
    func parseDirtyMixed() {
        if (!fixtureExists("12-dirty-mixed.lrc")) {
            return
        }
        let p = LrcParser()
        let lyrics = p.parse(fixturePath("12-dirty-mixed.lrc"))
        @Expect(lyrics.meta.title, "House of the Rising Sun")
        @Expect(lyrics.meta.offset, -300)
        // 预期 9 行：
        //   2 行正常 + 2 行多时间戳 + 1 行 sec>=60 + 1 行空文本 + 2 行正常 + 1 行行首空白
        @Expect(lyrics.lines.size, Int64(9))
        // 验证空文本行存在
        var hasEmptyText = false
        for (line in lyrics.lines) {
            if (line.text.isEmpty()) {
                hasEmptyText = true
            }
        }
        @Expect(hasEmptyText, true)
    }

    // 空文件：0 行歌词
    @TestCase
    func parseEmptyFile() {
        if (!fixtureExists("empty.lrc")) {
            return
        }
        let p = LrcParser()
        let lyrics = p.parse(fixturePath("empty.lrc"))
        @Expect(lyrics.lines.size, Int64(0))
    }

    // 格式探测：LRC / SRT / Unknown
    @TestCase
    func detectFormats() {
        if (fixtureExists("01-basic-utf8.lrc")) {
            let bytes = readFixtureBytes("01-basic-utf8.lrc")
            @Expect(detectFormat(bytes), LyricFormat.Lrc)
        }
        if (fixtureExists("10-sample.srt")) {
            let bytes = readFixtureBytes("10-sample.srt")
            @Expect(detectFormat(bytes), LyricFormat.Srt)
        }
        @Expect(detectFormat([]), LyricFormat.Unknown)
    }

    // bestTitle 从真实文件名推断
    @TestCase
    func bestTitleFromRealFileName() {
        if (!fixtureExists("海底（Live）-凤凰传奇.lrc")) {
            return
        }
        let p = LrcParser()
        let lyrics = p.parse(fixturePath("海底（Live）-凤凰传奇.lrc"))
        // 该文件无元数据标签时从文件名推断
        let title = lyrics.bestTitle()
        let artist = lyrics.bestArtist()
        // 验证非空（元数据或文件名推断至少有一个）
        @Expect(title.size > Int64(0), true)
        @Expect(artist.size > Int64(0), true)
    }
}
