// 核心数据模型：逐字、行、元数据、解析结果。
// 设计方案第 5 节。
package lrc4cj.model

import std.collection.*
import std.sort.*
import lrc4cj.sync.locateIndex

// 逐字时间轴（增强 LRC 的一个词）。
// start 单位为毫秒；text 为该词文本（可能含尾随空格等展示字符）。
public struct LyricWord {
    public let start: Int64
    public let text: String

    public init(start: Int64, text: String) {
        this.start = start
        this.text = text
    }
}

// 一行歌词。
// start：行起始毫秒；text：整行文本；words：逐字序列，空数组表示非增强格式。
public struct LyricLine {
    public let start: Int64
    public let text: String
    public let words: ArrayList<LyricWord>

    public init(start: Int64, text: String, words: ArrayList<LyricWord>) {
        this.start = start
        this.text = text
        this.words = words
    }

    // 是否为增强（逐字）格式
    public func isEnhanced(): Bool {
        return !this.words.isEmpty()
    }
}

// 元数据。所有字段带默认值，可直接 LyricMeta() 构造后按需修改。
// extra 用于存放非标准标签（如 [re:xxx]、[ve:xxx] 或自定义标签）。
//
// 实现说明：设计方案示例为 struct，此处调整为 class。
// 理由：元数据是解析过程中逐行累积的可变对象，引用语义可使解析器
// 在扫描行首标签时直接修改 meta 字段，避免 struct 值语义在多层
// 函数调用间反复复制副本的繁琐与易错。设计风险表已授权"以官方
// API 手册为准"的实现调整。Lyrics.meta 为 let 引用，不可替换引用
// 但可修改其 var 字段，符合常规用法。
public class LyricMeta {
    public var title: String = ""
    public var artist: String = ""
    public var album: String = ""
    public var author: String = "" // [by:...]
    public var offset: Int64 = 0 // 毫秒，可为负
    public var length: Int64 = 0 // 毫秒
    public var extra: HashMap<String, String> = HashMap<String, String>()
}

// 解析结果。
// lines 在构造时按 start 升序稳定排序并缓存时间戳数组，
// 供 indexAt 二分查找使用（播放器热路径，每秒数十次查询）。
//
// fileName / fileNameOrder 用于文件名兜底元数据（ROADMAP 6.1）：
// 解析入口从路径捕获文件名，bestTitle()/bestArtist() 在调用时懒推断。
public class Lyrics {
    public let meta: LyricMeta
    public let lines: ArrayList<LyricLine>
    public let enhanced: Bool
    private let starts: Array<Int64> // 缓存时间戳供 indexAt 二分
    private let fileName: ?String // 原始文件路径（可选）
    private let fileNameOrder: FileNameOrder // 文件名切分顺序约定

    public init(meta: LyricMeta, lines: ArrayList<LyricLine>, fileName!: ?String = None,
        fileNameOrder!: FileNameOrder = FileNameOrder.TitleFirst) {
        // 按 start 升序稳定排序，保证同时间行的原始顺序稳定
        sort(lines, by: {a: LyricLine, b: LyricLine => a.start.compare(b.start)}, stable: true)
        this.meta = meta
        this.lines = lines
        // enhanced：任一行是增强格式
        var anyEnhanced = false
        for (line in lines) {
            if (line.isEnhanced()) {
                anyEnhanced = true
                break
            }
        }
        this.enhanced = anyEnhanced
        // 缓存 starts 数组供 indexAt 二分
        let startsList = ArrayList<Int64>(lines.size, {i => lines[i].start})
        this.starts = startsList.toArray()
        this.fileName = fileName
        this.fileNameOrder = fileNameOrder
    }

    // 最佳歌名：优先取 meta.title，回落文件名推断（ROADMAP 6.1.1）。
    // 两者都可能返回空串（无元数据且文件名无法切分时）。
    public func bestTitle(): String {
        if (!this.meta.title.isEmpty()) {
            return this.meta.title
        }
        match (this.fileName) {
            case Some(path) => return parseFileName(path, this.fileNameOrder).title
            case None => return ""
        }
    }

    // 最佳歌手：优先取 meta.artist，回落文件名推断（ROADMAP 6.1.1）。
    // 两者都可能返回空串。
    public func bestArtist(): String {
        if (!this.meta.artist.isEmpty()) {
            return this.meta.artist
        }
        match (this.fileName) {
            case Some(path) => return parseFileName(path, this.fileNameOrder).artist
            case None => return ""
        }
    }

    // 给定播放位置（毫秒），返回当前行索引（最后一个 start <= timeMs 的行）。
    // 无匹配（数组为空或 timeMs 早于首行）返回 None。
    // O(log n)。
    public func indexAt(timeMs: Int64): ?Int64 {
        return locateIndex(this.starts, timeMs)
    }

    // 对当前所有行平移 deltaMs 毫秒，返回新列表。
    // 不修改原 lines；负值截断为 0。words 做拷贝以避免引用共享。
    // 用途：用户在解析结果基础上做二次时间校准。
    public func applyOffset(deltaMs: Int64): ArrayList<LyricLine> {
        let result = ArrayList<LyricLine>()
        for (line in this.lines) {
            let newStart = line.start + deltaMs
            let clamped = if (newStart < 0) {
                Int64(0)
            } else {
                newStart
            }
            result.add(LyricLine(clamped, line.text, ArrayList<LyricWord>(line.words)))
        }
        return result
    }
}
