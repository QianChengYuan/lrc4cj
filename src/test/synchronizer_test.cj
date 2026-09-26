// 播放器同步器单元测试。
// 覆盖：行变化回调、字变化回调、无回调、重置、非增强行、空歌词。
//
// 注意：仓颉 Lambda 不能捕获 var 变量后延迟调用，
// 故用 ArrayList 容器（let 引用）记录回调结果。
package lrc4cj.test

import std.collection.*
import lrc4cj.model.*

@Test
class SynchronizerTests {
    // 构造增强歌词
    // 行 0: 1000ms <1000>海风吹<2000>过沙滩
    // 行 1: 5000ms <5000>浪花拍<6000>打海岸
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

    // 构造非增强歌词
    private func buildPlainLyrics(): Lyrics {
        let meta = LyricMeta()
        let lines = ArrayList<LyricLine>()
        lines.add(LyricLine(1000, "第一行", ArrayList<LyricWord>()))
        lines.add(LyricLine(3000, "第二行", ArrayList<LyricWord>()))
        return Lyrics(meta, lines)
    }

    // 行变化回调：首次 update 命中行时触发
    @TestCase
    func lineChangeOnFirstUpdate() {
        let lyrics = buildEnhancedLyrics()
        let receivedIdx = ArrayList<Int64>()
        let receivedText = ArrayList<String>()
        let sync = LyricsSynchronizer(lyrics).onLineChange(
            {
                idx, line =>
                    receivedIdx.add(idx)
                    receivedText.add(line.text)
            }
        )
        sync.update(1500)
        @Expect(receivedIdx.size, Int64(1))
        @Expect(receivedIdx[0], Int64(0))
        @Expect(receivedText[0], "海风吹过沙滩")
    }

    // 行变化回调：同行不重复触发
    @TestCase
    func lineChangeNoRepeat() {
        let lyrics = buildEnhancedLyrics()
        let callCount = ArrayList<Int64>()
        let sync = LyricsSynchronizer(lyrics).onLineChange({
            _, _ => callCount.add(Int64(1))
        })
        sync.update(1500) // 命中行 0
        sync.update(1800) // 仍在行 0
        @Expect(callCount.size, Int64(1))
    }

    // 行变化回调：跨行时触发
    @TestCase
    func lineChangeOnCrossLine() {
        let lyrics = buildEnhancedLyrics()
        let indices = ArrayList<Int64>()
        let sync = LyricsSynchronizer(lyrics).onLineChange({
            idx, _ => indices.add(idx)
        })
        sync.update(1500) // 行 0
        sync.update(5500) // 行 1
        @Expect(indices.size, Int64(2))
        @Expect(indices[1], Int64(1))
    }

    // 字变化回调：增强行触发
    @TestCase
    func wordChangeEnhanced() {
        let lyrics = buildEnhancedLyrics()
        let wordTexts = ArrayList<String>()
        let sync = LyricsSynchronizer(lyrics).onWordChange({
            _, word => wordTexts.add(word.text)
        })
        sync.update(1000) // 第 0 字
        @Expect(wordTexts.size, Int64(1))
        @Expect(wordTexts[0], "海风吹")
        sync.update(2000) // 第 1 字
        @Expect(wordTexts.size, Int64(2))
        @Expect(wordTexts[1], "过沙滩")
    }

    // 字变化回调：同字不重复触发
    @TestCase
    func wordChangeNoRepeat() {
        let lyrics = buildEnhancedLyrics()
        let callCount = ArrayList<Int64>()
        let sync = LyricsSynchronizer(lyrics).onWordChange({
            _, _ => callCount.add(Int64(1))
        })
        sync.update(1500) // 第 0 字
        sync.update(1800) // 仍在第 0 字
        @Expect(callCount.size, Int64(1))
    }

    // 非增强行：不触发字变化回调
    @TestCase
    func noWordChangeForPlain() {
        let lyrics = buildPlainLyrics()
        let wordCalls = ArrayList<Int64>()
        let lineCalls = ArrayList<Int64>()
        let sync = LyricsSynchronizer(lyrics)
            .onLineChange({_, _ => lineCalls.add(Int64(1))})
            .onWordChange({_, _ => wordCalls.add(Int64(1))})
        sync.update(1500) // 行 0
        @Expect(lineCalls.size, Int64(1))
        @Expect(wordCalls.size, Int64(0))
    }

    // 未到首行：不触发回调
    @TestCase
    func beforeFirstLine() {
        let lyrics = buildEnhancedLyrics()
        let callCount = ArrayList<Int64>()
        let sync = LyricsSynchronizer(lyrics).onLineChange({
            _, _ => callCount.add(Int64(1))
        })
        sync.update(500) // 未到首行
        @Expect(callCount.size, Int64(0))
        sync.update(1500) // 命中行 0
        @Expect(callCount.size, Int64(1))
    }

    // 空歌词：不触发回调
    @TestCase
    func emptyLyrics() {
        let lyrics = Lyrics(LyricMeta(), ArrayList<LyricLine>())
        let callCount = ArrayList<Int64>()
        let sync = LyricsSynchronizer(lyrics).onLineChange({
            _, _ => callCount.add(Int64(1))
        })
        sync.update(1000)
        @Expect(callCount.size, Int64(0))
    }

    // reset 后重新触发回调
    @TestCase
    func resetRetrigger() {
        let lyrics = buildEnhancedLyrics()
        let callCount = ArrayList<Int64>()
        let sync = LyricsSynchronizer(lyrics).onLineChange({
            _, _ => callCount.add(Int64(1))
        })
        sync.update(1500) // 行 0
        @Expect(callCount.size, Int64(1))
        sync.reset()
        sync.update(1500) // 重新触发
        @Expect(callCount.size, Int64(2))
    }

    // currentLineIndex
    @TestCase
    func currentLineIndex() {
        let lyrics = buildEnhancedLyrics()
        let sync = LyricsSynchronizer(lyrics)
        match (sync.currentLineIndex()) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
        sync.update(1500)
        match (sync.currentLineIndex()) {
            case Some(idx) => @Expect(idx, Int64(0))
            case None => @Assert(false)
        }
    }

    // 同时设置行和字回调
    @TestCase
    func bothCallbacks() {
        let lyrics = buildEnhancedLyrics()
        let lineCount = ArrayList<Int64>()
        let wordCount = ArrayList<Int64>()
        let sync = LyricsSynchronizer(lyrics)
            .onLineChange({_, _ => lineCount.add(Int64(1))})
            .onWordChange({_, _ => wordCount.add(Int64(1))})
        sync.update(1000) // 行 0 + 字 0
        @Expect(lineCount.size, Int64(1))
        @Expect(wordCount.size, Int64(1))
        sync.update(2000) // 同行 + 字 1
        @Expect(lineCount.size, Int64(1))
        @Expect(wordCount.size, Int64(2))
        sync.update(5500) // 行 1 + 字 0
        @Expect(lineCount.size, Int64(2))
        @Expect(wordCount.size, Int64(3))
    }
}
