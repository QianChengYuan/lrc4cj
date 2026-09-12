// 时间标签解析与格式化。
// 设计方案第 6.1 节：时间标签是纯 ASCII 结构，可用 std.regex；
// 厘秒/毫秒归一化是 LRC 解析最经典的 bug，必须锁死（见 timestamp_test）。
package lrc4cj.core

import std.regex.*
import std.convert.*

// LRC 时间标签正则：mm:ss.xx 或 mm:ss:xx
// - 分钟 1-3 位（支持长音频，最大 999 分钟）
// - 秒 1-2 位
// - 分隔符 : 或 .
// - 小数 1-3 位
// 仅 ASCII 结构，std.regex（ASCII-only）安全。
private let TIMESTAMP_PATTERN = Regex(#"^(\d{1,3}):(\d{1,2})[.:](\d{1,3})$"#)

// LRC 时间标签正则（无小数部分）：mm:ss
// 容错：某些简单 LRC 文件使用 [00:01] 格式，无小数部分。
private let TIMESTAMP_NO_FRAC_PATTERN = Regex(#"^(\d{1,3}):(\d{1,2})$"#)

// SRT 时间正则：HH:MM:SS,mmm 或 HH:MM:SS.mmm
private let SRT_TIME_PATTERN = Regex(#"^(\d{1,2}):(\d{1,2}):(\d{1,2})[,.](\d{1,3})$"#)

// WebVTT 时间正则（完整）：HH:MM:SS.mmm
private let WEBVTT_TIME_FULL_PATTERN = Regex(#"^(\d{1,2}):(\d{1,2}):(\d{1,2})\.(\d{1,3})$"#)

// WebVTT 时间正则（省略小时）：MM:SS.mmm
private let WEBVTT_TIME_SHORT_PATTERN = Regex(#"^(\d{1,2}):(\d{1,2})\.(\d{1,3})$"#)

// 解析 LRC 时间标签内容（不含方括号），如 "00:12.46"、"00:12:460"、"01:00.00"、"00:12"。
// 返回毫秒；失败返回 None。
//
// 厘秒/毫秒归一化（设计方案 3.3）：
// - 3 位小数 → 毫秒，×1
// - 2 位小数 → 厘秒，×10
// - 1 位小数 → 容错，×100
// - 无小数 → 0
//
// 容错（ROADMAP 3.4）：
// - sec >= 60 时不判失败，直接按数值计算
// - 负时间（如 "-00:01.00"）截断为 0，避免歌词行丢失
public func parseTimestamp(s: String): ?Int64 {
    // 负时间容错：截断为 0
    if (s.startsWith("-")) {
        return Some(Int64(0))
    }
    match (TIMESTAMP_PATTERN.find(s, group: true)) {
        case Some(md) =>
            let minOpt = Int64.tryParse(md.matchString(1))
            let secOpt = Int64.tryParse(md.matchString(2))
            let fracStr = md.matchString(3)
            let fracOpt = Int64.tryParse(fracStr)
            if (let Some(minVal) <- minOpt) {
                if (let Some(secVal) <- secOpt) {
                    if (let Some(fracVal) <- fracOpt) {
                        let fracLen = fracStr.size
                        let fracMs = if (fracLen == 3) {
                            fracVal
                        } else if (fracLen == 2) {
                            fracVal * 10
                        } else {
                            fracVal * 100 // 1 位容错
                        }
                        return Some(minVal * 60000 + secVal * 1000 + fracMs)
                    }
                }
            }
            return None
        case None =>
            // 尝试无小数部分格式：mm:ss
            match (TIMESTAMP_NO_FRAC_PATTERN.find(s, group: true)) {
            case Some(md) =>
                let minOpt = Int64.tryParse(md.matchString(1))
                let secOpt = Int64.tryParse(md.matchString(2))
                if (let Some(minVal) <- minOpt) {
                    if (let Some(secVal) <- secOpt) {
                        return Some(minVal * 60000 + secVal * 1000)
                    }
                }
                return None
            case None => return None
        }
    }
}

// 解析 SRT 时间（HH:MM:SS,mmm），返回毫秒；失败返回 None。
// 毫秒位数归一化：3 位 ×1、2 位 ×10、1 位 ×100。
public func parseSrtTime(s: String): ?Int64 {
    match (SRT_TIME_PATTERN.find(s.trimAscii(), group: true)) {
        case Some(md) =>
            let hOpt = Int64.tryParse(md.matchString(1))
            let mOpt = Int64.tryParse(md.matchString(2))
            let secOpt = Int64.tryParse(md.matchString(3))
            let msStr = md.matchString(4)
            let msOpt = Int64.tryParse(msStr)
            if (let Some(h) <- hOpt) {
                if (let Some(m) <- mOpt) {
                    if (let Some(sec) <- secOpt) {
                        if (let Some(msVal) <- msOpt) {
                            let msLen = msStr.size
                            let msNorm = if (msLen == 3) {
                                msVal
                            } else if (msLen == 2) {
                                msVal * 10
                            } else {
                                msVal * 100
                            }
                            return Some(h * 3600000 + m * 60000 + sec * 1000 + msNorm)
                        }
                    }
                }
            }
            return None
        case None => return None
    }
}

// 解析 WebVTT 时间（HH:MM:SS.mmm 或 MM:SS.mmm），返回毫秒；失败返回 None。
// 与 SRT 的区别：毫秒分隔符为 "." 而非 ","，小时部分可选。
// 毫秒位数归一化：3 位 ×1、2 位 ×10、1 位 ×100。
public func parseWebVttTime(s: String): ?Int64 {
    let trimmed = s.trimAscii()
    // 先尝试完整格式 HH:MM:SS.mmm
    match (WEBVTT_TIME_FULL_PATTERN.find(trimmed, group: true)) {
        case Some(md) =>
            let hOpt = Int64.tryParse(md.matchString(1))
            let mOpt = Int64.tryParse(md.matchString(2))
            let secOpt = Int64.tryParse(md.matchString(3))
            let msStr = md.matchString(4)
            let msOpt = Int64.tryParse(msStr)
            if (let Some(h) <- hOpt) {
                if (let Some(m) <- mOpt) {
                    if (let Some(sec) <- secOpt) {
                        if (let Some(msVal) <- msOpt) {
                            let msLen = msStr.size
                            let msNorm = if (msLen == 3) {
                                msVal
                            } else if (msLen == 2) {
                                msVal * 10
                            } else {
                                msVal * 100
                            }
                            return Some(h * 3600000 + m * 60000 + sec * 1000 + msNorm)
                        }
                    }
                }
            }
            return None
        case None =>
            // 尝试省略小时格式 MM:SS.mmm
            match (WEBVTT_TIME_SHORT_PATTERN.find(trimmed, group: true)) {
            case Some(md) =>
                let mOpt = Int64.tryParse(md.matchString(1))
                let secOpt = Int64.tryParse(md.matchString(2))
                let msStr = md.matchString(3)
                let msOpt = Int64.tryParse(msStr)
                if (let Some(m) <- mOpt) {
                    if (let Some(sec) <- secOpt) {
                        if (let Some(msVal) <- msOpt) {
                            let msLen = msStr.size
                            let msNorm = if (msLen == 3) {
                                msVal
                            } else if (msLen == 2) {
                                msVal * 10
                            } else {
                                msVal * 100
                            }
                            return Some(m * 60000 + sec * 1000 + msNorm)
                        }
                    }
                }
                return None
            case None => return None
        }
    }
}

// 毫秒 → LRC 时间字符串 mm:ss.cc（厘秒，两位小数）。
// 负值截断为 0。分钟超过 99 时直接输出十进制（长音频容错）。
public func formatLrcTime(ms: Int64): String {
    let safe = if (ms < 0) {
        Int64(0)
    } else {
        ms
    }
    let totalSec = safe / 1000
    let mm = totalSec / 60
    let ss = totalSec % 60
    let cs = (safe % 1000) / 10
    return "${pad2(mm)}:${pad2(ss)}.${pad2(cs)}"
}

// 毫秒 → SRT 时间字符串 HH:MM:SS,mmm。负值截断为 0。
public func formatSrtTime(ms: Int64): String {
    let safe = if (ms < 0) {
        Int64(0)
    } else {
        ms
    }
    let totalSec = safe / 1000
    let h = totalSec / 3600
    let m = (totalSec % 3600) / 60
    let s = totalSec % 60
    let mmm = safe % 1000
    return "${pad2(h)}:${pad2(m)}:${pad2(s)},${pad3(mmm)}"
}

// 毫秒 → WebVTT 时间字符串 HH:MM:SS.mmm。负值截断为 0。
// 与 SRT 的区别：毫秒分隔符为 "." 而非 ","。
public func formatWebVttTime(ms: Int64): String {
    let safe = if (ms < 0) {
        Int64(0)
    } else {
        ms
    }
    let totalSec = safe / 1000
    let h = totalSec / 3600
    let m = (totalSec % 3600) / 60
    let s = totalSec % 60
    let mmm = safe % 1000
    return "${pad2(h)}:${pad2(m)}:${pad2(s)}.${pad3(mmm)}"
}

// 两位补零
func pad2(n: Int64): String {
    if (n < 10) {
        return "0${n}"
    } else {
        return "${n}"
    }
}

// 三位补零
func pad3(n: Int64): String {
    if (n < 10) {
        return "00${n}"
    } else if (n < 100) {
        return "0${n}"
    } else {
        return "${n}"
    }
}
