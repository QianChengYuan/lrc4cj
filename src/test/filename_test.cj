// 文件名兜底元数据单元测试。
// 对应 v0.2.0 P0-3 parseFileName + bestTitle/bestArtist。
package lrc4cj.test

import lrc4cj.model.*
import lrc4cj.core.*

@Test
class FileNameGuessTests {

    // 基本切分：歌名在前，歌手在后（标准 " - " 分隔符）
    @TestCase
    func parseBasicTitleFirst() {
        let guess = parseFileName("海底（Live） - 凤凰传奇.lrc", FileNameOrder.TitleFirst)
        @Expect(guess.title, "海底（Live）")
        @Expect(guess.artist, "凤凰传奇")
    }

    // ArtistFirst：歌手在前，歌名在后
    @TestCase
    func parseArtistFirst() {
        let guess = parseFileName("凤凰传奇 - 海底（Live）.lrc", FileNameOrder.ArtistFirst)
        @Expect(guess.title, "海底（Live）")
        @Expect(guess.artist, "凤凰传奇")
    }

    // NoSplit：不切分，整体作为 title
    @TestCase
    func parseNoSplit() {
        let guess = parseFileName("海底 - 凤凰传奇.lrc", FileNameOrder.NoSplit)
        @Expect(guess.title, "海底 - 凤凰传奇")
        @Expect(guess.artist, "")
    }

    // 多分隔符（≥2 次）不切分
    @TestCase
    func parseMultipleSeparatorsNoSplit() {
        let guess = parseFileName("A - B - C.lrc", FileNameOrder.TitleFirst)
        @Expect(guess.title, "A - B - C")
        @Expect(guess.artist, "")
    }

    // 无分隔符：整体作为 title
    @TestCase
    func parseNoSeparator() {
        let guess = parseFileName("海底.lrc", FileNameOrder.TitleFirst)
        @Expect(guess.title, "海底")
        @Expect(guess.artist, "")
    }

    // en dash（U+2013）分隔符
    @TestCase
    func parseEnDash() {
        let guess = parseFileName("海底\u{2013}凤凰传奇.lrc", FileNameOrder.TitleFirst)
        @Expect(guess.title, "海底")
        @Expect(guess.artist, "凤凰传奇")
    }

    // em dash（U+2014）分隔符
    @TestCase
    func parseEmDash() {
        let guess = parseFileName("海底\u{2014}凤凰传奇.lrc", FileNameOrder.TitleFirst)
        @Expect(guess.title, "海底")
        @Expect(guess.artist, "凤凰传奇")
    }

    // 全角连字符（U+FF0D）分隔符
    @TestCase
    func parseFullWidthDash() {
        let guess = parseFileName("海底\u{FF0D}凤凰传奇.lrc", FileNameOrder.TitleFirst)
        @Expect(guess.title, "海底")
        @Expect(guess.artist, "凤凰传奇")
    }

    // 带目录路径（Unix 风格）
    @TestCase
    func parseWithDirPath() {
        let guess = parseFileName("music/海底 - 凤凰传奇.lrc", FileNameOrder.TitleFirst)
        @Expect(guess.title, "海底")
        @Expect(guess.artist, "凤凰传奇")
    }

    // 带目录路径（Windows 风格）
    @TestCase
    func parseWithWindowsPath() {
        let guess = parseFileName("music\\海底 - 凤凰传奇.lrc", FileNameOrder.TitleFirst)
        @Expect(guess.title, "海底")
        @Expect(guess.artist, "凤凰传奇")
    }

    // SRT 扩展名剥离
    @TestCase
    func parseSrtExtension() {
        let guess = parseFileName("字幕 - 作者.srt", FileNameOrder.TitleFirst)
        @Expect(guess.title, "字幕")
        @Expect(guess.artist, "作者")
    }

    // 无扩展名
    @TestCase
    func parseNoExtension() {
        let guess = parseFileName("海底 - 凤凰传奇", FileNameOrder.TitleFirst)
        @Expect(guess.title, "海底")
        @Expect(guess.artist, "凤凰传奇")
    }

    // 空路径
    @TestCase
    func parseEmptyPath() {
        let guess = parseFileName("", FileNameOrder.TitleFirst)
        @Expect(guess.title, "")
        @Expect(guess.artist, "")
    }

    // ── 音轨序号前缀剥离（v0.3.0 新增） ──

    // 01 - 海底.mp3 → 剥离 "01 - " → title=海底
    @TestCase
    func stripTrackDash() {
        let guess = parseFileName("01 - 海底.mp3", FileNameOrder.TitleFirst)
        @Expect(guess.title, "海底")
        @Expect(guess.artist, "")
    }

    // 02.月亮之上.mp3 → 剥离 "02." → title=月亮之上
    @TestCase
    func stripTrackDot() {
        let guess = parseFileName("02.月亮之上.mp3", FileNameOrder.TitleFirst)
        @Expect(guess.title, "月亮之上")
        @Expect(guess.artist, "")
    }

