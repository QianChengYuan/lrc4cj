// JSON / CSV 导出器单元测试。
package lrc4cj.test

import std.collection.*
import lrc4cj.core.*
import lrc4cj.model.*

@Test
class ExporterTests {

    // 构造测试数据
    func makeLyrics(): Lyrics {
        return LyricsBuilder()
            .title("海底")
            .artist("凤凰传奇")
            .line(12460, "海风吹过沙滩")
            .line(16280, "浪花拍打海岸")
            .build()
    }

    // JSON 导出基本结构
    @TestCase
    func exportJsonBasic() {
        let json = exportJson(makeLyrics())
        @Expect(json.startsWith("{"), true)
        @Expect(json.contains("\"meta\""), true)
        @Expect(json.contains("\"title\": \"海底\""), true)
        @Expect(json.contains("\"artist\": \"凤凰传奇\""), true)
        @Expect(json.contains("\"lines\""), true)
        @Expect(json.contains("\"start\": 12460"), true)
        @Expect(json.contains("\"text\": \"海风吹过沙滩\""), true)
    }

    // JSON 导出空行
    @TestCase
    func exportJsonEmpty() {
        let lyrics = Lyrics(LyricMeta(), ArrayList<LyricLine>())
        let json = exportJson(lyrics)
        @Expect(json.contains("\"lines\": []"), true)
    }

    // JSON 转义特殊字符
    @TestCase
    func exportJsonEscape() {
        let lyrics = LyricsBuilder().line(0, "含\"引号\"和\\反斜杠").build()
        let json = exportJson(lyrics)
        @Expect(json.contains("\\\"引号\\\""), true)
        @Expect(json.contains("\\\\反斜杠"), true)
    }

    // CSV 导出基本结构
    @TestCase
    func exportCsvBasic() {
        let csv = exportCsv(makeLyrics())
        @Expect(csv.startsWith("index,start_ms,start_time,text\n"), true)
        @Expect(csv.contains("0,12460,00:12.46,海风吹过沙滩"), true)
        @Expect(csv.contains("1,16280,00:16.28,浪花拍打海岸"), true)
    }

    // CSV 转义含逗号的文本
    @TestCase
    func exportCsvEscapeComma() {
        let lyrics = LyricsBuilder().line(0, "含,逗号").build()
        let csv = exportCsv(lyrics)
        @Expect(csv.contains("\"含,逗号\""), true)
    }

    // 纯文本导出
    @TestCase
    func exportPlainTextBasic() {
        let text = exportPlainText(makeLyrics())
        @Expect(text == "海风吹过沙滩\n浪花拍打海岸", true)
    }
}
