// 播放器歌词同步器：封装"检测行/字变化并触发回调"的常用逻辑。
//
// 播放器每帧调用 update(timeMs)，同步器检测当前行/字是否变化，
// 仅在变化时触发回调，避免播放器重复处理同一行。
//
// 典型用法：
//   let sync = LyricsSynchronizer(lyrics)
//       .onLineChange({ idx, line => println("行 ${idx}: ${line.text}") })
//       .onWordChange({ lineIdx, word => println("字: ${word.text}") })
//   // 播放循环中：
//   sync.update(currentTimeMs)
package lrc4cj.model

// 播放器歌词同步器。
// 持有 Lyrics 引用与上次行/字索引，update() 时检测变化并触发回调。
public class LyricsSynchronizer {
    private let lyrics: Lyrics
    private var lastLineIdx: Int64 = Int64(-1) // -1 表示未初始化
    private var lastWordIdx: Int64 = Int64(-1)
    private var onLineChangeCb: Option<(Int64, LyricLine) -> Unit> = None
    private var onWordChangeCb: Option<(Int64, LyricWord) -> Unit> = None

    public init(lyrics: Lyrics) {
        this.lyrics = lyrics
    }

    // 设置行变化回调。
    // 回调参数：(行索引, 行对象)。
    // 仅在行索引变化时触发（首次调用 update 命中某行时也会触发）。
    public func onLineChange(callback: (Int64, LyricLine) -> Unit): LyricsSynchronizer {
        this.onLineChangeCb = Some(callback)
        return this
    }

    // 设置字变化回调。
    // 回调参数：(行索引, 当前字)。
    // 仅在字索引变化时触发。非增强行不触发。
    public func onWordChange(callback: (Int64, LyricWord) -> Unit): LyricsSynchronizer {
        this.onWordChangeCb = Some(callback)
        return this
    }

    // 更新播放位置（毫秒），检测行/字变化并触发回调。
    // 无匹配（空歌词或未到首行）时不触发任何回调，但会重置内部状态。
    public func update(timeMs: Int64): Unit {
        match (this.lyrics.locateWord(timeMs)) {
            case Some(pos) =>
                // 行变化检测
                if (pos.lineIndex != this.lastLineIdx) {
                    this.lastLineIdx = pos.lineIndex
                    // 跨行后字索引从头计，否则新行首字与上一行同索引时
                    // wordIndex 不变会被误判为"未变化"，漏发 onWordChange。
                    this.lastWordIdx = Int64(-1)
                    match (this.onLineChangeCb) {
                        case Some(cb) => cb(pos.lineIndex, this.lyrics.lines[pos.lineIndex])
                        case None => ()
                    }
                }
                // 字变化检测（仅增强行）
                let line = this.lyrics.lines[pos.lineIndex]
                if (line.isEnhanced()) {
                    if (pos.wordIndex != this.lastWordIdx) {
                        this.lastWordIdx = pos.wordIndex
                        if (pos.wordIndex < line.words.size) {
                            match (this.onWordChangeCb) {
                                case Some(cb) => cb(pos.lineIndex, line.words[pos.wordIndex])
                                case None => ()
                            }
                        }
                    }
                } else {
                    // 非增强行重置字索引
                    this.lastWordIdx = Int64(-1)
                }
            case None =>
                // 未到首行或空歌词，重置状态
                this.lastLineIdx = Int64(-1)
                this.lastWordIdx = Int64(-1)
        }
    }

    // 当前行索引（未到首行或空歌词返回 None）。
    public func currentLineIndex(): ?Int64 {
        if (this.lastLineIdx >= 0) {
            return Some(this.lastLineIdx)
        }
        return None
    }

    // 重置同步器状态（下次 update 会重新触发回调）。
    public func reset(): Unit {
        this.lastLineIdx = Int64(-1)
        this.lastWordIdx = Int64(-1)
    }
}
