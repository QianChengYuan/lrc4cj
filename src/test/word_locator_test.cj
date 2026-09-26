// 逐字定位单元测试。
// 覆盖：非增强行、增强行、空行、首行前、字之间、正好命中、currentWord 便捷方法。
package lrc4cj.test

import std.collection.*
import lrc4cj.model.*
import lrc4cj.core.*

@Test
class WordLocatorTests {
    // 构造非增强歌词（无 words）
    private func buildPlainLyrics(): Lyrics {
        let meta = LyricMeta()
        let lines = ArrayList<LyricLine>()
        lines.add(LyricLine(1000, "第一行", ArrayList<LyricWord>()))
        lines.add(LyricLine(3000, "第二行", ArrayList<LyricWord>()))
        lines.add(LyricLine(5000, "第三行", ArrayList<LyricWord>()))
        return Lyrics(meta, lines)
    }

    // 构造增强歌词（有 words）
    // 行 0: [00:01.00]<00:01.00>海风吹<00:02.00>过沙滩
    // 行 1: [00:05.00]<00:05.00>浪花拍<00:06.00>打海岸
    private func buildEnhancedLyrics(): Lyrics {
        let meta = LyricMeta()
        let lines = ArrayList<LyricLine>()

        let words0 = ArrayList<LyricWord>()
        words0.add(LyricWord(1000, "海风吹"))
        words0.add(LyricWord(2000, "过沙滩"))
        lines.add(LyricLine(1000, "海风吹过沙滩", words0))

        let words1 = ArrayList<LyricWord>()
        words1.add(LyricWord(5000, "浪花拍"))
        words1.add(LyricWord(6000, "打海岸"))
        lines.add(LyricLine(5000, "浪花拍打海岸", words1))

        return Lyrics(meta, lines)
    }

    // 空歌词 → None
    @TestCase
    func emptyLyrics() {
        let lyrics = Lyrics(LyricMeta(), ArrayList<LyricLine>())
        match (lyrics.locateWord(1000)) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
    }

    // 首行前 → None
    @TestCase
    func beforeFirstLine() {
        let lyrics = buildEnhancedLyrics()
        match (lyrics.locateWord(500)) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
    }

    // 非增强行：wordIndex 始终为 0
    @TestCase
    func plainLineWordIndexZero() {
        let lyrics = buildPlainLyrics()
        match (lyrics.locateWord(1500)) {
            case Some(pos) =>
                @Expect(pos.lineIndex, Int64(0))
                @Expect(pos.wordIndex, Int64(0))
            case None => @Assert(false)
        }
        match (lyrics.locateWord(4000)) {
            case Some(pos) =>
                @Expect(pos.lineIndex, Int64(1))
                @Expect(pos.wordIndex, Int64(0))
            case None => @Assert(false)
        }
    }

    // 增强行：正好命中第一个字
    @TestCase
    func enhancedExactFirstWord() {
        let lyrics = buildEnhancedLyrics()
        match (lyrics.locateWord(1000)) {
            case Some(pos) =>
                @Expect(pos.lineIndex, Int64(0))
                @Expect(pos.wordIndex, Int64(0))
            case None => @Assert(false)
        }
    }

    // 增强行：正好命中第二个字
    @TestCase
    func enhancedExactSecondWord() {
        let lyrics = buildEnhancedLyrics()
        match (lyrics.locateWord(2000)) {
            case Some(pos) =>
                @Expect(pos.lineIndex, Int64(0))
                @Expect(pos.wordIndex, Int64(1))
            case None => @Assert(false)
        }
    }

    // 增强行：两个字之间，返回前一个字
    @TestCase
    func enhancedBetweenWords() {
        let lyrics = buildEnhancedLyrics()
        match (lyrics.locateWord(1500)) {
            case Some(pos) =>
                @Expect(pos.lineIndex, Int64(0))
                @Expect(pos.wordIndex, Int64(0))
            case None => @Assert(false)
        }
    }

    // 增强行：第二行的字
    @TestCase
    func enhancedSecondLine() {
        let lyrics = buildEnhancedLyrics()
        match (lyrics.locateWord(5500)) {
            case Some(pos) =>
                @Expect(pos.lineIndex, Int64(1))
                @Expect(pos.wordIndex, Int64(0))
            case None => @Assert(false)
        }
        match (lyrics.locateWord(6500)) {
            case Some(pos) =>
                @Expect(pos.lineIndex, Int64(1))
                @Expect(pos.wordIndex, Int64(1))
            case None => @Assert(false)
        }
    }

    // 末行之后：返回最后一行最后一个字
    @TestCase
    func afterLastWord() {
        let lyrics = buildEnhancedLyrics()
        match (lyrics.locateWord(9999)) {
            case Some(pos) =>
                @Expect(pos.lineIndex, Int64(1))
                @Expect(pos.wordIndex, Int64(1))
            case None => @Assert(false)
        }
    }

    // currentWord 便捷方法：增强行返回当前字
    @TestCase
    func currentWordEnhanced() {
        let lyrics = buildEnhancedLyrics()
        match (lyrics.currentWord(1500)) {
            case Some(w) => @Expect(w.text, "海风吹")
            case None => @Assert(false)
        }
        match (lyrics.currentWord(2500)) {
            case Some(w) => @Expect(w.text, "过沙滩")
            case None => @Assert(false)
        }
    }

    // currentWord 便捷方法：非增强行返回 None
    @TestCase
    func currentWordPlain() {
        let lyrics = buildPlainLyrics()
        match (lyrics.currentWord(1500)) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
    }

    // currentWord 便捷方法：无匹配返回 None
    @TestCase
    func currentWordNoMatch() {
        let lyrics = buildEnhancedLyrics()
        match (lyrics.currentWord(500)) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
    }

    // 从真实增强 LRC 文本解析后定位
    @TestCase
    func locateAfterParse() {
        let text = "[ti:海底]\n[ar:凤凰传奇]\n" + "[00:12.46]<00:12.46>海风吹过<00:14.00>沙滩\n" +
            "[00:16.28]<00:16.28>浪花拍打<00:18.00>海岸\n"
        let lyrics = LrcParser().parseText(text)
        // 12460ms → 第 0 行第 0 字
        match (lyrics.locateWord(12460)) {
            case Some(pos) =>
                @Expect(pos.lineIndex, Int64(0))
                @Expect(pos.wordIndex, Int64(0))
            case None => @Assert(false)
        }
        // 14000ms → 第 0 行第 1 字
        match (lyrics.locateWord(14000)) {
            case Some(pos) =>
                @Expect(pos.lineIndex, Int64(0))
                @Expect(pos.wordIndex, Int64(1))
            case None => @Assert(false)
        }
        // 17000ms → 第 1 行第 0 字
        match (lyrics.locateWord(17000)) {
            case Some(pos) =>
                @Expect(pos.lineIndex, Int64(1))
                @Expect(pos.wordIndex, Int64(0))
            case None => @Assert(false)
        }
    }
}
