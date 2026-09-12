// Builder 模式单元测试。
package lrc4cj.test

import std.collection.*
import lrc4cj.core.*
import lrc4cj.model.*

@Test
class BuilderTests {

    // 基本构造
    @TestCase
    func buildBasic() {
        let lyrics = LyricsBuilder()
            .title("海底")
            .artist("凤凰传奇")
            .line(12460, "海风吹过沙滩")
            .line(16280, "浪花拍打海岸")
            .build()
        @Expect(lyrics.meta.title, "海底")
        @Expect(lyrics.meta.artist, "凤凰传奇")
        @Expect(lyrics.lines.size, Int64(2))
        @Expect(lyrics.lines[0].start, 12460)
        @Expect(lyrics.lines[0].text, "海风吹过沙滩")
    }

    // 全部元数据
    @TestCase
    func buildFullMeta() {
        let lyrics = LyricsBuilder()
            .title("歌名")
            .artist("歌手")
            .album("专辑")
            .author("作者")
            .offset(100)
            .length(200000)
            .line(0, "行")
            .build()
        @Expect(lyrics.meta.title, "歌名")
        @Expect(lyrics.meta.artist, "歌手")
        @Expect(lyrics.meta.album, "专辑")
        @Expect(lyrics.meta.author, "作者")
        @Expect(lyrics.meta.offset, 100)
        @Expect(lyrics.meta.length, 200000)
    }

    // 增强行
    @TestCase
    func buildEnhancedLine() {
        let words = ArrayList<LyricWord>()
        words.add(LyricWord(1000, "海"))
        words.add(LyricWord(1500, "底"))
        let lyrics = LyricsBuilder().enhancedLine(1000, words).build()
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.enhanced, true)
        @Expect(lyrics.lines[0].text, "海底")
        @Expect(lyrics.lines[0].words.size, Int64(2))
    }

    // 空构造
    @TestCase
    func buildEmpty() {
        let lyrics = LyricsBuilder().build()
        @Expect(lyrics.lines.size, Int64(0))
        @Expect(lyrics.meta.title, "")
    }

    // 链式调用后 lines 已排序
    @TestCase
    func buildSorted() {
        let lyrics = LyricsBuilder().line(3000, "第三").line(1000, "第一").line(2000, "第二").build()
        // Lyrics 构造时自动排序
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(lyrics.lines[1].start, 2000)
        @Expect(lyrics.lines[2].start, 3000)
    }
}
