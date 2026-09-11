// 编码解码单元测试：UTF-8 BOM / GBK 回落 / GBK 文件解析 / 格式探测。
// 对应 v0.2.0 P0-1 charset4cj 集成。
package lrc4cj.test

import std.collection.*
import lrc4cj.encoding.*
import lrc4cj.core.*
import lrc4cj.model.*

@Test
class EncodingTests {

    // decodeGbk 直接解码 GBK 字节流，验证中文内容正确还原
    @TestCase
    func decodeGbkDirect() {
        let bytes = readFixtureBytes("06-chinese-gbk.lrc")
        let text = decodeGbk(bytes)
        @Expect(text.contains("明月几时有"), true)
        @Expect(text.contains("水调歌头"), true)
        @Expect(text.contains("苏轼"), true)
    }

    // decodeText 带 fallbackGbk=true 回落解码 GBK 字节流
    @TestCase
    func decodeTextWithGbkFallback() {
        let bytes = readFixtureBytes("06-chinese-gbk.lrc")
        let text = decodeText(bytes, fallbackGbk: true)
        @Expect(text.contains("明月几时有"), true)
        @Expect(text.contains("千里共婵娟"), true)
    }

    // decodeText 默认 fallbackGbk=false，对 GBK 字节应抛 LrcException
    @TestCase
    func decodeTextWithoutFallbackThrows() {
        let bytes = readFixtureBytes("06-chinese-gbk.lrc")
        var caught = false
        try {
            let _ = decodeText(bytes)
        } catch (_: LrcException) {
            caught = true
        }
        @Expect(caught, true)
    }

    // LrcParser.parse 直接解析 GBK 文件，元数据与歌词行正确
    @TestCase
    func parseGbkFile() {
        if (!fixtureExists("06-chinese-gbk.lrc")) {
            return // 样本不存在时跳过
        }
        let p = LrcParser()
        let lyrics = p.parse(fixturePath("06-chinese-gbk.lrc"))
        @Expect(lyrics.meta.title, "水调歌头")
        @Expect(lyrics.meta.artist, "苏轼")
        @Expect(lyrics.meta.album, "东坡乐府")
        @Expect(lyrics.lines.size > Int64(0), true)
        @Expect(lyrics.lines[0].text, "明月几时有")
        @Expect(lyrics.lines[0].start, 0)
    }

    // detectFormat 对 GBK 文件也能正确识别为 LRC 格式
    @TestCase
    func detectGbkFile() {
        let bytes = readFixtureBytes("06-chinese-gbk.lrc")
        let fmt = detectFormat(bytes)
        @Expect(fmt, LyricFormat.Lrc)
    }

    // UTF-8 BOM 文件解析：剥离 BOM 后内容正确
    @TestCase
    func parseUtf8BomFile() {
        if (!fixtureExists("07-bom-crlf.lrc")) {
            return
        }
        let p = LrcParser()
        let lyrics = p.parse(fixturePath("07-bom-crlf.lrc"))
        @Expect(lyrics.lines.size > Int64(0), true)
    }

    // UTF-8 BOM 字节流 decodeText 正确剥离 BOM
    @TestCase
    func decodeTextUtf8Bom() {
        // 构造带 BOM 的 UTF-8 字节: EF BB BF + "测试"
        let bom = [UInt8(0xEF), UInt8(0xBB), UInt8(0xBF)]
        let content = "测试".toArray()
        let data = ArrayList<UInt8>(bom)
        for (b in content) {
            data.add(b)
        }
        let text = decodeText(data.toArray())
        @Expect(text, "测试")
    }

    // 空字节流解码为空字符串
    @TestCase
    func decodeTextEmpty() {
        let text = decodeText([])
        @Expect(text, "")
    }

    // UTF-16LE BOM 抛 EncodingError
    @TestCase
    func decodeTextUtf16LeThrows() {
        let data = [UInt8(0xFF), UInt8(0xFE), UInt8(0x41), UInt8(0x00)]
        var caught = false
        try {
            let _ = decodeText(data)
        } catch (e: LrcException) {
            caught = true
        }
        @Expect(caught, true)
    }

    // UTF-16BE BOM 抛 EncodingError
    @TestCase
    func decodeTextUtf16BeThrows() {
        let data = [UInt8(0xFE), UInt8(0xFF), UInt8(0x00), UInt8(0x41)]
        var caught = false
        try {
            let _ = decodeText(data)
        } catch (e: LrcException) {
            caught = true
        }
        @Expect(caught, true)
    }
}
