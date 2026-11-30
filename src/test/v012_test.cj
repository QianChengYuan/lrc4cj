// v0.12.0 新增能力测试：ASS / SMI / TTML 流式解析、ID3 SYLT 同步歌词。
package lrc4cj.test

import std.collection.*
import lrc4cj.core.*
import lrc4cj.model.*
import lrc4cj.id3.*

@Test
class StreamingAndSyltTests {
    @TestCase
    func assStreamEmitsDialogueLines(): Unit {
        let text = "[Script Info]\nTitle: 演示\n\n[Events]\nFormat: Layer, Start, End, Style, Text\n" +
            "Dialogue: 0,0:00:01.00,0:00:03.00,Default,第一行\n" +
            "Dialogue: 0,0:00:04.50,0:00:06.00,Default,第二行,带逗号\n"
        let lines = ArrayList<LyricLine>()
        let meta = parseAssStream(text, {line => lines.add(line)})
        @Expect(lines.size, 2)
        @Expect(lines[0].start, 1000)
        @Expect(lines[0].text, "第一行")
        @Expect(lines[0].end, 3000)
        @Expect(lines[1].start, 4500)
        @Expect(lines[1].text, "第二行,带逗号")
        @Expect(meta.title, "演示")
    }

    @TestCase
    func assStreamMatchesBatchParser(): Unit {
        let text = "[Events]\nFormat: Start, End, Text\nDialogue: 0:00:01.50,0:00:02.00,x\n"
        let batch = AssParser().parseText(text)
        let streamed = ArrayList<LyricLine>()
        parseAssStream(text, {line => streamed.add(line)})
        @Expect(streamed.size, batch.lines.size)
        @Expect(streamed[0].start, batch.lines[0].start)
        @Expect(streamed[0].end, batch.lines[0].end)
    }

    @TestCase
    func smiStreamEmitsSyncSegments(): Unit {
        let text = "<SAMI><HEAD><TITLE>标题</TITLE></HEAD><BODY>" +
            "<SYNC Start=0><P Class=SRoc>第一行</P>" +
            "<SYNC Start=2000><P Class=SRoc>第二行</P>" +
            "</BODY></SAMI>"
        let lines = ArrayList<LyricLine>()
        let meta = parseSmiStream(text, {line => lines.add(line)})
        @Expect(lines.size, 2)
        @Expect(lines[0].start, 0)
        @Expect(lines[0].text, "第一行")
        @Expect(lines[0].end, 2000)
        @Expect(lines[1].start, 2000)
        @Expect(lines[1].end, -1)
        @Expect(meta.title, "标题")
    }

    @TestCase
    func ttmlStreamEmitsParagraphs(): Unit {
        let text = "<tt><head><title>曲名</title></head><body>" +
            "<p begin=\"1.0\">a</p>" +
            "<p begin=\"2.5\" end=\"3.5\">b</p>" +
            "</body></tt>"
        let lines = ArrayList<LyricLine>()
        let meta = parseTtmlStream(text, {line => lines.add(line)})
        @Expect(lines.size, 2)
        @Expect(lines[0].start, 1000)
        @Expect(lines[0].end, -1)
        @Expect(lines[1].start, 2500)
        @Expect(lines[1].end, 3500)
        @Expect(meta.title, "曲名")
    }

    @TestCase
    func ttmlStreamKeepsWordTimings(): Unit {
        let text = "<tt><body><p begin=\"1.278\"><span begin=\"1.278\">I</span> " +
            "<span begin=\"1.5\">was</span></p></body></tt>"
        let lines = ArrayList<LyricLine>()
        parseTtmlStream(text, {line => lines.add(line)})
        @Expect(lines.size, 1)
        @Expect(lines[0].text, "I was")
        @Expect(lines[0].words.size, 2)
        @Expect(lines[0].words[0].start, 1278)
        @Expect(lines[0].isEnhanced(), true)
    }

    @TestCase
    func syltParsesTimedLines(): Unit {
        let entries = ArrayList<(String, Int64)>()
        entries.add(("第一行", 1000))
        entries.add(("第二行", 2500))
        let data = id3Tag(UInt8(3), buildSyltFrame(UInt8(3), UInt8(3), "desc", 1, entries))
        let sylt = parseId3SyltBytes(data)
        @Expect(sylt.isSome(), true)
        if (let Some(s) <- sylt) {
            @Expect(s.version, 3)
            @Expect(s.language, "eng")
            @Expect(s.description, "desc")
            @Expect(s.contentType, 1)
            @Expect(s.timestampFormat, 1)
            @Expect(s.lyrics.lines.size, 2)
            @Expect(s.lyrics.lines[0].start, 1000)
            @Expect(s.lyrics.lines[0].text, "第一行")
            @Expect(s.lyrics.lines[1].start, 2500)
            @Expect(s.lyrics.meta.title, "desc")
        }
    }

    @TestCase
    func syltAbsentReturnsNone(): Unit {
        let lyricFrame = lyricsFrame(UInt8(3), UInt8(3), "eng".toArray(), [UInt8(100), UInt8(0)], "[00:01.00]x".toArray())
        let data = id3Tag(UInt8(3), lyricFrame)
        @Expect(parseId3SyltBytes(data).isNone(), true)
    }

    @TestCase
    func syltEmptyFrameReturnsNone(): Unit {
        let entries = ArrayList<(String, Int64)>()
        let data = id3Tag(UInt8(3), buildSyltFrame(UInt8(3), UInt8(3), "only desc", 1, entries))
        @Expect(parseId3SyltBytes(data).isNone(), true)
    }

    @TestCase
    func syltMpegFrameTimestampsStayZero(): Unit {
        let entries = ArrayList<(String, Int64)>()
        entries.add(("a", 100))
        entries.add(("b", 200))
        let data = id3Tag(UInt8(3), buildSyltFrame(UInt8(3), UInt8(3), "", 2, entries))
        let sylt = parseId3SyltBytes(data)
        @Expect(sylt.isSome(), true)
        if (let Some(s) <- sylt) {
            @Expect(s.timestampFormat, 2)
            @Expect(s.lyrics.lines.size, 2)
            @Expect(s.lyrics.lines[0].start, 0)
            @Expect(s.lyrics.lines[1].text, "b")
        }
    }
}

// 构造 SYLT（v2.3/v2.4）或 SLT（v2.2）帧。encoding 固定 UTF-8(3)，语言固定 "eng"。
func buildSyltFrame(version: UInt8, encoding: UInt8, description: String, timestampFormat: UInt8,
    entries: ArrayList<(String, Int64)>): Array<UInt8> {
    let body = ArrayList<UInt8>()
    body.add(encoding)
    appendBytes(body, "eng".toArray())
    body.add(timestampFormat)
    body.add(UInt8(1)) // contentType = lyrics
    appendBytes(body, description.toArray())
    body.add(UInt8(0))
    for ((text, ts) in entries) {
        appendBytes(body, text.toArray())
        body.add(UInt8(0))
        appendBytes(body, bigEndianBytes(ts, 4))
    }

    let frame = ArrayList<UInt8>()
    if (version == UInt8(2)) {
        appendBytes(frame, "SLT".toArray())
        appendBytes(frame, bigEndianBytes(body.size, 3))
    } else {
        appendBytes(frame, "SYLT".toArray())
        appendBytes(frame, bigEndianBytes(body.size, 4))
        frame.add(UInt8(0))
        frame.add(UInt8(0))
    }
    appendBytes(frame, body.toArray())
    return frame.toArray()
}
