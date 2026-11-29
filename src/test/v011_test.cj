// v0.11.0 新增能力测试：parse(path, strict!) 与编码置信度 analyzeEncoding。
package lrc4cj.test

import std.unittest.*
import std.unittest.testmacro.*
import std.fs.*
import std.collection.*
import lrc4cj.core.*
import lrc4cj.encoding.*
import lrc4cj.model.*

@Test
class V011Tests {
    // ── parse(path, strict!) ──

    @TestCase
    func parseFileStrictRejectsBadLrc() {
        let path = Path("v011_bad.lrc")
        File.writeTo(path, "no timestamp\n[00:01.00]ok".toArray())
        var thrown = false
        try {
            LrcParser().parse(path.toString(), strict: true)
        } catch (e: LrcException) {
            thrown = true
        } finally {
            remove(path)
        }
        @Expect(thrown, true)
    }

    @TestCase
    func parseFileStrictSrtRejectsBadBlock() {
        let path = Path("v011_bad.srt")
        File.writeTo(path, "1\nno timeline".toArray())
        var thrown = false
        try {
            SrtParser().parse(path.toString(), strict: true)
        } catch (e: LrcException) {
            thrown = true
        } finally {
            remove(path)
        }
        @Expect(thrown, true)
    }

    @TestCase
    func parseFileLenientStillSkips() {
        let path = Path("v011_lenient.srt")
        File.writeTo(path, "1\nno timeline\n\n2\n00:00:01,000 --> 00:00:02,000\nok".toArray())
        try {
            let lyrics = SrtParser().parse(path.toString())
            @Expect(lyrics.lines.size, 1)
            @Expect(lyrics.lines[0].text, "ok")
            @Expect(lyrics.lines[0].end, 2000)
        } finally {
            remove(path)
        }
    }

    // ── 编码置信度 ──

    @TestCase
    func analyzeEncodingBomIsCertain() {
        let body = encodeText("[00:01.00]编码", charsetName: "utf-16le")
        let bytes = ArrayList<UInt8>()
        bytes.add(0xFF)
        bytes.add(0xFE)
        for (b in body) {
            bytes.add(b)
        }
        let guess = analyzeEncoding(bytes.toArray())
        @Expect(guess.encoding, DetectedEncoding.Utf16Le)
        @Expect(guess.confidence, 1.0)
        @Expect(guess.candidates.size, 1)
    }

    @TestCase
    func analyzeEncodingUtf8Confidence() {
        let guess = analyzeEncoding("hello 世界".toArray())
        @Expect(guess.encoding, DetectedEncoding.Utf8)
        @Expect(guess.confidence > 0.9, true)
    }

    @TestCase
    func analyzeEncodingGbkHasCandidates() {
        let guess = analyzeEncoding(encodeText("中文歌词测试", charsetName: "gbk"))
        @Expect(guess.encoding, DetectedEncoding.Gb18030)
        @Expect(guess.confidence > 0.2, true)
        @Expect(guess.confidence < 1.0, true)
        @Expect(guess.candidates.size >= 2, true)
    }

    @TestCase
    func analyzeEncodingEmpty() {
        let guess = analyzeEncoding(Array<UInt8>())
        @Expect(guess.encoding, DetectedEncoding.Utf8)
        @Expect(guess.confidence, 1.0)
    }
}
