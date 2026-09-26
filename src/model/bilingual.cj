// 双语歌词配对工具。
//
// 真实 LRC 中双语格式常见为同时间戳两行：
//   [00:12.46]海风吹过沙滩
//   [00:12.46]Sea wind blows
//
// 现有解析器已能解析这种格式（同时间戳多行保留原始顺序），
// 本模块提供配对工具，将同时间戳的行分组为原文+翻译。
//
// 设计决策：不修改 LyricLine 数据模型，仅提供工具函数。
// 调用方按需使用，不影响现有代码。
package lrc4cj.model

import std.collection.*

// 双语行对。
// original：原文行（同时间戳的第一行）。
// translation：翻译行（同时间戳的第二行，可能没有）。
// extra：额外的同时间戳行（第三行及以后，如罗马音）。
public struct BilingualPair {
    public let original: LyricLine
    public let translation: ?LyricLine
    public let extra: ArrayList<LyricLine>

    public init(original: LyricLine, translation: ?LyricLine, extra: ArrayList<LyricLine>) {
        this.original = original
        this.translation = translation
        this.extra = extra
    }
}

// 将歌词行按时间戳配对为双语行。
//
// 规则：
// - 相同 start 的连续行归为一组
// - 每组第一行为 original，第二行为 translation（如有），其余为 extra
// - lines 须已按 start 升序排列（由 Lyrics 构造保证）
//
// 示例：
//   [00:12.46]海风吹过沙滩     → BilingualPair(original=行0, translation=行1)
//   [00:12.46]Sea wind blows
//   [00:16.28]浪花拍打海岸     → BilingualPair(original=行2, translation=None)
public func pairBilingual(lines: ArrayList<LyricLine>): ArrayList<BilingualPair> {
    let result = ArrayList<BilingualPair>()
    if (lines.isEmpty()) {
        return result
    }

    var i = 0
    let n = lines.size
    while (i < n) {
        let current = lines[i]
        // 收集同时间戳的行
        let group = ArrayList<LyricLine>()
        group.add(current)
        var j = i + 1
        while (j < n && lines[j].start == current.start) {
            group.add(lines[j])
            j += 1
        }
        // 构造 BilingualPair
        if (group.size == 1) {
            result.add(BilingualPair(group[0], None, ArrayList<LyricLine>()))
        } else if (group.size == 2) {
            result.add(BilingualPair(group[0], Some(group[1]), ArrayList<LyricLine>()))
        } else {
            // 3 行及以上：第 0 行原文，第 1 行翻译，其余 extra
            let extraList = ArrayList<LyricLine>()
            for (k in 2..group.size) {
                extraList.add(group[k])
            }
            result.add(BilingualPair(group[0], Some(group[1]), extraList))
        }
        i = j
    }
    return result
}

// 提取所有翻译文本（忽略无翻译的行）。
// 返回 (行索引, 翻译文本) 列表，行索引对应原 lines 中的位置。
public func extractTranslations(lines: ArrayList<LyricLine>): ArrayList<(Int64, String)> {
    let result = ArrayList<(Int64, String)>()
    let pairs = pairBilingual(lines)
    var lineIdx = Int64(0)
    for (pair in pairs) {
        match (pair.translation) {
            case Some(t) => result.add((lineIdx + 1, t.text)) // 翻译行在原文行后一行
            case None => ()
        }
        // 推进行索引：原文 + 翻译 + extra
        lineIdx += 1
        match (pair.translation) {
            case Some(_) => lineIdx += 1
            case None => ()
        }
        lineIdx += pair.extra.size
    }
    return result
}
