// ASS/SSA 字幕解析器单元测试。
package lrc4cj.test

import lrc4cj.core.*
import lrc4cj.model.*

@Test
class AssParserTests {
    // 基本 ASS 文本
    private func basicAss(): String {
        return "[Script Info]\nTitle: 测试字幕\nScriptType: v4.00+\n\n" +
            "[V4+ Styles]\nFormat: Name, Fontname, Fontsize\nStyle: Default,Arial,20\n\n" + "[Events]\n" +
            "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n" +
            "Dialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,海风吹过沙滩\n" +
            "Dialogue: 0,0:00:03.00,0:00:04.00,Default,,0,0,0,,浪花拍打海岸\n" +
            "Dialogue: 0,0:01:05.50,0:01:06.00,Default,,0,0,0,,第三行\n"
    }

    // 基本解析
    @TestCase
    func parseBasic() {
        let lyrics = AssParser().parseText(basicAss())
        @Expect(lyrics.lines.size, Int64(3))
        @Expect(lyrics.lines[0].start, Int64(1000))
        @Expect(lyrics.lines[0].text, "海风吹过沙滩")
        @Expect(lyrics.lines[1].start, Int64(3000))
        @Expect(lyrics.lines[1].text, "浪花拍打海岸")
        @Expect(lyrics.lines[2].start, Int64(65500)) // 1:05.50 = 65000 + 500 = 65500
        @Expect(lyrics.lines[2].text, "第三行")
    }

    // Script Info Title 提取
    @TestCase
    func parseTitle() {
        let lyrics = AssParser().parseText(basicAss())
        @Expect(lyrics.meta.title, "测试字幕")
    }

    // 样式标签保留
    @TestCase
    func parseStyleTags() {
        let text = "[Events]\n" + "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n" +
            "Dialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,{\\b1}粗体{\\b0}正常\n"
        let lyrics = AssParser().parseText(text)
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].text, "{\\b1}粗体{\\b0}正常")
    }

    // Comment 行跳过
    @TestCase
    func parseSkipComment() {
        let text = "[Events]\n" + "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n" +
            "Comment: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,这是注释\n" +
            "Dialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,正文\n"
        let lyrics = AssParser().parseText(text)
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].text, "正文")
    }

    // 空文本
    @TestCase
    func parseEmpty() {
        let lyrics = AssParser().parseText("")
        @Expect(lyrics.lines.size, Int64(0))
    }

    // Text 字段含逗号（不分割）
    @TestCase
    func parseTextWithComma() {
        let text = "[Events]\n" + "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n" +
            "Dialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,你好,世界\n"
        let lyrics = AssParser().parseText(text)
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].text, "你好,世界")
    }

    // 无 [Events] 区段
    @TestCase
    func parseNoEvents() {
        let text = "[Script Info]\nTitle: 无事件\n"
        let lyrics = AssParser().parseText(text)
        @Expect(lyrics.lines.size, Int64(0))
        @Expect(lyrics.meta.title, "无事件")
    }

    // 时间解析：含小时
    @TestCase
    func parseTimeWithHour() {
        let text = "[Events]\n" + "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n" +
            "Dialogue: 0,1:23:45.67,1:23:46.00,Default,,0,0,0,,测试\n"
        let lyrics = AssParser().parseText(text)
        @Expect(lyrics.lines.size, Int64(1))
        // 1:23:45.67 = 3600000 + 1380000 + 45000 + 670 = 5025670
        @Expect(lyrics.lines[0].start, Int64(5025670))
    }

    // 格式探测
    @TestCase
    func detectFormatAss() {
        let bytes = basicAss().toArray()
        @Expect(detectFormat(bytes), LyricFormat.Ass)
    }

    // SSA 格式（旧版）
    @TestCase
    func parseSsaFormat() {
        let text = "[Script Info]\nScriptType: v4.00\n\n" + "[Events]\n" +
            "Format: Marked, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n" +
            "Dialogue: Marked=0,0:00:01.00,0:00:02.00,Default,,0,0,0,,SSA字幕\n"
        let lyrics = AssParser().parseText(text)
        @Expect(lyrics.lines.size, Int64(1))
        @Expect(lyrics.lines[0].start, Int64(1000))
        @Expect(lyrics.lines[0].text, "SSA字幕")
    }
}
