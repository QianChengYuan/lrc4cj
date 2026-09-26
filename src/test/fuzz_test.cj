// 模糊测试与属性测试。
//
// 模糊测试：随机输入不崩溃。
// 属性测试：解析 → 序列化 → 再解析往返一致。
package lrc4cj.test

import std.collection.*
import std.random.*
import lrc4cj.core.*
import lrc4cj.model.*

@Test
class FuzzPropertyTests {
    // 随机数生成器
    private let rng = Random(UInt64(42)) // 固定种子，可复现

    // 模糊测试：随机字符串不崩溃
    @TestCase
    func fuzzRandomString() {
        for (_ in 0..50) {
            let s = randomString(20)
            // 不应抛异常
            try {
                let _ = LrcParser().parseText(s)
            } catch (e: Exception) {
                @Assert(false)
            }
        }
        @Assert(true)
    }

    // 模糊测试：随机 SRT 文本不崩溃
    @TestCase
    func fuzzRandomSrt() {
        for (_ in 0..30) {
            let s = randomString(30)
            try {
                let _ = SrtParser().parseText(s)
            } catch (e: Exception) {
                @Assert(false)
            }
        }
        @Assert(true)
    }

    // 模糊测试：空字符串
    @TestCase
    func fuzzEmpty() {
        let lyrics1 = LrcParser().parseText("")
        @Expect(lyrics1.lines.size, Int64(0))
        let lyrics2 = SrtParser().parseText("")
        @Expect(lyrics2.lines.size, Int64(0))
    }

    // 模糊测试：超长字符串
    @TestCase
    func fuzzLongString() {
        let sb = StringBuilder()
        for (i in 0..1000) {
            sb.append("[00:${i % 60}.00]第${i}行\n")
        }
        let lyrics = LrcParser().parseText(sb.toString())
        @Assert(lyrics.lines.size > 0)
    }

    // 属性测试：LRC 解析 → 序列化 → 再解析，行数和文本一致
    @TestCase
    func lrcRoundtrip() {
        let original = "[ti:测试]\n[ar:歌手]\n" + "[00:01.00]第一行\n" + "[00:03.50]第二行\n" + "[00:05.00]第三行\n"
        let lyrics1 = LrcParser().parseText(original)
        let serialized = serializeLrc(lyrics1)
        let lyrics2 = LrcParser().parseText(serialized)
        @Expect(lyrics2.lines.size, lyrics1.lines.size)
        for (i in 0..lyrics1.lines.size) {
            @Expect(lyrics2.lines[i].start, lyrics1.lines[i].start)
            @Expect(lyrics2.lines[i].text, lyrics1.lines[i].text)
        }
    }

    // 属性测试：SRT 解析 → 序列化 → 再解析，行数和时间一致
    @TestCase
    func srtRoundtrip() {
        let original = "1\n00:00:01,000 --> 00:00:02,000\n第一行\n\n" + "2\n00:00:03,500 --> 00:00:04,000\n第二行\n\n"
        let lyrics1 = SrtParser().parseText(original)
        let serialized = serializeSrt(lyrics1)
        let lyrics2 = SrtParser().parseText(serialized)
        @Expect(lyrics2.lines.size, lyrics1.lines.size)
        for (i in 0..lyrics1.lines.size) {
            @Expect(lyrics2.lines[i].start, lyrics1.lines[i].start)
            @Expect(lyrics2.lines[i].text, lyrics1.lines[i].text)
        }
    }

    // 属性测试：LRC → SRT → LRC 转换保持行数和时间
    @TestCase
    func lrcSrtConvertPreserves() {
        let original = "[00:01.00]第一行\n[00:03.50]第二行\n[00:05.00]第三行\n"
        let lrc1 = LrcParser().parseText(original)
        let srtText = lrcToSrt(lrc1)
        let srtLyrics = SrtParser().parseText(srtText)
        let lrcText = srtToLrc(srtLyrics)
        let lrc2 = LrcParser().parseText(lrcText)
        @Expect(lrc2.lines.size, lrc1.lines.size)
        for (i in 0..lrc1.lines.size) {
            @Expect(lrc2.lines[i].start, lrc1.lines[i].start)
        }
    }

    // 属性测试：indexAt 单调性
    @TestCase
    func indexAtMonotonic() {
        let lyrics = LrcParser().parseText("[00:01.00]A\n[00:03.00]B\n[00:05.00]C\n")
        var prevIdx = Int64(-1)
        for (t in 0..6000) {
            match (lyrics.indexAt(t)) {
                case Some(idx) =>
                    if (idx < prevIdx) {
                        @Assert(false)
                    }
                    prevIdx = idx
                case None => ()
            }
        }
        @Assert(true)
    }

    // 属性测试：locateWord 一致性（wordIndex 在合法范围）
    @TestCase
    func locateWordConsistency() {
        let text = "[00:01.00]<00:01.00>海风吹<00:02.00>过沙滩\n"
        let lyrics = LrcParser().parseText(text)
        for (t in 1000..3000) {
            match (lyrics.locateWord(t)) {
                case Some(pos) =>
                    if (pos.lineIndex < 0 || pos.lineIndex >= lyrics.lines.size) {
                        @Assert(false)
                    }
                    let line = lyrics.lines[pos.lineIndex]
                    if (line.isEnhanced() && pos.wordIndex >= line.words.size) {
                        @Assert(false)
                    }
                case None => ()
            }
        }
        @Assert(true)
    }

    // 属性测试：随机 LRC 生成 → 解析不崩溃 → 序列化 → 再解析一致
    @TestCase
    func randomLrcRoundtrip() {
        for (_ in 0..20) {
            let text = randomLrcText(5)
            try {
                let lyrics1 = LrcParser().parseText(text)
                let serialized = serializeLrc(lyrics1)
                let lyrics2 = LrcParser().parseText(serialized)
                @Expect(lyrics2.lines.size, lyrics1.lines.size)
            } catch (e: Exception) {
                @Assert(false)
            }
        }
        @Assert(true)
    }

    // 生成随机字符串（含 ASCII 和中文）
    private func randomString(len: Int64): String {
        let sb = StringBuilder()
        for (_ in 0..len) {
            let r = rng.nextInt64(100)
            if (r < 50) {
                // ASCII
                sb.append(String.fromUtf8([UInt8(rng.nextInt64(95) + 32)]))
            } else {
                // 中文
                sb.append("测试歌词")
            }
        }
        return sb.toString()
    }

    // 生成随机 LRC 文本
    private func randomLrcText(lineCount: Int64): String {
        let sb = StringBuilder()
        for (i in 0..lineCount) {
            let min = i * 2
            let sec = rng.nextInt64(60)
            let frac = rng.nextInt64(100)
            sb.append("[00:${min}:${sec}.${frac}]第${i}行歌词\n")
        }
        return sb.toString()
    }
}
