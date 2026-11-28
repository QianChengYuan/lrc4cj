// 评审修复回归测试（v0.9.x）。
//
// 覆盖评审确认的缺陷：
// 1. LRC [offset] 二次应用（parse→serialize→parse 时间漂移）；
// 2. 增强行序列化丢失 <time> 之前的普通前缀；
// 3. Lyrics 外部修改 lines 后 indexAt 使用陈旧缓存 / 越界崩溃；
// 4. WebVTT 头与首条 cue 同块时吞字幕（含流式）；
// 5. 解析器未启用自动编码检测（UTF-16 文件）；
// 6. LyricsEditor 共享 meta / 丢失 fileName 兜底；
// 7. Builder offset 与解析器语义不一致；
// 8. 同步器跨行漏发 word 回调；
// 9. detectFormat 不支持无小数 LRC、extra 输出顺序不稳定、filename 误截断等。
package lrc4cj.test

import std.collection.*
import std.fs.*
import lrc4cj.core.*
import lrc4cj.encoding.encodeText
import lrc4cj.model.*

@Test
class RegressionTests {

    // ── 1. offset 往返 ──

    @TestCase
    func lrcOffsetRoundTrip() {
        let src = "[offset:500]\n[00:01.00]a"
        let parsed = LrcParser().parseText(src)
        @Expect(parsed.lines[0].start, 1500)
        let out = serializeLrc(parsed)
        // 序列化写回原始时间并保留 offset 标签
        @Expect(out.contains("[offset:500]"), true)
        @Expect(out.contains("[00:01.00]a"), true)
        let reparsed = LrcParser().parseText(out)
        @Expect(reparsed.lines[0].start, 1500)
    }

    @TestCase
    func lrcOffsetEnhancedRoundTrip() {
        let src = "[offset:500]\n[00:01.00]<00:01.50>hi"
        let parsed = LrcParser().parseText(src)
        @Expect(parsed.lines[0].start, 1500)
        @Expect(parsed.lines[0].words[0].start, 2000)
        let out = serializeLrc(parsed)
        @Expect(out.contains("[00:01.00]<00:01.50>hi"), true)
        let reparsed = LrcParser().parseText(out)
        @Expect(reparsed.lines[0].start, 1500)
        @Expect(reparsed.lines[0].words[0].start, 2000)
    }

    // ── 2. 增强行前缀 ──

    @TestCase
    func enhancedPrefixRoundTrip() {
        let parsed = LrcParser().parseText("[00:01.00]Hello <00:01.50>world")
        @Expect(parsed.lines[0].text, "Hello world")
        let out = serializeLrc(parsed)
        @Expect(out.contains("Hello <00:01.50>world"), true)
        let reparsed = LrcParser().parseText(out)
        @Expect(reparsed.lines[0].text, "Hello world")
        @Expect(reparsed.lines[0].words.size, 1)
    }

    // ── 3. lines 可变与 indexAt ──

    @TestCase
    func indexAtAfterLinesCleared() {
        let lyrics = LrcParser().parseText("[00:01.00]a")
        lyrics.lines.clear()
        let idx = match (lyrics.indexAt(1000)) {
            case Some(i) => i
            case None => Int64(-1)
        }
        @Expect(idx, Int64(-1))
        let pos = match (lyrics.locateWord(1000)) {
            case Some(p) => p.lineIndex
            case None => Int64(-1)
        }
        @Expect(pos, Int64(-1))
    }

    @TestCase
    func constructorDoesNotSortCallerList() {
        let input = ArrayList<LyricLine>()
        input.add(LyricLine(2000, "b", ArrayList<LyricWord>()))
        input.add(LyricLine(1000, "a", ArrayList<LyricWord>()))
        let lyrics = Lyrics(LyricMeta(), input)
        // 内部已排序，调用方列表保持原顺序
        @Expect(lyrics.lines[0].start, 1000)
        @Expect(input[0].start, 2000)
    }

    // ── 4. WebVTT 头与首 cue 同块 ──

    @TestCase
    func vttHeaderWithoutBlankLine() {
        let text = "WEBVTT\n00:00:01.000 --> 00:00:02.000\nhello"
        let lyrics = WebVttParser().parseText(text)
        @Expect(lyrics.lines.size, 1)
        @Expect(lyrics.lines[0].text, "hello")
    }

    @TestCase
    func vttStreamHeaderWithoutBlankLine() {
        let collected = ArrayList<LyricLine>()
        parseWebVttStream("WEBVTT\n00:00:01.000 --> 00:00:02.000\nhello", {
            line: LyricLine => collected.add(line)
        })
        @Expect(collected.size, 1)
        @Expect(collected[0].text, "hello")
    }

    // ── 5. 自动编码检测 ──

