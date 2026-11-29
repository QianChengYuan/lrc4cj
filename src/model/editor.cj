// 歌词编辑 API：提供增删改行、合并、拆分、偏移、缩放、排序、去重等操作。
// ROADMAP 3.2 P1：歌词编辑 API。
//
// 设计模式：Builder 变体 —— 从 Lyrics 构造，链式编辑，build() 返回新 Lyrics。
// 编辑过程中操作内部可变副本，不修改原 Lyrics 的 lines（原对象保持不可变）。
package lrc4cj.model

import std.collection.*
import std.sort.*

// 歌词编辑器：链式编辑 API，最终 build() 返回新的 Lyrics。
//
// 用法：
//   let edited = LyricsEditor(lyrics)
//       .removeLineAt(0)      // 删除第一行
//       .offset(500)           // 全体 +500ms
//       .deduplicate()         // 去重
//       .build()
//
// 说明：构造时深拷贝 meta（含 extra）并继承原 Lyrics 的 fileName/fileNameOrder，
// 编辑过程不会修改原对象。
public class LyricsEditor {
    private var meta: LyricMeta
    private let lines: ArrayList<LyricLine>
    private var fileName: ?String
    private var fileNameOrder: FileNameOrder

    // 从 Lyrics 构造编辑器，深拷贝 meta 与 lines，不修改原对象。
    public init(lyrics: Lyrics) {
        let copied = LyricMeta()
        copied.title = lyrics.meta.title
        copied.artist = lyrics.meta.artist
        copied.album = lyrics.meta.album
        copied.author = lyrics.meta.author
        copied.offset = lyrics.meta.offset
        copied.length = lyrics.meta.length
        for ((k, v) in lyrics.meta.extra) {
            copied.extra[k] = v
        }
        this.meta = copied
        this.lines = ArrayList<LyricLine>(lyrics.lines)
        this.fileName = lyrics.sourceFileName()
        this.fileNameOrder = lyrics.sourceFileNameOrder()
    }

    // ── 增删改行 ──

    // 在末尾添加一行。
    public func addLine(start: Int64, text: String): LyricsEditor {
        lines.add(LyricLine(start, text, ArrayList<LyricWord>()))
        return this
    }

    // 在指定位置插入一行。
    public func insertLine(index: Int64, start: Int64, text: String): LyricsEditor {
        if (index >= 0 && index <= lines.size) {
            lines.add(LyricLine(start, text, ArrayList<LyricWord>()), at: index)
        }
        return this
    }

    // 删除指定索引的行。
    public func removeLineAt(index: Int64): LyricsEditor {
        if (index >= 0 && index < lines.size) {
            lines.remove(at: index)
        }
        return this
    }

    // 删除所有文本为空的行。
    public func removeEmptyLines(): LyricsEditor {
        var i = lines.size - 1
        while (i >= 0) {
            if (lines[i].text.trimAscii().isEmpty()) {
                lines.remove(at: i)
            }
            i -= 1
        }
        return this
    }

    // 修改指定行的文本。
    // 文本变化后原有逐字时间无法可靠对应，words 被清空（该行退化为整行时间轴）。
    public func updateLineText(index: Int64, text: String): LyricsEditor {
        if (index >= 0 && index < lines.size) {
            let old = lines[index]
            let words = if (text == old.text) {
                old.words
            } else {
                ArrayList<LyricWord>()
            }
            lines[index] = LyricLine(old.start, text, words, end: old.end)
        }
        return this
    }

    // 修改指定行的起始时间。逐字时间按相同差值平移，保持行内相对时序。
    public func updateLineStart(index: Int64, start: Int64): LyricsEditor {
        if (index >= 0 && index < lines.size) {
            let old = lines[index]
            let delta = start - old.start
            let newWords = ArrayList<LyricWord>()
            for (word in old.words) {
                let ws = word.start + delta
                let clamped = if (ws < 0) {
                    Int64(0)
                } else {
                    ws
                }
                newWords.add(LyricWord(clamped, word.text))
            }
            let newEnd = if (old.end < 0) { Int64(-1) } else { let e = old.end + delta; if (e < 0) { Int64(0) } else { e } }
            lines[index] = LyricLine(start, old.text, newWords, end: newEnd)
        }
        return this
    }

    // ── 合并 ──

    // 合并相邻两行（index 和 index+1），文本拼接，时间取第一行。
    // 逐字序列按行顺序拼接，保持 words 与合并后文本一致。
    public func mergeLines(index: Int64): LyricsEditor {
        if (index >= 0 && index + 1 < lines.size) {
            let first = lines[index]
            let second = lines[index + 1]
            let mergedWords = ArrayList<LyricWord>(first.words)
            for (word in second.words) {
                mergedWords.add(word)
            }
            let mergedEnd = if (second.end > 0) { second.end } else { first.end }
            lines[index] = LyricLine(first.start, first.text + second.text, mergedWords, end: mergedEnd)
            lines.remove(at: index + 1)
        }
        return this
    }

