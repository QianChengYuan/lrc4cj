// 双语歌词配对单元测试。
package lrc4cj.test

import std.collection.*
import lrc4cj.model.*

@Test
class BilingualTests {
    // 构造双语歌词：同时间戳两行
    private func buildBilingualLines(): ArrayList<LyricLine> {
        let lines = ArrayList<LyricLine>()
        lines.add(LyricLine(1000, "海风吹过沙滩", ArrayList<LyricWord>()))
        lines.add(LyricLine(1000, "Sea wind blows", ArrayList<LyricWord>()))
        lines.add(LyricLine(3000, "浪花拍打海岸", ArrayList<LyricWord>()))
        lines.add(LyricLine(3000, "Waves hit the shore", ArrayList<LyricWord>()))
        lines.add(LyricLine(5000, "独自一行", ArrayList<LyricWord>()))
        return lines
    }

    // 基本配对：同时间戳两行 → original + translation
    @TestCase
    func pairBasic() {
        let lines = buildBilingualLines()
        let pairs = pairBilingual(lines)
        // 3 组：(1000, 1000), (3000, 3000), (5000)
        @Expect(pairs.size, Int64(3))
        // 第 0 组
        @Expect(pairs[0].original.text, "海风吹过沙滩")
        match (pairs[0].translation) {
            case Some(t) => @Expect(t.text, "Sea wind blows")
            case None => @Assert(false)
        }
        // 第 1 组
        @Expect(pairs[1].original.text, "浪花拍打海岸")
        match (pairs[1].translation) {
            case Some(t) => @Expect(t.text, "Waves hit the shore")
            case None => @Assert(false)
        }
        // 第 2 组（无翻译）
        @Expect(pairs[2].original.text, "独自一行")
        match (pairs[2].translation) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
    }

    // 空列表
    @TestCase
    func pairEmpty() {
        let pairs = pairBilingual(ArrayList<LyricLine>())
        @Expect(pairs.size, Int64(0))
    }

    // 单行（无翻译）
    @TestCase
    func pairSingleLine() {
        let lines = ArrayList<LyricLine>()
        lines.add(LyricLine(1000, "唯一一行", ArrayList<LyricWord>()))
        let pairs = pairBilingual(lines)
        @Expect(pairs.size, Int64(1))
        match (pairs[0].translation) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
    }

    // 三行同时间戳 → original + translation + extra
    @TestCase
    func pairThreeLines() {
        let lines = ArrayList<LyricLine>()
        lines.add(LyricLine(1000, "原文", ArrayList<LyricWord>()))
        lines.add(LyricLine(1000, "翻译", ArrayList<LyricWord>()))
        lines.add(LyricLine(1000, "罗马音", ArrayList<LyricWord>()))
        let pairs = pairBilingual(lines)
        @Expect(pairs.size, Int64(1))
        @Expect(pairs[0].original.text, "原文")
        match (pairs[0].translation) {
            case Some(t) => @Expect(t.text, "翻译")
            case None => @Assert(false)
        }
        @Expect(pairs[0].extra.size, Int64(1))
        @Expect(pairs[0].extra[0].text, "罗马音")
    }

    // 全部无翻译
    @TestCase
    func pairNoTranslation() {
        let lines = ArrayList<LyricLine>()
        lines.add(LyricLine(1000, "第一行", ArrayList<LyricWord>()))
        lines.add(LyricLine(2000, "第二行", ArrayList<LyricWord>()))
        lines.add(LyricLine(3000, "第三行", ArrayList<LyricWord>()))
        let pairs = pairBilingual(lines)
        @Expect(pairs.size, Int64(3))
        for (pair in pairs) {
            match (pair.translation) {
                case Some(_) => @Assert(false)
                case None => @Assert(true)
            }
        }
    }

    // extractTranslations
    @TestCase
    func extractTranslationsBasic() {
        let lines = buildBilingualLines()
        let translations = extractTranslations(lines)
        // 2 行有翻译
        @Expect(translations.size, Int64(2))
        @Expect(translations[0][1], "Sea wind blows")
        @Expect(translations[1][1], "Waves hit the shore")
    }

    // 从 Lyrics 构造后配对
    @TestCase
    func pairFromLyrics() {
        let lines = ArrayList<LyricLine>()
        lines.add(LyricLine(1000, "海风吹过沙滩", ArrayList<LyricWord>()))
        lines.add(LyricLine(1000, "Sea wind blows", ArrayList<LyricWord>()))
        lines.add(LyricLine(3000, "浪花拍打海岸", ArrayList<LyricWord>()))
        let lyrics = Lyrics(LyricMeta(), lines)
        let pairs = pairBilingual(lyrics.lines)
        @Expect(pairs.size, Int64(2))
        @Expect(pairs[0].original.text, "海风吹过沙滩")
        match (pairs[0].translation) {
            case Some(t) => @Expect(t.text, "Sea wind blows")
            case None => @Assert(false)
        }
    }
}
