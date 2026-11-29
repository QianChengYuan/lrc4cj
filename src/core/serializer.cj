// 序列化器：导出 LRC / SRT，含 LRC↔SRT 互转。
// 设计方案第 6.2 节：LRC→SRT 的结束时间估算——
// 非末行用下一行 start，末行用 start + 默认时长（3 秒）。
package lrc4cj.core

import std.collection.*
import std.sort.*
import lrc4cj.model.*

// 默认末行时长（毫秒），用于 LRC→SRT 转换时估算最后一行的结束时间
public let DEFAULT_LAST_DURATION_MS: Int64 = 3000

// 反向平移并截断到 0：解析时已把 offset 加到行/词时间上，
// 序列化时写回"原始时间"，避免 parse→serialize→parse 二次平移。
func offsetBack(value: Int64, offset: Int64): Int64 {
    if (offset == 0) {
        return value
    }
    let v = value - offset
    return if (v < 0) {
        0
    } else {
        v
    }
}

// LRC 时间标签：毫秒为 10 的整数倍时沿用两位厘秒（[mm:ss.cc]），
// 否则输出三位毫秒（[mm:ss.mmm]），保证 parse→serialize 时间无损。
// 例如真实文件里的 [00:15.525] 不再被截断成 [00:15.52]。
func formatLrcTimePrecise(totalMs: Int64): String {
    if (totalMs % 10 == 0) {
        return formatLrcTime(totalMs)
    }
    let ms = if (totalMs < 0) {
        0
    } else {
        totalMs
    }
    let minutes = ms / 60000
    let seconds = (ms % 60000) / 1000
    let millis = ms % 1000
    return "${padLrc(minutes, 2)}:${padLrc(seconds, 2)}.${padLrc(millis, 3)}"
}

func padLrc(value: Int64, width: Int64): String {
    var s = "${value}"
    while (s.size < width) {
        s = "0" + s
    }
    return s
}

// 将 Lyrics 序列化为 LRC 文本。
// 输出：元数据行 + [mm:ss.cc]text 行。
// - meta.offset 非 0 时，行/词时间写回原始值（减去 offset），offset 标签仍保留，
//   因此 parse→serialize→parse 时间不变。
// - 增强行：若整行文本以 words 文本拼接结尾，则输出"前缀 + <mm:ss.cc>word"，
//   保留 <time> 之前的普通文本；无法对齐时退化为纯文本行（保证文本不丢失）。
// - extra 标签按 key 排序输出，保证序列化结果稳定。
public func serializeLrc(lyrics: Lyrics): String {
    let sb = StringBuilder()
    let meta = lyrics.meta
    // 元数据
    if (!meta.title.isEmpty()) {
        sb.append("[ti:${meta.title}]\n")
    }
    if (!meta.artist.isEmpty()) {
        sb.append("[ar:${meta.artist}]\n")
    }
    if (!meta.album.isEmpty()) {
        sb.append("[al:${meta.album}]\n")
    }
    if (!meta.author.isEmpty()) {
        sb.append("[by:${meta.author}]\n")
    }
    if (meta.offset != 0) {
        sb.append("[offset:${meta.offset}]\n")
    }
    if (meta.length != 0) {
        sb.append("[length:${meta.length}]\n")
    }
    // HashMap 遍历顺序不稳定，先按 key 排序再输出
    let extras = ArrayList<(String, String)>()
    for ((k, v) in meta.extra) {
        extras.add((k, v))
    }
    sort(extras, by: {a: (String, String), b: (String, String) => a[0].compare(b[0])}, stable: true)
    for ((k, v) in extras) {
        sb.append("[${k}:${v}]\n")
    }
    // 行
    let offset = meta.offset
    for (line in lyrics.lines) {
        sb.append("[${formatLrcTimePrecise(offsetBack(line.start, offset))}]")
        if (line.isEnhanced()) {
            let joined = StringBuilder()
            for (w in line.words) {
                joined.append(w.text)
            }
            let joinedText = joined.toString()
            if (!joinedText.isEmpty() && line.text.endsWith(joinedText)) {
                let prefixLen = line.text.size - joinedText.size
                if (prefixLen > 0) {
                    sb.append(substring(line.text, 0, prefixLen))
                }
                for (w in line.words) {
                    sb.append("<${formatLrcTimePrecise(offsetBack(w.start, offset))}>${w.text}")
                }
            } else {
                // words 与 text 失配（例如手工编辑后）：保文本，丢弃逐字标记
                sb.append(line.text)
            }
        } else {
            sb.append(line.text)
        }
        sb.append("\n")
    }
    return sb.toString()
}

// 将 Lyrics 序列化为 SRT 文本。
// 结束时间估算：非末行用下一行 start（若 <= 当前行 start 则回退到默认时长），
// 末行用 start + defaultLastDurationMs。
public func serializeSrt(lyrics: Lyrics, defaultLastDurationMs!: Int64 = 3000): String {
    let sb = StringBuilder()
    let lines = lyrics.lines
    let n = lines.size
    var idx = 1
    var i = 0
    while (i < n) {
        let line = lines[i]
        let start = line.start
        let end = if (line.end > start) {
            line.end
        } else if (i + 1 < n) {
            let nextStart = lines[i + 1].start
            if (nextStart > start) {
                nextStart
            } else {
                start + defaultLastDurationMs
            }
        } else {
            start + defaultLastDurationMs
        }
        sb.append("${idx}\n")
        sb.append("${formatSrtTime(start)} --> ${formatSrtTime(end)}\n")
        sb.append("${line.text}\n\n")
        idx += 1
        i += 1
    }
    return sb.toString()
}

// LRC → SRT 便捷转换
public func lrcToSrt(lyrics: Lyrics, defaultLastDurationMs!: Int64 = 3000): String {
    return serializeSrt(lyrics, defaultLastDurationMs: defaultLastDurationMs)
}

// SRT → LRC 便捷转换（end 信息丢弃，仅用 start）
public func srtToLrc(lyrics: Lyrics): String {
    return serializeLrc(lyrics)
}
// 将 Lyrics 序列化为 WebVTT 文本。
// 结束时间估算逻辑与 SRT 相同：非末行用下一行 start，末行用 start + defaultLastDurationMs。
// 输出格式：WEBVTT 头 + 空行 + cue 块（时间行 + 正文）。
public func serializeWebVtt(lyrics: Lyrics, defaultLastDurationMs!: Int64 = 3000): String {
    let sb = StringBuilder()
    sb.append("WEBVTT\n\n")
    let lines = lyrics.lines
    let n = lines.size
    var i = 0
    while (i < n) {
        let line = lines[i]
        let start = line.start
        let end = if (line.end > start) {
            line.end
        } else if (i + 1 < n) {
            let nextStart = lines[i + 1].start
            if (nextStart > start) {
                nextStart
            } else {
                start + defaultLastDurationMs
            }
        } else {
            start + defaultLastDurationMs
        }
        sb.append("${formatWebVttTime(start)} --> ${formatWebVttTime(end)}\n")
        sb.append("${line.text}\n")
        if (i + 1 < n) {
            sb.append("\n")
        }
        i += 1
    }
    return sb.toString()
}

// LRC → WebVTT 便捷转换
public func lrcToWebVtt(lyrics: Lyrics, defaultLastDurationMs!: Int64 = 3000): String {
    return serializeWebVtt(lyrics, defaultLastDurationMs: defaultLastDurationMs)
}

// WebVTT → LRC 便捷转换（end 信息丢弃，仅用 start）
public func webVttToLrc(lyrics: Lyrics): String {
    return serializeLrc(lyrics)
}
