// LyricsBuilder：链式 API 从零构造 Lyrics。
// ROADMAP 3.3 P1：Builder 模式。
//
// 与 LyricsEditor 的区别：
// - Builder 从零开始构造（无初始 Lyrics）
// - Editor 从现有 Lyrics 编辑（有初始状态）
//
// 用法：
//   let lyrics = LyricsBuilder()
//       .title("海底").artist("凤凰传奇")
//       .line(12460, "海风吹过沙滩")
//       .line(16280, "浪花拍打海岸")
//       .build()
package lrc4cj.model

import std.collection.*

public class LyricsBuilder {
    private let meta: LyricMeta
    private let lines: ArrayList<LyricLine>

    public init() {
        this.meta = LyricMeta()
        this.lines = ArrayList<LyricLine>()
    }

    // ── 元数据 ──

    public func title(value: String): LyricsBuilder {
        meta.title = value
        return this
    }

    public func artist(value: String): LyricsBuilder {
        meta.artist = value
        return this
    }

    public func album(value: String): LyricsBuilder {
        meta.album = value
        return this
    }

    public func author(value: String): LyricsBuilder {
        meta.author = value
        return this
    }

    public func offset(value: Int64): LyricsBuilder {
        meta.offset = value
        return this
    }

    public func length(value: Int64): LyricsBuilder {
        meta.length = value
        return this
    }

    // ── 添加行 ──

    // 添加一行普通歌词。
    public func line(start: Int64, text: String): LyricsBuilder {
        lines.add(LyricLine(start, text, ArrayList<LyricWord>()))
        return this
    }

    // 添加一行增强（逐字）歌词。
    public func enhancedLine(start: Int64, words: ArrayList<LyricWord>): LyricsBuilder {
        let textSb = StringBuilder()
        for (w in words) {
            textSb.append(w.text)
        }
        lines.add(LyricLine(start, textSb.toString(), ArrayList<LyricWord>(words)))
        return this
    }

    // 添加一行增强歌词，从 (start, text) 对列表构造。
    public func enhancedLineFromPairs(start: Int64, pairs: Array<(Int64, String)>): LyricsBuilder {
        let words = ArrayList<LyricWord>()
        let textSb = StringBuilder()
        for ((ws, wt) in pairs) {
            words.add(LyricWord(ws, wt))
            textSb.append(wt)
        }
        lines.add(LyricLine(start, textSb.toString(), words))
        return this
    }

    // ── 构建 ──

    public func build(): Lyrics {
        return Lyrics(meta, lines)
    }
}
