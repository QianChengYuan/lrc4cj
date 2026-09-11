// 文件名兜底元数据：从文件名推断 title / artist。
// ROADMAP 6.1 节：真实中文 LRC 普遍无 [ti][ar] 标签，歌名与歌手全在文件名中。
//
// 设计要点：
// - parseFileName 为独立纯函数，不依附于 Lyrics，可单独测试/使用
// - 切分方向由调用方显式指定（FileNameOrder），库内不做启发式猜测
// - 分隔符按优先级从具体到宽松依次尝试；出现 ≥2 次不切分（保守策略）
// - 不解析目录名（平台路径差异，与库定位不符）
package lrc4cj.model

// 文件名切分顺序约定。
public enum FileNameOrder {
    | TitleFirst // 歌名在前，歌手在后（网易云/QQ音乐主流格式）
    | ArtistFirst // 歌手在前，歌名在后
    | NoSplit // 显式禁用切分：整体作为 title，artist 留空
}

// 文件名推断结果。
public struct FileNameGuess {
    public let title: String // 可能为 ""
    public let artist: String // 可能为 ""

    public init(title: String, artist: String) {
        this.title = title
        this.artist = artist
    }
}

// 从文件路径推断 title / artist。
//
// 处理流程：
// 1. 提取文件名（剥离目录路径与扩展名）
// 2. NoSplit 或空文件名 → 整体作为 title，artist 留空
// 3. 按分隔符优先级依次尝试：出现恰好 1 次 → 切分；0 次或 ≥2 次 → 跳过
// 4. 所有分隔符均未命中 → 不切分，整体作为 title
//
// 分隔符优先级（从最具体到最宽松）：
//   " - " (space+U+002D+space) → "–" (U+2013) → "—" (U+2014) → "－" (U+FF0D) → "-" (U+002D)
//
// order: 切分方向约定（见 FileNameOrder）
public func parseFileName(path: String, order: FileNameOrder): FileNameGuess {
    let baseName = stripExtension(extractFileName(path))
    if (baseName.isEmpty()) {
        return FileNameGuess("", "")
    }
    match (order) {
        case FileNameOrder.NoSplit => return FileNameGuess(baseName, "")
        case _ => ()
    }
    // 分隔符优先级：从最具体到最宽松
    let separators = [" - ", "\u{2013}", "\u{2014}", "\u{FF0D}", "-"]
    for (sep in separators) {
        let cnt = baseName.count(sep)
        if (cnt == Int64(1)) {
            match (baseName.indexOf(sep)) {
                case Some(idx) =>
                    let left = baseName[0..idx].trimAscii()
                    let right = baseName[(idx + sep.size)..baseName.size].trimAscii()
                    match (order) {
                        case FileNameOrder.TitleFirst => return FileNameGuess(left, right)
                        case FileNameOrder.ArtistFirst => return FileNameGuess(right, left)
                        case FileNameOrder.NoSplit => return FileNameGuess(baseName, "")
                    }
                case None => () // 不会发生（count == 1 但 indexOf 返回 None）
            }
        }
    }
    // 所有分隔符均未命中（0 次或 ≥2 次），不切分
    return FileNameGuess(baseName, "")
}

// 从完整路径提取文件名部分（不含目录路径）。
// 同时处理 / 和 \ 两种路径分隔符。
func extractFileName(path: String): String {
    let normalized = path.replace("\\", "/")
    match (normalized.lastIndexOf("/")) {
        case Some(idx) => return normalized[(idx + 1)..normalized.size]
        case None => return path
    }
}

// 剥离文件扩展名（最后一个 . 之后的部分）。
// 无扩展名时原样返回。
func stripExtension(fileName: String): String {
    match (fileName.lastIndexOf(".")) {
        case Some(idx) => return fileName[0..idx]
        case None => return fileName
    }
}