    @TestCase
    func parseUtf16FileAutoDetect() {
        let body = encodeText("[00:01.00]编码", charsetName: "utf-16le")
        let bytes = ArrayList<UInt8>()
        bytes.add(0xFF)
        bytes.add(0xFE)
        for (b in body) {
            bytes.add(b)
        }
        let path = Path("regression_utf16.lrc")
        File.writeTo(path, bytes.toArray())
        try {
            let lyrics = LrcParser().parse(path.toString())
            @Expect(lyrics.lines.size, 1)
            @Expect(lyrics.lines[0].text, "编码")
            @Expect(lyrics.lines[0].start, 1000)
        } finally {
            remove(path)
        }
    }

    // ── 6. Editor 不污染原对象且继承文件名 ──

    @TestCase
    func editorDoesNotMutateOriginal() {
        let original = LrcParser().parseText("[00:01.00]a",
            fileName: Some("D:/music/海底 - 凤凰传奇.lrc"))
        let edited = LyricsEditor(original).setTitle("新名").build()
        @Expect(original.meta.title, "")
        @Expect(edited.meta.title, "新名")
        @Expect(edited.bestArtist(), "凤凰传奇")
    }

    @TestCase
    func editorScaleTimeScalesWords() {
        let lyrics = LrcParser().parseText("[00:02.00]<00:02.00>a<00:03.00>b")
        let edited = LyricsEditor(lyrics).scaleTime(1, 2).build()
        @Expect(edited.lines[0].start, 1000)
        @Expect(edited.lines[0].words[0].start, 1000)
        @Expect(edited.lines[0].words[1].start, 1500)
    }

    @TestCase
    func editorUpdateTextClearsWords() {
        let lyrics = LrcParser().parseText("[00:01.00]<00:01.00>a")
        let edited = LyricsEditor(lyrics).updateLineText(0, "新文本").build()
        @Expect(edited.lines[0].words.size, 0)
        @Expect(edited.lines[0].text, "新文本")
    }

    @TestCase
    func editorMergeKeepsWords() {
        let lyrics = LrcParser().parseText("[00:01.00]<00:01.00>a\n[00:02.00]<00:02.00>b")
        let edited = LyricsEditor(lyrics).mergeLines(0).build()
        @Expect(edited.lines.size, 1)
        @Expect(edited.lines[0].text, "ab")
        @Expect(edited.lines[0].words.size, 2)
        @Expect(edited.lines[0].words[1].start, 2000)
    }

    // ── 7. Builder offset ──

    @TestCase
    func builderOffsetAppliesToLines() {
        let built = LyricsBuilder().offset(500).line(1000, "a").build()
        @Expect(built.lines[0].start, 1500)
        let out = serializeLrc(built)
        @Expect(out.contains("[offset:500]"), true)
        @Expect(out.contains("[00:01.00]a"), true)
        let reparsed = LrcParser().parseText(out)
        @Expect(reparsed.lines[0].start, 1500)
    }

    // ── 8. 同步器跨行 word 回调 ──

    @TestCase
    func synchronizerWordOnNewLine() {
        let lyrics = LrcParser().parseText(
            "[00:01.00]<00:01.00>a<00:01.50>b\n[00:02.00]<00:02.00>c<00:02.50>d")
        let events = ArrayList<String>()
        let sync = LyricsSynchronizer(lyrics)
            .onLineChange({i: Int64, _: LyricLine => events.add("L${i}")})
            .onWordChange({i: Int64, w: LyricWord => events.add("W${i}:${w.text}")})
        sync.update(1000)
        sync.update(2000)
        @Expect(events.size, 4)
        @Expect(events[2], "L1")
        @Expect(events[3], "W1:c")
    }

    // ── 9. 其余修订 ──

    @TestCase
    func detectLrcWithoutFraction() {
        @Expect(detectFormat("[00:10]一句歌词".toArray()), LyricFormat.Lrc)
    }

    @TestCase
    func exportJsonIncludesExtraAndWords() {
        let lyrics = LyricsBuilder().line(0, "a").build()
        lyrics.meta.extra["re"] = "x"
        lyrics.meta.extra["aa"] = "y"
        let json = exportJson(lyrics)
        @Expect(json.contains("\"extra\""), true)
        @Expect(json.contains("\"aa\": \"y\""), true)
        // key 排序：aa 在 re 之前
        let aaPos = json.indexOf("\"aa\"") ?? 0
        let rePos = json.indexOf("\"re\"") ?? 0
        @Expect(aaPos < rePos, true)
        @Expect(json.contains("\"words\": []"), true)
    }

    @TestCase
    func filenameKeepsDottedTitle() {
        @Expect(parseFileName("Mr. Blue Sky", FileNameOrder.TitleFirst).title, "Mr. Blue Sky")
        @Expect(parseFileName("a.lrc", FileNameOrder.TitleFirst).title, "a")
        @Expect(parseFileName("song.LRC", FileNameOrder.TitleFirst).title, "song")
    }
}
