// 序列化器：导出 LRC / SRT，含 LRC↔SRT 互转。
// 设计方案第 6.2 节：LRC→SRT 的结束时间估算——
// 非末行用下一行 start，末行用 start + 默认时长（3 秒）。
package lrc4cj.core

import std.collection.*
import lrc4cj.model.*

// 默认末行时长（毫秒），用于 LRC→SRT 转换时估算最后一行的结束时间
public let DEFAULT_LAST_DURATION_MS: Int64 = 3000

// 将 Lyrics 序列化为 LRC 文本。
// 输出：元数据行 + [mm:ss.cc]text 行。
// 增强行同时输出 <mm:ss.cc>word 逐字标记。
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
    for ((k, v) in meta.extra) {
        sb.append("[${k}:${v}]\n")
    }
    // 行
    for (line in lyrics.lines) {
        sb.append("[${formatLrcTime(line.start)}]")
        if (line.isEnhanced()) {
            for (w in line.words) {
                sb.append("<${formatLrcTime(w.start)}>${w.text}")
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
        let end = if (i + 1 < n) {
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
        let end = if (i + 1 < n) {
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
