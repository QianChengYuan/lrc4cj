// 编码探测与解码：BOM 嗅探 + UTF-8 校验。
// 设计方案第 9 节：encoding 作为可复用子包，供 core 调用，
// 后续 docparser4cj / epub4cj 可直接复用。
//
// 本项目仅依赖标准库，因此：
// - UTF-8（带/不带 BOM）：完整支持
// - UTF-16LE / UTF-16BE：检测到 BOM 即抛 EncodingError，提示先转码
// - GBK / GB18030：UTF-8 校验失败即抛 EncodingError，提示引入 charset4cj 或先转码
package lrc4cj.encoding

import std.collection.*
import lrc4cj.model.LrcException
import lrc4cj.model.ParseError

// 字节序标记种类
public enum BomKind {
    | Utf8
    | Utf16Le
    | Utf16Be
}

// 嗅探字节序标记（BOM）。
// 返回 Some(kind) 表示识别到 BOM；None 表示无 BOM。
public func detectBom(data: Array<UInt8>): ?BomKind {
    let n = data.size
    if (n >= 3 && data[0] == UInt8(0xEF) && data[1] == UInt8(0xBB) && data[2] == UInt8(0xBF)) {
        return Some(BomKind.Utf8)
    }
    if (n >= 2 && data[0] == UInt8(0xFF) && data[1] == UInt8(0xFE)) {
        return Some(BomKind.Utf16Le)
    }
    if (n >= 2 && data[0] == UInt8(0xFE) && data[1] == UInt8(0xFF)) {
        return Some(BomKind.Utf16Be)
    }
    return None
}

// 将字节流解码为字符串。
//
// 处理流程：
// 1. 空输入 → 空字符串
// 2. UTF-8 BOM → 剥离 3 字节后校验并构造
// 3. UTF-16LE / UTF-16BE BOM → 抛 EncodingError（本项目仅支持 UTF-8）
// 4. 无 BOM → 校验 UTF-8，失败抛 EncodingError（提示可能为 GBK/GB18030）
//
// 抛出：LrcException(EncodingError(...)) 当编码不支持或校验失败时。
public func decodeText(data: Array<UInt8>): String {
    if (data.size == 0) {
        return ""
    }
    match (detectBom(data)) {
        case Some(BomKind.Utf8) =>
            let body = stripPrefix(data, 3)
            if (!String.checkUtf8Encoding(body)) {
                throw LrcException(ParseError.EncodingError("UTF-8 BOM 之后的数据不是合法 UTF-8"))
            }
            // 用 fromUtf8Unchecked 避免 fromUtf8 的过严格二次校验
            // （checkUtf8Encoding 已保证合法性）
            return unsafe { String.fromUtf8Unchecked(body) }
        case Some(BomKind.Utf16Le) => throw LrcException(
            ParseError.EncodingError("检测到 UTF-16LE BOM，本项目仅支持 UTF-8；请先将文件转码为 UTF-8"))
        case Some(BomKind.Utf16Be) => throw LrcException(
            ParseError.EncodingError("检测到 UTF-16BE BOM，本项目仅支持 UTF-8；请先将文件转码为 UTF-8"))
        case None =>
            if (!String.checkUtf8Encoding(data)) {
                throw LrcException(
                    ParseError.EncodingError(
                        "无 BOM 且非合法 UTF-8，可能为 GBK/GB18030 编码；请引入 charset4cj 或先转码为 UTF-8"))
            }
            return unsafe { String.fromUtf8Unchecked(data) }
    }
}

// 剥离前 prefixLen 字节，返回剩余部分的拷贝。
func stripPrefix(data: Array<UInt8>, prefixLen: Int64): Array<UInt8> {
    let result = ArrayList<UInt8>()
    var i = prefixLen
    while (i < data.size) {
        result.add(data[i])
        i += 1
    }
    return result.toArray()
}