    // ── 拆分 ──

    // 在指定行的文本位置拆分为两行，第二行时间与原行相同。
    // 拆分后左右两行均清空 words（逐字时间无法按字符位置可靠切分），
    // 避免 words 与 text 失配导致序列化丢文本。
    public func splitLine(index: Int64, pos: Int64): LyricsEditor {
        if (index >= 0 && index < lines.size) {
            let line = lines[index]
            let text = line.text
            // pos 为字符位置（Rune 计数），需转为字节索引
            let runes = text.toRuneArray()
            if (pos > 0 && pos < runes.size) {
                let leftRunes = ArrayList<Rune>()
                let rightRunes = ArrayList<Rune>()
                var i = 0
                while (i < pos) {
                    leftRunes.add(runes[i])
                    i += 1
                }
                while (i < runes.size) {
                    rightRunes.add(runes[i])
                    i += 1
                }
                let leftText = String(leftRunes.toArray())
                let rightText = String(rightRunes.toArray())
                lines[index] = LyricLine(line.start, leftText, ArrayList<LyricWord>(), end: line.end)
                lines.add(LyricLine(line.start, rightText, ArrayList<LyricWord>(), end: line.end), at: index + 1)
            }
        }
        return this
    }

    // ── 偏移 ──

    // 所有行平移 deltaMs 毫秒，负值截断为 0。行时间与逐字时间同步平移。
    public func offset(deltaMs: Int64): LyricsEditor {
        var i = 0
        while (i < lines.size) {
            let line = lines[i]
            let newStart = line.start + deltaMs
            let clamped = if (newStart < 0) {
                Int64(0)
            } else {
                newStart
            }
            let newEnd = if (line.end < 0) { Int64(-1) } else { let e = line.end + deltaMs; if (e < 0) { Int64(0) } else { e } }
            lines[i] = LyricLine(clamped, line.text, shiftWords(line.words, deltaMs), end: newEnd)
            i += 1
        }
        return this
    }

    // 逐字时间整体平移并按 0 截断。
    private func shiftWords(words: ArrayList<LyricWord>, deltaMs: Int64): ArrayList<LyricWord> {
        let result = ArrayList<LyricWord>()
        for (word in words) {
            let ws = word.start + deltaMs
            let clamped = if (ws < 0) {
                Int64(0)
            } else {
                ws
            }
            result.add(LyricWord(clamped, word.text))
        }
        return result
    }

    // ── 缩放 ──

    // 时间缩放：所有行 start = start * numerator / denominator（整数运算，截断）。
    // scaleTime(1, 2) 时间减半（对应播放速度 ×2）；scaleTime(2, 1) 时间加倍（播放速度 ×0.5）。
    // 逐字时间按相同比例缩放。
    public func scaleTime(numerator: Int64, denominator: Int64): LyricsEditor {
        if (denominator == 0) {
            return this
        }
        var i = 0
        while (i < lines.size) {
            let line = lines[i]
            let newStart = line.start * numerator / denominator
            let clamped = if (newStart < 0) {
                Int64(0)
            } else {
                newStart
            }
            let newWords = ArrayList<LyricWord>()
            for (word in line.words) {
                let ws = word.start * numerator / denominator
                let wClamped = if (ws < 0) {
                    Int64(0)
                } else {
                    ws
                }
                newWords.add(LyricWord(wClamped, word.text))
            }
            let newEnd = if (line.end < 0) { Int64(-1) } else { line.end * numerator / denominator }
            lines[i] = LyricLine(clamped, line.text, newWords, end: newEnd)
            i += 1
        }
        return this
    }

    // ── 排序 ──

    // 按 start 升序稳定排序。
    public func sortByTime(): LyricsEditor {
        sort(lines, by: {a: LyricLine, b: LyricLine => a.start.compare(b.start)}, stable: true)
        return this
    }

    // ── 去重 ──

    // 去除完全相同的行（相同 start 且相同 text）。保留首次出现的行。
    public func deduplicate(): LyricsEditor {
        let seen = HashSet<String>()
        var i = 0
        while (i < lines.size) {
            let line = lines[i]
            let key = "${line.start}|${line.text}"
            if (seen.contains(key)) {
                lines.remove(at: i)
            } else {
                seen.add(key)
                i += 1
            }
        }
        return this
    }

    // ── 元数据 ──

    // 设置元数据字段。
    public func setTitle(title: String): LyricsEditor {
        meta.title = title
        return this
    }

    public func setArtist(artist: String): LyricsEditor {
        meta.artist = artist
        return this
    }

    public func setAlbum(album: String): LyricsEditor {
        meta.album = album
        return this
    }

    // ── 构建 ──

    // 构建新的 Lyrics 对象。
    public func build(): Lyrics {
        return Lyrics(meta, lines, fileName: fileName, fileNameOrder: fileNameOrder)
    }
}
