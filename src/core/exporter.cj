// 导出器：将 Lyrics 导出为 JSON / CSV / 纯文本格式。
// ROADMAP 3.2 P1：导出格式 JSON、CSV、纯文本。
//
// 设计说明：手动构建 JSON 字符串，不依赖 stdx.json，保持轻量无额外依赖。
package lrc4cj.core

import std.collection.*
import std.sort.*
import lrc4cj.model.*

// 将 Lyrics 导出为 JSON 字符串。
//
// 输出格式：
// {
//   "meta": { "title": "...", "artist": "...", "album": "...", "author": "...", "offset": 0, "length": 0,
//             "extra": { "re": "..." } },
//   "enhanced": false,
//   "lines": [
//     { "start": 12460, "end": 15000, "text": "...", "words": [ { "start": 12460, "text": "..." } ] },
//     ...
//   ]
// }
// extra 按 key 排序；words 对普通行为空数组。
public func exportJson(lyrics: Lyrics): String {
    let sb = StringBuilder()
    sb.append("{\n")
    // meta
    let meta = lyrics.meta
    sb.append("  \"meta\": {\n")
    sb.append("    \"title\": \"${jsonEscape(meta.title)}\",\n")
    sb.append("    \"artist\": \"${jsonEscape(meta.artist)}\",\n")
    sb.append("    \"album\": \"${jsonEscape(meta.album)}\",\n")
    sb.append("    \"author\": \"${jsonEscape(meta.author)}\",\n")
    sb.append("    \"offset\": ${meta.offset},\n")
    sb.append("    \"length\": ${meta.length},\n")
    // extra：排序后输出，保证结果稳定
    let extras = ArrayList<(String, String)>()
    for ((k, v) in meta.extra) {
        extras.add((k, v))
    }
    sort(extras, by: {a: (String, String), b: (String, String) => a[0].compare(b[0])}, stable: true)
    if (extras.isEmpty()) {
        sb.append("    \"extra\": {}\n")
    } else {
        sb.append("    \"extra\": {\n")
        var k = 0
        while (k < extras.size) {
            sb.append("      \"${jsonEscape(extras[k][0])}\": \"${jsonEscape(extras[k][1])}\"")
            if (k + 1 < extras.size) {
                sb.append(",")
            }
            sb.append("\n")
            k += 1
        }
        sb.append("    }\n")
    }
    sb.append("  },\n")
    // enhanced
    sb.append("  \"enhanced\": ${lyrics.enhanced},\n")
    // lines
    sb.append("  \"lines\": [")
    let lines = lyrics.lines
    if (lines.size == 0) {
        sb.append("]\n")
    } else {
        sb.append("\n")
        var i = 0
        while (i < lines.size) {
            let line = lines[i]
            sb.append("    { \"start\": ${line.start}, \"end\": ${line.end}, \"text\": \"${jsonEscape(line.text)}\", \"words\": [")
            var j = 0
            while (j < line.words.size) {
                let w = line.words[j]
                sb.append("{ \"start\": ${w.start}, \"text\": \"${jsonEscape(w.text)}\" }")
                if (j + 1 < line.words.size) {
                    sb.append(", ")
                }
                j += 1
            }
            sb.append("] }")
            if (i + 1 < lines.size) {
                sb.append(",")
            }
            sb.append("\n")
            i += 1
        }
        sb.append("  ]\n")
    }
    sb.append("}")
    return sb.toString()
}

// 将 Lyrics 导出为 CSV 字符串。
//
// 列：index, start_ms, start_time, text
// start_time 为 LRC 格式 mm:ss.cc，便于人工阅读。
// text 字段按 CSV 规范转义（含逗号/引号/换行时用双引号包裹）。
public func exportCsv(lyrics: Lyrics): String {
    let sb = StringBuilder()
    sb.append("index,start_ms,start_time,text\n")
    var i = 0
    for (line in lyrics.lines) {
        sb.append("${i},${line.start},${formatLrcTime(line.start)},${csvEscape(line.text)}\n")
        i += 1
    }
    return sb.toString()
}

// 将 Lyrics 导出为纯文本（每行一首歌词，不含时间戳）。
public func exportPlainText(lyrics: Lyrics): String {
    let sb = StringBuilder()
    var first = true
    for (line in lyrics.lines) {
        if (!first) {
            sb.append("\n")
        }
        sb.append(line.text)
        first = false
    }
    return sb.toString()
}

// JSON 字符串转义：处理 " \ \n \r \t
func jsonEscape(s: String): String {
    let sb = StringBuilder()
    for (r in s.runes()) {
        match (r) {
            case r"\"" => sb.append("\\\"")
            case r"\\" => sb.append("\\\\")
            case r"\n" => sb.append("\\n")
            case r"\r" => sb.append("\\r")
            case r"\t" => sb.append("\\t")
            case _ => sb.append(r)
        }
    }
    return sb.toString()
}

// CSV 字段转义：含逗号/引号/换行时用双引号包裹，内部引号加倍。
func csvEscape(s: String): String {
    if (!s.contains(",") && !s.contains("\"") && !s.contains("\n") && !s.contains("\r")) {
        return s
    }
    let sb = StringBuilder()
    sb.append("\"")
    for (r in s.runes()) {
        match (r) {
            case r"\"" => sb.append("\"\"")
            case _ => sb.append(r)
        }
    }
    sb.append("\"")
    return sb.toString()
}
