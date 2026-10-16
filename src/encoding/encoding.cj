// 编码探测与解码：BOM 嗅探 + UTF-8 校验 + GBK/GB18030 回落（charset4cj）。
// 设计方案第 9 节：encoding 作为可复用子包，供 core 调用，
// 后续 docparser4cj / epub4cj 可直接复用。
//
// 编码支持（v0.2.0 起）：
// - UTF-8（带/不带 BOM）：完整支持
// - GBK / GB18030：fallbackGbk=true 时 UTF-8 校验失败自动回落（集成 charset4cj）
// - UTF-16LE / UTF-16BE：检测到 BOM 即抛 EncodingError，提示先转码
//
// 编码输出（v0.6.0 起）：`encodeText(text, charsetName!)` 为 decodeText 的对称出口，
// 支持 charset4cj 注册的全部编码（utf-8 / gbk / gb18030 / utf-16le / utf-16be / big5 / shift_jis …）。
package lrc4cj.encoding

import std.collection.*
import cangjie_tpc::charset4cj.charset.*
import lrc4cj.model.LrcException
import lrc4cj.model.ParseError
import lrc4cj.model.NoPosition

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
// 3. UTF-16LE / UTF-16BE BOM → 抛 EncodingError（提示先转码）
// 4. 无 BOM → 校验 UTF-8
//    - 合法 → 直接构造
//    - 非法且 fallbackGbk=true → 回落 GB18030 解码（GBK 超集）
//    - 非法且 fallbackGbk=false → 抛 EncodingError
//
// fallbackGbk: 是否在 UTF-8 校验失败后自动回落 GB18030。
// 解析器入口（LrcParser/SrtParser.parse 文件）默认传 true；底层 API 默认 false 保持严格。
//
// 抛出：LrcException(EncodingError(...)) 当编码不支持或校验失败时。
public func decodeText(data: Array<UInt8>, fallbackGbk!: Bool = false): String {
    if (data.size == 0) {
        return ""
    }
    match (detectBom(data)) {
        case Some(BomKind.Utf8) =>
            let body = stripPrefix(data, 3)
            if (!String.checkUtf8Encoding(body)) {
                throw LrcException(ParseError.EncodingError("UTF-8 BOM 之后的数据不是合法 UTF-8", NoPosition))
            }
            // 用 fromUtf8Unchecked 避免 fromUtf8 的过严格二次校验
            // （checkUtf8Encoding 已保证合法性）
            return unsafe { String.fromUtf8Unchecked(body) }
        case Some(BomKind.Utf16Le) => throw LrcException(
            ParseError.EncodingError("检测到 UTF-16LE BOM，本库仅支持 UTF-8/GBK/GB18030；请先将文件转码为 UTF-8",
                NoPosition))
        case Some(BomKind.Utf16Be) => throw LrcException(
            ParseError.EncodingError("检测到 UTF-16BE BOM，本库仅支持 UTF-8/GBK/GB18030；请先将文件转码为 UTF-8",
                NoPosition))
        case None =>
            if (!String.checkUtf8Encoding(data)) {
                if (fallbackGbk) {
                    return decodeGbk(data)
                }
                throw LrcException(
                    ParseError.EncodingError(
                        "无 BOM 且非合法 UTF-8，可能为 GBK/GB18030 编码；请使用 decodeText(data, fallbackGbk: true) 或先转码为 UTF-8",
                        NoPosition))
            }
            return unsafe { String.fromUtf8Unchecked(data) }
    }
}

// 显式以 GB18030（GBK 超集）解码字节流。
// GB18030 覆盖 GBK 全部编码，用其解码 GBK 文件同样正确。
// 失败抛 EncodingError（该字节流既非合法 UTF-8 也非合法 GB18030）。
public func decodeGbk(data: Array<UInt8>): String {
    try {
        let charset = Charsets.GB18030
        let decoder = charset.newDecoder()
        return decoder.decode(data)
    } catch (e: Exception) {
        throw LrcException(
            ParseError.EncodingError(
                "GB18030/GBK 解码失败（字节流既非合法 UTF-8 也非合法 GB18030）：${e.message}；请确认文件编码后转码为 UTF-8",
                NoPosition))
    }
}

// 将字符串按指定编码编码为字节流 —— `decodeText` 的对称出口。
//
// 分工约定：本库的序列化器（`serializeLrc` / `serializeSrt` / `serializeWebVtt`）一律返回
// `String`，**不假设任何落盘编码**；需要产出一个可写文件的字节流时才在这里指定编码。
// 这样"文本长什么样"与"字节长什么样"是两件独立的事，调用方各取所需。
//
// charsetName 取 charset4cj 的规范名或其别名（如 "utf-8" / "gbk" / "gb18030" /
// "utf-16le" / "utf-16be" / "big5" / "shift_jis"，大小写不敏感）。
//
// **不写 BOM**：输出恰好是正文的编码结果。UTF-8 带 BOM、UTF-16 带 BOM 等形态由调用方
// 按目标消费端的要求自行前置字节（例：Windows 记事本要求 UTF-16 带 BOM 才认）。
//
// 抛出：LrcException(EncodingError(...)) —— 名称无法识别，或编码过程失败。
public func encodeText(text: String, charsetName!: String = "utf-8"): Array<UInt8> {
    let charset = match (Charsets.forName(charsetName)) {
        case Some(cs) => cs
        case None => throw LrcException(
            ParseError.EncodingError(
                "未知编码 '${charsetName}'；可用名以 charset4cj 为准（常用：utf-8 / gbk / gb18030 / utf-16le / big5 / shift_jis）",
                NoPosition))
    }
    try {
        return charset.newEncoder().encode(text)
    } catch (e: Exception) {
        throw LrcException(ParseError.EncodingError("按 '${charsetName}' 编码失败：${e.message}", NoPosition))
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