    // 03 荷塘月色.mp3 → 剥离 "03 " → title=荷塘月色
    @TestCase
    func stripTrackSpace() {
        let guess = parseFileName("03 荷塘月色.mp3", FileNameOrder.TitleFirst)
        @Expect(guess.title, "荷塘月色")
        @Expect(guess.artist, "")
    }

    // [04] 自由飞翔.mp3 → 剥离 "[04] " → title=自由飞翔
    @TestCase
    func stripTrackBracket() {
        let guess = parseFileName("[04] 自由飞翔.mp3", FileNameOrder.TitleFirst)
        @Expect(guess.title, "自由飞翔")
        @Expect(guess.artist, "")
    }

    // 01 - 海底 - 凤凰传奇.mp3 → 剥离 "01 - " → 切分 " - " → title=海底, artist=凤凰传奇
    @TestCase
    func stripThenSplitArtist() {
        let guess = parseFileName("01 - 海底 - 凤凰传奇.mp3", FileNameOrder.TitleFirst)
        @Expect(guess.title, "海底")
        @Expect(guess.artist, "凤凰传奇")
    }

    // 7 Years.mp3 → 1 位数字，不剥 → title=7 Years
    @TestCase
    func noStripSingleDigit() {
        let guess = parseFileName("7 Years.mp3", FileNameOrder.TitleFirst)
        @Expect(guess.title, "7 Years")
    }

    // 1984.mp3 → 4 位数字，不剥 → title=1984
    @TestCase
    func noStripFourDigit() {
        let guess = parseFileName("1984.mp3", FileNameOrder.TitleFirst)
        @Expect(guess.title, "1984")
    }

    // stripTrackNumber: false → 不剥 → 切分 " - " → title=01, artist=海底
    @TestCase
    func stripDisabled() {
        let guess = parseFileName("01 - 海底.mp3", FileNameOrder.TitleFirst, stripTrackNumber: false)
        @Expect(guess.title, "01")
        @Expect(guess.artist, "海底")
    }

    // 01 - .mp3 → 剥离后剩余为空 → 不剥（条件 4）
    @TestCase
    func stripThenEmpty() {
        let guess = parseFileName("01 - .mp3", FileNameOrder.TitleFirst)
        // 不剥，baseName = "01 - "，切分后 title=01, artist=""
        @Expect(guess.title, "01")
        @Expect(guess.artist, "")
    }

    // 01海底.mp3 → 数字后无强分隔符 → 不剥（条件 3）
    @TestCase
    func stripNoSeparator() {
        let guess = parseFileName("01海底.mp3", FileNameOrder.TitleFirst)
        @Expect(guess.title, "01海底")
    }
}

@Test
class BestTitleArtistTests {

    // bestTitle 优先取 meta.title
    @TestCase
    func bestTitlePrefersMeta() {
        let p = LrcParser()
        let lyrics = p.parseText("[ti:元数据歌名]\n[00:01.00]行\n", fileName: Some("文件名歌 - 歌手.lrc"))
        @Expect(lyrics.bestTitle(), "元数据歌名")
    }

    // bestTitle 回落文件名推断
    @TestCase
    func bestTitleFallbackToFileName() {
        let p = LrcParser()
        let lyrics = p.parseText("[00:01.00]行\n", fileName: Some("海底 - 凤凰传奇.lrc"))
        @Expect(lyrics.bestTitle(), "海底")
    }

    // bestArtist 优先取 meta.artist
    @TestCase
    func bestArtistPrefersMeta() {
        let p = LrcParser()
        let lyrics = p.parseText("[ar:元数据歌手]\n[00:01.00]行\n", fileName: Some("歌 - 手.lrc"))
        @Expect(lyrics.bestArtist(), "元数据歌手")
    }

    // bestArtist 回落文件名推断
    @TestCase
    func bestArtistFallbackToFileName() {
        let p = LrcParser()
        let lyrics = p.parseText("[00:01.00]行\n", fileName: Some("海底 - 凤凰传奇.lrc"))
        @Expect(lyrics.bestArtist(), "凤凰传奇")
    }

    // 无文件名无元数据 → 空串
    @TestCase
    func bestTitleEmptyWhenNoSource() {
        let p = LrcParser()
        let lyrics = p.parseText("[00:01.00]行\n")
        @Expect(lyrics.bestTitle(), "")
        @Expect(lyrics.bestArtist(), "")
    }

    // 通过 parse(path) 解析后 bestTitle 正确（使用真实样本文件）
    @TestCase
    func bestTitleAfterParseFile() {
        if (!fixtureExists("01-basic-utf8.lrc")) {
            return
        }
        let p = LrcParser()
        let lyrics = p.parse(fixturePath("01-basic-utf8.lrc"))
        // 01-basic-utf8.lrc 有 [ti:] 标签则 bestTitle 取元数据
        // 无标签则取文件名推断 "01-basic-utf8"
        let title = lyrics.bestTitle()
        @Expect(title.size > Int64(0), true) // 非空
    }
}
