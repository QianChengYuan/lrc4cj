// 歌词编辑 API 单元测试。
package lrc4cj.test

import std.collection.*
import lrc4cj.core.*
import lrc4cj.model.*

@Test
class EditorTests {

    // 构造测试数据
    func makeLyrics(): Lyrics {
        return LyricsBuilder().title("测试").line(1000, "第一行").line(2000, "第二行").line(3000, "第三行").build()
    }

    // 删除行
    @TestCase
    func removeLineAt() {
        let edited = LyricsEditor(makeLyrics()).removeLineAt(1).build()
        @Expect(edited.lines.size, Int64(2))
        @Expect(edited.lines[0].text, "第一行")
        @Expect(edited.lines[1].text, "第三行")
    }

    // 添加行
    @TestCase
    func addLine() {
        let edited = LyricsEditor(makeLyrics()).addLine(4000, "第四行").build()
        @Expect(edited.lines.size, Int64(4))
        @Expect(edited.lines[3].text, "第四行")
    }

    // 插入行
    @TestCase
    func insertLine() {
        let edited = LyricsEditor(makeLyrics()).insertLine(1, 1500, "插入行").build()
        @Expect(edited.lines.size, Int64(4))
        @Expect(edited.lines[1].text, "插入行")
        @Expect(edited.lines[1].start, 1500)
    }

    // 修改行文本
    @TestCase
    func updateLineText() {
        let edited = LyricsEditor(makeLyrics()).updateLineText(0, "修改后").build()
        @Expect(edited.lines[0].text, "修改后")
    }

    // 合并相邻行
    @TestCase
    func mergeLines() {
        let edited = LyricsEditor(makeLyrics()).mergeLines(0).build()
        @Expect(edited.lines.size, Int64(2))
        @Expect(edited.lines[0].text, "第一行第二行")
        @Expect(edited.lines[0].start, 1000)
    }

    // 偏移
    @TestCase
    func offset() {
        let edited = LyricsEditor(makeLyrics()).offset(500).build()
        @Expect(edited.lines[0].start, 1500)
        @Expect(edited.lines[1].start, 2500)
    }

    // 偏移负值截断
    @TestCase
    func offsetNegativeClamp() {
        let edited = LyricsEditor(makeLyrics()).offset(-1500).build()
        @Expect(edited.lines[0].start, 0)
        @Expect(edited.lines[1].start, 500)
    }

    // 时间缩放
    @TestCase
    func scaleTime() {
        let edited = LyricsEditor(makeLyrics()).scaleTime(2, 1).build()
        @Expect(edited.lines[0].start, 2000)
        @Expect(edited.lines[1].start, 4000)
    }

    // 去重
    @TestCase
    func deduplicate() {
        let lyrics = LyricsBuilder().line(1000, "相同").line(1000, "相同").line(2000, "不同").build()
        let edited = LyricsEditor(lyrics).deduplicate().build()
        @Expect(edited.lines.size, Int64(2))
    }

    // 删除空行
    @TestCase
    func removeEmptyLines() {
        let lyrics = LyricsBuilder().line(1000, "有内容").line(2000, "").line(3000, "   ").build()
        let edited = LyricsEditor(lyrics).removeEmptyLines().build()
        @Expect(edited.lines.size, Int64(1))
    }

    // 链式调用
    @TestCase
    func chainedOperations() {
        let edited = LyricsEditor(makeLyrics()).removeLineAt(2).offset(100).addLine(9900, "新增").build()
        @Expect(edited.lines.size, Int64(3))
        @Expect(edited.lines[0].start, 1100)
        @Expect(edited.lines[2].text, "新增")
    }
}
