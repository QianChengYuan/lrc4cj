// 插件化注册表单元测试（v0.9.0 新增）。
//
// 覆盖：内置注册项齐全、按格式覆盖、扩展名映射（含大小写与 . 前缀）、
// 序列化器注册与覆盖、未注册格式报错，以及 LyricFormat.ToString。
package lrc4cj.test

import std.collection.*
import lrc4cj.core.*
import lrc4cj.model.*
import lrc4cj.plugin.*

func pluginExpectEq<T>(actual: T, expected: T, label: String): Unit where T <: Equatable<T> & ToString {
    if (actual != expected) {
        throw IllegalArgumentException("断言失败 ${label}: 实际 ${actual}，期望 ${expected}")
    }
}

// 可注入的自定义解析器：parse 不读盘，直接返回带标记的歌词。
class TagParser <: DocumentParser<Lyrics> {
    private let tag: String
    public init(tag: String) {
        this.tag = tag
    }
    public func parse(path: String): Lyrics {
        if (path.isEmpty()) {
            throw IllegalArgumentException("parse 路径不能为空")
        }
        let lines = ArrayList<LyricLine>()
        lines.add(LyricLine(999, tag, ArrayList<LyricWord>()))
        return Lyrics(LyricMeta(), lines)
    }
    public func detect(content: Array<UInt8>): Bool {
        return content.size >= 0
    }
}

func sampleLyrics(): Lyrics {
    let lines = ArrayList<LyricLine>()
    lines.add(LyricLine(1000, "第一行", ArrayList<LyricWord>()))
    return Lyrics(LyricMeta(), lines)
}

@Test
class PluginRegistryTests {
    @TestCase
    func builtinParsersRegistered() {
        let registry = ParserRegistry()
        pluginExpectEq(registry.parserFor(LyricFormat.Lrc).isSome(), true, "lrc")
        pluginExpectEq(registry.parserFor(LyricFormat.Srt).isSome(), true, "srt")
        pluginExpectEq(registry.parserFor(LyricFormat.WebVtt).isSome(), true, "vtt")
        pluginExpectEq(registry.parserFor(LyricFormat.Ass).isSome(), true, "ass")
        pluginExpectEq(registry.parserFor(LyricFormat.Smi).isSome(), true, "smi")
        pluginExpectEq(registry.parserFor(LyricFormat.Ttml).isSome(), true, "ttml")
    }

    @TestCase
    func registerOverridesParser() {
        let registry = ParserRegistry()
        registry.register(LyricFormat.Lrc, TagParser("自定义解析器"))
        let parser = registry.parserFor(LyricFormat.Lrc).getOrThrow()
        pluginExpectEq(parser.parse("ignored.lrc").lines[0].text, "自定义解析器", "override")
    }

    @TestCase
    func extensionMapping() {
        let registry = ParserRegistry()
        pluginExpectEq(registry.formatForExtension("LRC").getOrThrow().toString(), "LRC", ".LRC")
        pluginExpectEq(registry.formatForExtension(".ssa").getOrThrow().toString(), "ASS/SSA", ".ssa")
        pluginExpectEq(registry.formatForExtension("dfxp").getOrThrow().toString(), "TTML/DFXP", "dfxp")
        pluginExpectEq(registry.formatForExtension("xyz").isNone(), true, "unknown")
    }

    @TestCase
    func registerExtensionOverrides() {
        let registry = ParserRegistry()
        registry.registerExtension(".foo", LyricFormat.Ttml)
        pluginExpectEq(registry.formatForExtension("FOO").getOrThrow().toString(), "TTML/DFXP", "foo")
        registry.registerExtension("foo", LyricFormat.Smi)
        pluginExpectEq(registry.formatForExtension(".foo").getOrThrow().toString(), "SMI/SAMI", "foo override")
    }

    @TestCase
    func builtinSerializersRegistered() {
        let registry = SerializerRegistry()
        pluginExpectEq(registry.serializerFor(LyricFormat.Lrc).isSome(), true, "lrc")
        pluginExpectEq(registry.serializerFor(LyricFormat.Srt).isSome(), true, "srt")
        pluginExpectEq(registry.serializerFor(LyricFormat.WebVtt).isSome(), true, "vtt")
        pluginExpectEq(registry.serializerFor(LyricFormat.Ass).isNone(), true, "ass")
    }

    @TestCase
    func customSerializer() {
        let registry = SerializerRegistry()
        registry.register(LyricFormat.Smi, { lyrics => "自定义序列化" })
        pluginExpectEq(registry.serialize(sampleLyrics(), LyricFormat.Smi), "自定义序列化", "custom")
    }

    @TestCase
    func overrideSerializer() {
        let registry = SerializerRegistry()
        registry.register(LyricFormat.Lrc, { lyrics => "[99:99.99]覆盖" })
        pluginExpectEq(registry.serialize(sampleLyrics(), LyricFormat.Lrc), "[99:99.99]覆盖", "override")
    }

    @TestCase
    func unsupportedSerializerThrows() {
        let registry = SerializerRegistry()
        var caught = false
        try {
            let _ = registry.serialize(sampleLyrics(), LyricFormat.Ttml)
        } catch (e: LrcException) {
            caught = true
            pluginExpectEq(e.error.message().contains("没有为格式"), true, "message")
        }
        pluginExpectEq(caught, true, "throws")
    }

    @TestCase
    func formatToString() {
        pluginExpectEq(LyricFormat.Lrc.toString(), "LRC", "lrc")
        pluginExpectEq(LyricFormat.WebVtt.toString(), "WebVTT", "vtt")
        pluginExpectEq(LyricFormat.Unknown.toString(), "Unknown", "unknown")
    }
}
