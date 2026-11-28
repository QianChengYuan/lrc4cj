// 插件化注册表（v0.9.0 新增）。
//
// 目的：把「格式 → 解析器 / 序列化器 / 扩展名」的硬编码 match 分派改为可注册、可覆盖的注册表，
// 让外部解析器/序列化器无需修改库源码即可接入（例如新增格式、替换内置实现）。
// 内置实现在构造时自动注册，因此默认行为与直接调用各 Parser / serializeXxx 完全一致。
//
// 线程安全：所有读写由 Mutex 保护；`register` 同名覆盖，`parserFor` / `serializerFor` 返回当前快照。
package lrc4cj.plugin

import std.collection.*
import std.fs.*
import std.sync.*
import std.unicode.*
import lrc4cj.core.*
import lrc4cj.model.*

// 顶层包装：避开 ParserRegistry.detectFormat 方法名与包级同名函数冲突。
func detectBytesFormat(bytes: Array<UInt8>): LyricFormat {
    return detectFormat(bytes)
}

// 解析器注册项（class 为引用类型，便于按格式原地替换）。
class ParserEntry {
    public var format: LyricFormat
    public var parser: DocumentParser<Lyrics>

    public init(format: LyricFormat, parser: DocumentParser<Lyrics>) {
        this.format = format
        this.parser = parser
    }
}

// 解析器注册表。
public class ParserRegistry {
    private let mtx = Mutex()
    private let entries = ArrayList<ParserEntry>()
    private let extensionFormats = ArrayList<(String, LyricFormat)>()

    public init() {
        register(LyricFormat.Lrc, LrcParser())
        register(LyricFormat.Srt, SrtParser())
        register(LyricFormat.WebVtt, WebVttParser())
        register(LyricFormat.Ass, AssParser())
        register(LyricFormat.Smi, SmiParser())
        register(LyricFormat.Ttml, TtmlParser())
        registerExtension("lrc", LyricFormat.Lrc)
        registerExtension("srt", LyricFormat.Srt)
        registerExtension("vtt", LyricFormat.WebVtt)
        registerExtension("ass", LyricFormat.Ass)
        registerExtension("ssa", LyricFormat.Ass)
        registerExtension("smi", LyricFormat.Smi)
        registerExtension("ttml", LyricFormat.Ttml)
        registerExtension("dfxp", LyricFormat.Ttml)
    }

    // 注册或覆盖某格式的解析器。
    public func register(format: LyricFormat, parser: DocumentParser<Lyrics>): Unit {
        mtx.lock()
        try {
            var replaced = false
            for (e in entries) {
                if (e.format == format) {
                    e.parser = parser
                    replaced = true
                    break
                }
            }
            if (!replaced) {
                entries.add(ParserEntry(format, parser))
            }
        } finally {
            mtx.unlock()
        }
    }

    // 注册扩展名到格式的映射（大小写不敏感，传入时可带前导点）。
    public func registerExtension(ext: String, format: LyricFormat): Unit {
        let key = normalizeExtension(ext)
        if (key.isEmpty()) {
            return
        }
        mtx.lock()
        try {
            var replaced = false
            for (i in 0..extensionFormats.size) {
                if (extensionFormats[i][0] == key) {
                    extensionFormats[i] = (key, format)
                    replaced = true
                    break
                }
            }
            if (!replaced) {
                extensionFormats.add((key, format))
            }
        } finally {
            mtx.unlock()
        }
    }

    // 取某格式当前注册的解析器；未注册返回 None。
    public func parserFor(format: LyricFormat): ?DocumentParser<Lyrics> {
        mtx.lock()
        try {
            for (e in entries) {
                if (e.format == format) {
                    return Some(e.parser)
                }
            }
            return None
        } finally {
            mtx.unlock()
        }
    }

    // 按扩展名取格式；未注册返回 None。
    public func formatForExtension(ext: String): ?LyricFormat {
        let key = normalizeExtension(ext)
        mtx.lock()
        try {
            for (entry in extensionFormats) {
                if (entry[0] == key) {
                    return Some(entry[1])
                }
            }
            return None
        } finally {
            mtx.unlock()
        }
    }

    // 按文件内容探测格式，优先注册表；探测失败时按文件名扩展名兜底。
    public func detectFormat(path: String): LyricFormat {
        let bytes = try {
            File.readFrom(Path(path))
        } catch (_: Exception) {
            return LyricFormat.Unknown
        }
        let detected = detectBytesFormat(bytes)
        if (detected != LyricFormat.Unknown) {
            return detected
        }
        return match (formatForExtension(Path(path).extensionName)) {
            case Some(f) => f
            case None => LyricFormat.Unknown
        }
    }

    // 用注册表解析文件。
    public func parse(path: String): Lyrics {
        let format = detectFormat(path)
        match (parserFor(format)) {
            case Some(parser) => return parser.parse(path)
            case None => throw LrcException(
                ParseError.UnsupportedFormat("没有为格式 ${format} 注册解析器", NoPosition))
        }
    }

}

// 序列化器注册表。序列化函数接受 Lyrics 返回字符串，编码由调用方另行处理。
public class SerializerRegistry {
    private let mtx = Mutex()
    private let entries = ArrayList<(LyricFormat, (Lyrics) -> String)>()

    public init() {
        register(LyricFormat.Lrc, { lyrics => serializeLrc(lyrics) })
        register(LyricFormat.Srt, { lyrics => serializeSrt(lyrics) })
        register(LyricFormat.WebVtt, { lyrics => serializeWebVtt(lyrics) })
    }

    // 注册或覆盖某格式的序列化器。
    public func register(format: LyricFormat, serializer: (Lyrics) -> String): Unit {
        mtx.lock()
        try {
            var replaced = false
            for (i in 0..entries.size) {
                if (entries[i][0] == format) {
                    entries[i] = (format, serializer)
                    replaced = true
                    break
                }
            }
            if (!replaced) {
                entries.add((format, serializer))
            }
        } finally {
            mtx.unlock()
        }
    }

    // 取某格式当前注册的序列化器；未注册返回 None。
    public func serializerFor(format: LyricFormat): ?(Lyrics) -> String {
        mtx.lock()
        try {
            for (entry in entries) {
                if (entry[0] == format) {
                    return Some(entry[1])
                }
            }
            return None
        } finally {
            mtx.unlock()
        }
    }

    // 按注册表序列化；未注册的格式抛 UnsupportedFormat。
    public func serialize(lyrics: Lyrics, format: LyricFormat): String {
        match (serializerFor(format)) {
            case Some(serializer) => return serializer(lyrics)
            case None => throw LrcException(
                ParseError.UnsupportedFormat("没有为格式 ${format} 注册序列化器", NoPosition))
        }
    }
}

func normalizeExtension(ext: String): String {
    var key = ext.trimAscii().toLower()
    if (key.size > 0 && key[0] == UInt8(0x2E)) {
        key = key[1..key.size]
    }
    return key
}
