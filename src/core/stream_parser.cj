// 流式解析：逐行回调，库不持有全部行。
// ROADMAP 3.4 / 6.3 P1：流式解析与大文件优化。
//
// 内存契约（ROADMAP 6.3 修正后）：
// - 流式模式下库只维护单行缓冲，内存为 O(单行缓冲)
// - 不保证全局有序（调用方如需有序须自行排序）
// - 不自动应用 offset（offset 标签可能在行之后出现，流式模式下行已通过回调发出）
//
// 返回 LyricMeta：元数据在解析过程中累积，解析结束后返回。
// 调用方可通过返回的 meta 判断是否需要后处理（如手动应用 offset）。
package lrc4cj.core

import std.collection.*
import lrc4cj.model.*

// LRC 流式解析：逐行扫描，遇到时间标签行即通过 onLine 回调发出。
// 元数据标签写入返回的 LyricMeta。
// 不排序、不应用 offset（调用方如需可后处理）。
public func parseLrcStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta {
    let meta = LyricMeta()
    let normalized = normalizeLineEndings(text)
    for (rawLine in normalized.lines()) {
        let line = rawLine.trimAscii()
        if (line.isEmpty()) {
            continue
        }
        // 扫描行首标签
        let (timestamps, remaining, isMeta) = scanLeadingTags(line, meta)
        if (isMeta) {
            continue
        }
        if (timestamps.isEmpty()) {
            continue
        }
        // 解析增强词
        let (words, plainText) = parseEnhancedWords(remaining)
        // 多时间戳 → 多行回调
        for (ts in timestamps) {
            let wordsCopy = ArrayList<LyricWord>(words)
            onLine(LyricLine(ts, plainText, wordsCopy))
        }
    }
    return meta
}

// SRT 流式解析：按空行分块，每块解析后通过 onLine 回调发出。
// SRT 无元数据标签，返回空 LyricMeta。
public func parseSrtStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta {
    let meta = LyricMeta()
    let normalized = normalizeLineEndings(text)
    let blocks = splitByBlankLine(normalized)
    for (block in blocks) {
        if (block.isEmpty()) {
            continue
        }
        parseSrtBlockStream(block, onLine)
    }
    return meta
}

// WebVTT 流式解析：按空行分块，首块须为 "WEBVTT" 头。
// NOTE / STYLE 块跳过。返回空 LyricMeta。
public func parseWebVttStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta {
    let meta = LyricMeta()
    let normalized = normalizeLineEndings(text)
    let blocks = splitByBlankLine(normalized)
    var firstBlock = true
    for (block in blocks) {
        if (block.isEmpty()) {
            continue
        }
        if (firstBlock) {
            firstBlock = false
            if (!block[0].startsWith("WEBVTT")) {
                parseVttBlockStream(block, onLine)
            }
            continue
        }
        if (block[0].startsWith("NOTE") || block[0].startsWith("STYLE")) {
            continue
        }
        parseVttBlockStream(block, onLine)
    }
    return meta
}

// SRT 块流式解析
func parseSrtBlockStream(block: ArrayList<String>, onLine: (LyricLine) -> Unit): Unit {
    var timeLineIdx = -1
    var i = 0
    while (i < block.size) {
        if (block[i].contains("-->")) {
            timeLineIdx = i
            break
        }
        i += 1
    }
    if (timeLineIdx < 0) {
        return
    }
    let parts = block[timeLineIdx].split("-->")
    if (parts.size < 2) {
        return
    }
    match (parseSrtTime(parts[0].trimAscii())) {
        case Some(start) =>
            let textSb = StringBuilder()
            var first = true
            var j = timeLineIdx + 1
            while (j < block.size) {
                if (!first) {
                    textSb.append("\n")
                }
                textSb.append(block[j])
                first = false
                j += 1
            }
            onLine(LyricLine(start, textSb.toString(), ArrayList<LyricWord>()))
        case None => ()
    }
}

// WebVTT 块流式解析
func parseVttBlockStream(block: ArrayList<String>, onLine: (LyricLine) -> Unit): Unit {
    var timeLineIdx = -1
    var i = 0
    while (i < block.size) {
        if (block[i].contains("-->")) {
            timeLineIdx = i
            break
        }
        i += 1
    }
    if (timeLineIdx < 0) {
        return
    }
    let parts = block[timeLineIdx].split("-->")
    if (parts.size < 2) {
        return
    }
    match (parseWebVttTime(parts[0].trimAscii())) {
        case Some(start) =>
            let textSb = StringBuilder()
            var first = true
            var j = timeLineIdx + 1
            while (j < block.size) {
                if (!first) {
                    textSb.append("\n")
                }
                textSb.append(block[j])
                first = false
                j += 1
            }
            onLine(LyricLine(start, textSb.toString(), ArrayList<LyricWord>()))
        case None => ()
    }
}
