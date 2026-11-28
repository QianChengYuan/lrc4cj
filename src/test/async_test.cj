// 异步解析 API 单元测试（v0.9.0 新增）。
//
// 覆盖：单文件异步解析、文本异步解析（含 Unknown 报错）、批量并行与顺序保持。
// 测试文件写入当前目录并在结束时删除，不依赖 testcase 数据。
package lrc4cj.test

import std.fs.*
import std.collection.*
import lrc4cj.core.*
import lrc4cj.model.*
import lrc4cj.async.*

func asyncExpectEq<T>(actual: T, expected: T, label: String): Unit where T <: Equatable<T> & ToString {
    if (actual != expected) {
        throw IllegalArgumentException("断言失败 ${label}: 实际 ${actual}，期望 ${expected}")
    }
}

func writeTempLyrics(name: String, content: String): Path {
    let path = Path(name)
    File.writeTo(path, content.toArray())
    return path
}

@Test
class AsyncParserTests {
    @TestCase
    func parseFileAsync() {
        let path = writeTempLyrics("async_test_lrc.lrc", "[00:01.00]异步第一行\n[00:02.50]异步第二行")
        try {
            let lyrics = parseAsync(path.toString()).get()
            asyncExpectEq(lyrics.lines.size, 2, "lines.size")
            asyncExpectEq(lyrics.lines[0].start, 1000, "lines[0].start")
            asyncExpectEq(lyrics.lines[0].text, "异步第一行", "lines[0].text")
        } finally {
            remove(path)
        }
    }

    @TestCase
    func parseTextAsyncFormats() {
        let lrc = parseTextAsync("[00:03.00]文本异步", LyricFormat.Lrc).get()
        asyncExpectEq(lrc.lines[0].start, 3000, "lrc.start")

        let srt = parseTextAsync("1\n00:00:04,000 --> 00:00:05,000\n字幕异步", LyricFormat.Srt).get()
        asyncExpectEq(srt.lines[0].start, 4000, "srt.start")
    }

    @TestCase
    func parseTextAsyncUnknownThrows() {
        var caught = false
        try {
            let future = parseTextAsync("任意文本", LyricFormat.Unknown)
            let _ = future.get()
        } catch (e: LrcException) {
            caught = true
            asyncExpectEq(e.error.message().contains("不能传 Unknown"), true, "message")
        }
        asyncExpectEq(caught, true, "throws")
    }

    @TestCase
    func batchKeepsOrder() {
        let first = writeTempLyrics("async_test_first.lrc", "[00:01.00]第一首")
        let second = writeTempLyrics("async_test_second.srt", "1\n00:00:02,000 --> 00:00:03,000\n第二首")
        try {
            let futures = parseBatchAsync([first.toString(), second.toString()])
            asyncExpectEq(futures.size, 2, "futures.size")
            let results = waitAll(futures)
            asyncExpectEq(results.size, 2, "results.size")
            asyncExpectEq(results[0].lines[0].text, "第一首", "results[0]")
            asyncExpectEq(results[1].lines[0].text, "第二首", "results[1]")
            asyncExpectEq(results[1].lines[0].start, 2000, "results[1].start")
        } finally {
            remove(first)
            remove(second)
        }
    }
}
