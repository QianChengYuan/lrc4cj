// 流式解析：逐行回调，库不持有全部行。
// ROADMAP 3.4 / 6.3 P1：流式解析与大文件优化。
//
// 内存契约：
// - LRC：库只维护单行缓冲，内存为 O(单行缓冲)
// - SRT / WebVTT：按空行分块流式处理，一次只保留当前字幕块，内存为 O(单个字幕块)
// - ASS / SSA：逐行扫描，额外内存 O(单行)
// - SMI / SAMI、TTML / DFXP：结构依赖标签配对，需先持有整段已解码文本（额外内存 O(单段正文) 或 O(单行)）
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

// SRT 流式解析：逐行累积字幕块，遇到空行即解析并回调。
// SRT 无元数据标签，返回空 LyricMeta。
public func parseSrtStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta {
    let meta = LyricMeta()
    let normalized = normalizeLineEndings(text)
    var block = ArrayList<String>()
    for (rawLine in normalized.lines()) {
        let line = rawLine.trimAscii()
        if (line.isEmpty()) {
            if (!block.isEmpty()) {
                parseSrtBlockStream(block, onLine)
                block = ArrayList<String>()
            }
        } else {
            block.add(line)
        }
    }
    if (!block.isEmpty()) {
        parseSrtBlockStream(block, onLine)
    }
    return meta
}

// WebVTT 流式解析：逐行累积字幕块，遇到空行即解析并回调。
// 首块可能包含 "WEBVTT" 头；头与首条 cue 之间缺少空行时，同块内仍会定位
// "-->" 时间行并解析，不吞首条字幕。NOTE / STYLE 块跳过。返回空 LyricMeta。
public func parseWebVttStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta {
    let meta = LyricMeta()
    let normalized = normalizeLineEndings(text)
    var block = ArrayList<String>()
    var firstBlock = true
    for (rawLine in normalized.lines()) {
        let line = rawLine.trimAscii()
        if (line.isEmpty()) {
            if (!block.isEmpty()) {
                handleVttStreamBlock(block, firstBlock, onLine)
                firstBlock = false
                block = ArrayList<String>()
            }
        } else {
            block.add(line)
        }
    }
    if (!block.isEmpty()) {
        handleVttStreamBlock(block, firstBlock, onLine)
    }
    return meta
}

// 处理一个 WebVTT 流式块：首块允许含 WEBVTT 头与首个 cue；其余块过滤 NOTE/STYLE。
func handleVttStreamBlock(block: ArrayList<String>, firstBlock: Bool, onLine: (LyricLine) -> Unit): Unit {
    if (firstBlock) {
        parseVttBlockStream(block, onLine)
        return
    }
    if (block[0].startsWith("NOTE") || block[0].startsWith("STYLE")) {
        return
    }
    parseVttBlockStream(block, onLine)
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
            var end = Int64(-1)
            let endToken = parts[1].trimAscii().split(" ")[0]
            match (parseSrtTime(endToken)) {
                case Some(e) => end = e
                case None => ()
            }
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
            onLine(LyricLine(start, textSb.toString(), ArrayList<LyricWord>(), end: end))
        case None => ()
    }
}

// WebVTT 块流式解析：复用与批量解析相同的 cue 切分逻辑（容忍块内多条时间行）。
func parseVttBlockStream(block: ArrayList<String>, onLine: (LyricLine) -> Unit): Unit {
    parseVttCues(block, onLine)
}

// ASS / SSA 流式解析：逐行扫描区段与 Dialogue，命中一条即回调。
// 返回累积的 LyricMeta（含 [Script Info] 的 Title）。不排序、不应用 offset。
// 注：与 LRC/SRT/VTT 一样，入参是已解码的整段文本；额外内存为 O(单行)。
public func parseAssStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta {
    let meta = LyricMeta()
    parseAssInto(normalizeLineEndings(text), meta, false, onLine)
    return meta
}

// SMI / SAMI 流式解析：按 <SYNC> 出现顺序逐段回调，正文取相邻 SYNC 之间的区间。
// 返回含 <TITLE> 的 LyricMeta。SAMI 的时间轴是区间，end 取下一段 Start（末段 -1）。
public func parseSmiStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta {
    let meta = LyricMeta()
    parseSmiInto(normalizeLineEndings(text), meta, false, onLine)
    return meta
}

// TTML / DFXP 流式解析：按 <p> 出现顺序逐条回调，逐字 <span>、译文与 amll:meta 处理与批量一致。
// 返回含 title / artist / album 的 LyricMeta。
public func parseTtmlStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta {
    let meta = LyricMeta()
    pumpTtml(normalizeLineEndings(text).replace("\n", " "), meta, false, onLine)
    return meta
}
