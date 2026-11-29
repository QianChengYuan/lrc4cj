// 核心数据模型：逐字、行、元数据、解析结果。
// 设计方案第 5 节。
package lrc4cj.model

import std.collection.*
import std.sort.*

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
// start：行起始毫秒；end：行结束毫秒（-1 表示格式未提供/未知）；
// text：整行文本；words：逐字序列，空数组表示非增强格式。
public struct LyricLine {
    public let start: Int64
    public let text: String
    public let words: ArrayList<LyricWord>
    public let end: Int64

    public init(start: Int64, text: String, words: ArrayList<LyricWord>, end!: Int64 = -1) {
        this.start = start
        this.text = text
        this.words = words
        this.end = end
    }

    // 是否为增强（逐字）格式
    public func isEnhanced(): Bool {
        return !this.words.isEmpty()
    }

    // 行时长（毫秒）。end 未知或早于 start 时返回 None。
    public func durationMs(): ?Int64 {
        if (this.end > this.start) {
            return Some(this.end - this.start)
        }
        return None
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
// lines 在构造时复制一份并按 start 升序稳定排序，构造后不再修改内部顺序。
// indexAt 直接对 lines 二分查找，不再单独缓存时间戳数组——避免外部修改
// lines（add/remove/sort）后缓存与数据失配导致越界或错误结果。
// 注意：lines 仍是可变 ArrayList，外部修改会破坏"按 start 升序"的约定，
// indexAt 的结果将不再可靠；需要修改请通过 LyricsEditor 或新建 Lyrics。
//
// fileName / fileNameOrder 用于文件名兜底元数据（ROADMAP 6.1）：
// 解析入口从路径捕获文件名，bestTitle()/bestArtist() 在调用时懒推断。
public class Lyrics {
    public let meta: LyricMeta
    public let lines: ArrayList<LyricLine>
    public let enhanced: Bool
    private let fileName: ?String // 原始文件路径（可选）
    private let fileNameOrder: FileNameOrder // 文件名切分顺序约定

    public init(meta: LyricMeta, lines: ArrayList<LyricLine>, fileName!: ?String = None,
        fileNameOrder!: FileNameOrder = FileNameOrder.TitleFirst) {
        // 防御性拷贝：不修改调用方传入的列表（此前会原地排序调用方列表）。
        // 按 start 升序稳定排序，保证同时间行的原始顺序稳定。
        let sorted = ArrayList<LyricLine>(lines)
        sort(sorted, by: {a: LyricLine, b: LyricLine => a.start.compare(b.start)}, stable: true)
        this.meta = meta
        this.lines = sorted
        // enhanced：任一行是增强格式
        var anyEnhanced = false
        for (line in sorted) {
            if (line.isEnhanced()) {
                anyEnhanced = true
                break
            }
        }
        this.enhanced = anyEnhanced
        this.fileName = fileName
        this.fileNameOrder = fileNameOrder
    }

    // 解析入口捕获的原始文件路径（可能为 None）。
    public func sourceFileName(): ?String {
        return this.fileName
    }

    // 文件名兜底切分顺序约定。
    public func sourceFileNameOrder(): FileNameOrder {
        return this.fileNameOrder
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
    // O(log n)，直接对 lines 二分查找，不依赖额外缓存。
    public func indexAt(timeMs: Int64): ?Int64 {
        let n = this.lines.size
        if (n == 0 || this.lines[0].start > timeMs) {
            return None
        }
        var lo = 0
        var hi = n - 1
        while (lo < hi) {
            let mid = (lo + hi + 1) / 2
            if (this.lines[mid].start <= timeMs) {
                lo = mid
            } else {
                hi = mid - 1
            }
        }
        return Some(Int64(lo))
    }

    // 逐字定位：给定播放位置（毫秒），返回当前行索引和当前字索引。
    //
    // 行为约定：
    // - 先用 indexAt 定位当前行，无匹配则返回 None
    // - 非增强行（无 words）：wordIndex 为 0（整行高亮）
    // - 增强行：wordIndex 为该行 words 中最后一个 word.start <= timeMs 的索引
    //   （words 须按 start 升序，由解析器保证）
    // - 若 timeMs 早于首个 word.start，wordIndex 为 0（行已开始，高亮首字）
    //
    // 典型用法（卡拉OK 滚动）：
    //   match (lyrics.locateWord(timeMs)) {
    //     case Some(pos) =>
    //       let line = lyrics.lines[pos.lineIndex]
    //       if (line.isEnhanced()) {
    //         let word = line.words[pos.wordIndex]
    //         // 高亮 word.text
    //       }
    //     case None => () // 尚未到首行
    //   }
    public func locateWord(timeMs: Int64): ?WordPosition {
        match (this.indexAt(timeMs)) {
            case Some(lineIdx) =>
                let line = this.lines[lineIdx]
                if (!line.isEnhanced()) {
                    return Some(WordPosition(lineIdx, Int64(0)))
                }
                // 在 words 中线性查找最后一个 word.start <= timeMs
                // words 数量通常很少（一行十几个字），线性扫描足够快
                var wordIdx = Int64(0)
                for (i in 0..line.words.size) {
                    if (line.words[i].start <= timeMs) {
                        wordIdx = i
                    } else {
                        break
                    }
                }
                return Some(WordPosition(lineIdx, wordIdx))
            case None => return None
        }
    }

    // 便捷方法：返回当前正在高亮的字（增强 LRC）。
    // 非增强行或无匹配时返回 None。
    public func currentWord(timeMs: Int64): ?LyricWord {
        match (this.locateWord(timeMs)) {
            case Some(pos) =>
                let line = this.lines[pos.lineIndex]
                if (line.isEnhanced() && pos.wordIndex < line.words.size) {
                    return Some(line.words[pos.wordIndex])
                }
                return None
            case None => return None
        }
    }

    // 对当前所有行平移 deltaMs 毫秒，返回新列表。
    // 不修改原 lines；负值截断为 0。行时间与逐字时间同步平移。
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
            let newWords = ArrayList<LyricWord>()
            for (word in line.words) {
                let ws = word.start + deltaMs
                let wClamped = if (ws < 0) {
                    Int64(0)
                } else {
                    ws
                }
                newWords.add(LyricWord(wClamped, word.text))
            }
            let newEnd = if (line.end < 0) {
                Int64(-1)
            } else if (line.end + deltaMs < 0) {
                Int64(0)
            } else {
                line.end + deltaMs
            }
            result.add(LyricLine(clamped, line.text, newWords, end: newEnd))
        }
        return result
    }
}
// 逐字定位结果。
// lineIndex：当前行在 lyrics.lines 中的索引。
// wordIndex：当前字在该行 words 中的索引（非增强行为 0）。
public struct WordPosition {
    public let lineIndex: Int64
    public let wordIndex: Int64

    public init(lineIndex: Int64, wordIndex: Int64) {
        this.lineIndex = lineIndex
        this.wordIndex = wordIndex
    }
}
