// 编码探测与解码：BOM 嗅探 + UTF-8 校验 + GBK/GB18030 回落（charset4cj）。
// 设计方案第 9 节：encoding 作为可复用子包，供 core 调用，
// 后续 docparser4cj / epub4cj 可直接复用。
//
// 编码支持（v0.2.0 起）：
// - UTF-8（带/不带 BOM）：完整支持
// - GBK / GB18030：fallbackGbk=true 时 UTF-8 校验失败自动回落（集成 charset4cj）
//
// 编码扩展（v0.7.0 起）：
// - 输入侧新增 UTF-16LE / UTF-16BE / Big5 / Shift_JIS：`decodeWithCharset` 按 charset4cj 注册名解码，
//   `detectEncoding` 在 BOM + UTF-8 校验之后用「解码替换符计数」做候选打分，得到最可能的编码。
// - `decodeText(data, autoDetect: true)` 打开自动检测；默认 false 保持既有严格行为不变。
//
// 编码输出（v0.6.0 起）：`encodeText(text, charsetName!)` 为 decodeText 的对称出口，
// 支持 charset4cj 注册的全部编码（utf-8 / gbk / gb18030 / utf-16le / utf-16be / big5 / shift_jis …）。
package lrc4cj.encoding

import std.collection.*
import std.unicode.*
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

// 解码彻底失败时的哨兵分数（远大于任何正常替换符计数）。
private let DECODE_FAIL_SCORE: Int64 = 1000000000

// 无 BOM 的 UTF-16 启发式：偶数长度 + NUL 占比 ≥20% + 首两个字节判定端序。
// 必须在 UTF-8 校验之前调用 —— UTF-16 的 ASCII 字节流本身也是合法 UTF-8（夹带 NUL）。
func detectUtf16WithoutBom(data: Array<UInt8>): ?DetectedEncoding {
    if (data.size < 4 || data.size % 2 != 0) {
        return None
    }
    var zeros: Int64 = 0
    for (b in data) {
        if (b == UInt8(0)) {
            zeros += 1
        }
    }
    if (zeros * 100 < data.size * 20) {
        return None
    }
    if (data[1] == UInt8(0)) {
        return Some(DetectedEncoding.Utf16Le)
    }
    if (data[0] == UInt8(0)) {
        return Some(DetectedEncoding.Utf16Be)
    }
    return None
}

// 自动检测得到的编码种类。
// 前三种由 BOM / UTF-8 校验确定；后三种由统计打分给出「最可能」结果。
// 手写 Equatable 而非 @Derive[Equatable]：避免 IDE 语言服务器无法展开 Derive 宏时误报语法错误。
public enum DetectedEncoding <: Equatable<DetectedEncoding> {
    | Utf8
    | Utf16Le
    | Utf16Be
    | Gb18030
    | Big5
    | ShiftJis
    | Unknown

    public operator func ==(rhs: DetectedEncoding): Bool {
        match ((this, rhs)) {
            case (DetectedEncoding.Utf8, DetectedEncoding.Utf8) => true
            case (DetectedEncoding.Utf16Le, DetectedEncoding.Utf16Le) => true
            case (DetectedEncoding.Utf16Be, DetectedEncoding.Utf16Be) => true
            case (DetectedEncoding.Gb18030, DetectedEncoding.Gb18030) => true
            case (DetectedEncoding.Big5, DetectedEncoding.Big5) => true
            case (DetectedEncoding.ShiftJis, DetectedEncoding.ShiftJis) => true
            case (DetectedEncoding.Unknown, DetectedEncoding.Unknown) => true
            case _ => false
        }
    }
}

// 将检测结论映射为 charset4cj 的注册名（Unknown 返回空串）。
public func detectedEncodingName(e: DetectedEncoding): String {
    match (e) {
        case DetectedEncoding.Utf8 => "utf-8"
        case DetectedEncoding.Utf16Le => "utf-16le"
        case DetectedEncoding.Utf16Be => "utf-16be"
        case DetectedEncoding.Gb18030 => "gb18030"
        case DetectedEncoding.Big5 => "big5"
        case DetectedEncoding.ShiftJis => "shift_jis"
        case DetectedEncoding.Unknown => ""
    }
}

// 自动探测字节流编码。
//
// 判定顺序（先确定后猜测）：
// 1. BOM：UTF-8 / UTF-16LE / UTF-16BE 直接确定；
// 2. 无 BOM 且 NUL 字节占比 ≥20% → 按首尾字节判断 UTF-16 端序；
//    （必须先于 UTF-8 校验：UTF-16 的 ASCII 字节流本身也是合法 UTF-8，只是夹带 NUL）
// 3. 合法 UTF-8 → Utf8；
// 4. 其余候选 GB18030 / Big5 / Shift_JIS 逐一解码，取替换符（U+FFFD）最少者。
//
// 注意：第 4 步是**启发式**。GB18030 在平局时优先（中文 LRC 最常见）；
// 若结果不符，请用 `decodeWithCharset(data, charsetName: ...)` 显式指定。
public func detectEncoding(data: Array<UInt8>): DetectedEncoding {
    if (data.size == 0) {
        return DetectedEncoding.Utf8
    }
    match (detectBom(data)) {
        case Some(BomKind.Utf8) => return DetectedEncoding.Utf8
        case Some(BomKind.Utf16Le) => return DetectedEncoding.Utf16Le
        case Some(BomKind.Utf16Be) => return DetectedEncoding.Utf16Be
        case None => ()
    }
    if (let Some(e) <- detectUtf16WithoutBom(data)) {
        return e
    }
    if (String.checkUtf8Encoding(data)) {
        return DetectedEncoding.Utf8
    }
    var best = DetectedEncoding.Gb18030
    var bestScore = decodeFailureCount(data, best)
    let big5Score = decodeFailureCount(data, DetectedEncoding.Big5)
    if (big5Score < bestScore) {
        best = DetectedEncoding.Big5
        bestScore = big5Score
    }
    let sjisScore = decodeFailureCount(data, DetectedEncoding.ShiftJis)
    if (sjisScore < bestScore) {
        best = DetectedEncoding.ShiftJis
    }
    if (bestScore == DECODE_FAIL_SCORE) {
        return DetectedEncoding.Unknown
    }
    return best
}

// 统计解码后替换符 U+FFFD 的个数；解码抛异常视为最差（DECODE_FAIL_SCORE）。
func decodeFailureCount(data: Array<UInt8>, e: DetectedEncoding): Int64 {
    let name = detectedEncodingName(e)
    if (name.isEmpty()) {
        return DECODE_FAIL_SCORE
    }
    let charset = match (Charsets.forName(name)) {
        case Some(cs) => cs
        case None => return DECODE_FAIL_SCORE
    }
    var text = ""
    var ok = true
    try {
        text = charset.newDecoder().decode(data)
    } catch (_: Exception) {
        ok = false
    }
    if (!ok) {
        return DECODE_FAIL_SCORE
    }
    // String 迭代按 UTF-8 字节进行，故用 split 统计 U+FFFD 出现次数。
    return Int64(text.split("\u{FFFD}").size - 1)
}

// ── 编码置信度（v0.11.0 新增） ──

// 单个候选编码的检测结果。
public struct EncodingCandidate {
    public let encoding: DetectedEncoding
    public let failureCount: Int64
    public let confidence: Float64

    public init(encoding: DetectedEncoding, failureCount: Int64, confidence: Float64) {
        this.encoding = encoding
        this.failureCount = failureCount
        this.confidence = confidence
    }
}

// 自动检测的完整结果：最优编码 + 总体置信度 + 候选列表。
//
// 置信度是**启发式**估计（0.0 ~ 1.0），未经校准：
// - BOM / 无 BOM 的 UTF-16 特征 → 1.0 / 0.85
// - 合法 UTF-8 → 0.95（纯 ASCII 0.9）
// - 替换符打分 → 按失败比例与最优/次优差距估计
// 需要确定结果时请用 `decodeWithCharset` 显式指定编码。
public struct EncodingGuess {
    public let encoding: DetectedEncoding
    public let confidence: Float64
    public let candidates: ArrayList<EncodingCandidate>

    public init(encoding: DetectedEncoding, confidence: Float64, candidates: ArrayList<EncodingCandidate>) {
        this.encoding = encoding
        this.confidence = confidence
        this.candidates = candidates
    }
}

// 与 `detectEncoding` 判定顺序一致，额外给出置信度与各候选的替换符计数。
public func analyzeEncoding(data: Array<UInt8>): EncodingGuess {
    if (data.size == 0) {
        return singleGuess(DetectedEncoding.Utf8, 1.0)
    }
    match (detectBom(data)) {
        case Some(BomKind.Utf8) => return singleGuess(DetectedEncoding.Utf8, 1.0)
        case Some(BomKind.Utf16Le) => return singleGuess(DetectedEncoding.Utf16Le, 1.0)
        case Some(BomKind.Utf16Be) => return singleGuess(DetectedEncoding.Utf16Be, 1.0)
        case None => ()
    }
    if (let Some(e) <- detectUtf16WithoutBom(data)) {
        return singleGuess(e, 0.85)
    }
    if (String.checkUtf8Encoding(data)) {
        var hasNonAscii = false
        for (b in data) {
            if (b >= UInt8(0x80)) {
                hasNonAscii = true
                break
            }
        }
        return singleGuess(DetectedEncoding.Utf8, if (hasNonAscii) { 0.95 } else { 0.9 })
    }
    let ordered = [DetectedEncoding.Gb18030, DetectedEncoding.Big5, DetectedEncoding.ShiftJis]
    let scores = ArrayList<Int64>()
    var best = DetectedEncoding.Gb18030
    var bestScore = DECODE_FAIL_SCORE
    var secondScore = DECODE_FAIL_SCORE
    for (e in ordered) {
        let s = decodeFailureCount(data, e)
        scores.add(s)
        if (s < bestScore) {
            secondScore = bestScore
            bestScore = s
            best = e
        } else if (s < secondScore) {
            secondScore = s
        }
    }
    if (bestScore == DECODE_FAIL_SCORE) {
        return singleGuess(DetectedEncoding.Unknown, 0.0)
    }
    var candidates = ArrayList<EncodingCandidate>()
    var totalWeight = 0.0
    for (i in 0..ordered.size) {
        let s = scores[i]
        let w = if (s == DECODE_FAIL_SCORE) { 0.0 } else { 1.0 / (1.0 + Float64(s)) }
        totalWeight = totalWeight + w
        candidates.add(EncodingCandidate(ordered[i], s, w))
    }
    let out = ArrayList<EncodingCandidate>()
    for (c in candidates) {
        let conf = if (totalWeight > 0.0) { c.confidence / totalWeight } else { 0.0 }
        out.add(EncodingCandidate(c.encoding, c.failureCount, conf))
    }
    let margin = if (secondScore <= 0 || secondScore == DECODE_FAIL_SCORE) {
        0.0
    } else {
        Float64(secondScore - bestScore) / Float64(secondScore)
    }
    var total = 0.0
    if (bestScore == 0) {
        total = 0.4 + 0.4 * margin
    } else {
        let n = Float64(data.size) / 3.0 + 1.0
        total = 0.2 + 0.4 * margin - Float64(bestScore) / n
    }
    if (secondScore == bestScore) {
        total = 0.25
    }
    total = clampF64(total, 0.2, 0.8)
    return EncodingGuess(best, total, out)
}

func singleGuess(e: DetectedEncoding, confidence: Float64): EncodingGuess {
    let candidates = ArrayList<EncodingCandidate>()
    candidates.add(EncodingCandidate(e, 0, confidence))
    return EncodingGuess(e, confidence, candidates)
}

func clampF64(v: Float64, lo: Float64, hi: Float64): Float64 {
    if (v < lo) {
        return lo
    }
    if (v > hi) {
        return hi
    }
    return v
}

// 将字节流解码为字符串。
//
// 处理流程：
// 1. 空输入 → 空字符串
// 2. UTF-8 BOM → 剥离 3 字节后校验并构造
// 3. UTF-16 BOM → autoDetect=true 时调用 decodeWithCharset；否则抛 EncodingError（保持 v0.6.0 行为）
// 4. 无 BOM → 校验 UTF-8
//    - 合法 → 直接构造
//    - 非法且 autoDetect=true → detectEncoding + decodeWithCharset（v0.7.0 新增）
//    - 非法且 fallbackGbk=true → 回落 GB18030 解码（GBK 超集）
//    - 否则 → 抛 EncodingError
//
// fallbackGbk: UTF-8 校验失败后是否回落 GB18030。解析器入口（LrcParser/SrtParser.parse 文件）默认传 true。
// autoDetect: 是否启用自动编码检测（BOM + UTF-8 校验 + 统计打分）。默认 false —— 严格模式行为与旧版完全一致。
// 两者同时为 true 时 autoDetect 优先。
//
// 抛出：LrcException(EncodingError(...)) 当编码不支持或校验失败时。
public func decodeText(data: Array<UInt8>, fallbackGbk!: Bool = false, autoDetect!: Bool = false): String {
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
        case Some(BomKind.Utf16Le) =>
            if (autoDetect) {
                return decodeWithCharset(data, charsetName: "utf-16le")
            }
            throw LrcException(
                ParseError.EncodingError("检测到 UTF-16LE BOM；请使用 autoDetect: true 或 decodeWithCharset(..., charsetName: \"utf-16le\")",
                    NoPosition))
        case Some(BomKind.Utf16Be) =>
            if (autoDetect) {
                return decodeWithCharset(data, charsetName: "utf-16be")
            }
            throw LrcException(
                ParseError.EncodingError("检测到 UTF-16BE BOM；请使用 autoDetect: true 或 decodeWithCharset(..., charsetName: \"utf-16be\")",
                    NoPosition))
        case None =>
            if (autoDetect) {
                if (let Some(e) <- detectUtf16WithoutBom(data)) {
                    return decodeWithCharset(data, charsetName: detectedEncodingName(e))
                }
            }
            if (!String.checkUtf8Encoding(data)) {
                if (autoDetect) {
                    let detected = detectEncoding(data)
                    let name = detectedEncodingName(detected)
                    if (name.isEmpty()) {
                        throw LrcException(
                            ParseError.EncodingError("无法识别字节流的编码；请用 decodeWithCharset 显式指定", NoPosition))
                    }
                    return decodeWithCharset(data, charsetName: name)
                }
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

// 按 charset4cj 注册名解码字节流 —— `encodeText` 的输入侧对称出口。
//
// 与 `encodeText` 一样，编码名大小写不敏感（内部先 toLower）。charset4cj 的 decoder
// **不处理 BOM**，因此这里在解码前按 BOM 与编码名做一次剥离：
// - UTF-8 BOM（EF BB BF）仅在目标编码为 utf-8 时剥离；
// - UTF-16LE BOM（FF FE）/ UTF-16BE BOM（FE FF）在对应编码时剥离 2 字节。
// 其他编码（GBK / Big5 / Shift_JIS 等）原样送解码器。
//
// charsetName 取 charset4cj 的注册名或别名：utf-8 / gbk / gb18030 / utf-16le /
// utf-16be / big5 / shift_jis 等。未知名称抛 EncodingError，不静默回落。
public func decodeWithCharset(data: Array<UInt8>, charsetName!: String): String {
    if (data.size == 0) {
        return ""
    }
    let name = charsetName.toLower()
    let charset = match (Charsets.forName(name)) {
        case Some(cs) => cs
        case None => throw LrcException(
            ParseError.EncodingError(
                "未知编码 '${charsetName}'；可用名以 charset4cj 为准（常用：utf-8 / gbk / gb18030 / utf-16le / big5 / shift_jis）",
                NoPosition))
    }
    var body = data
    match (detectBom(data)) {
        case Some(BomKind.Utf8) =>
            if (name == "utf-8" || name == "utf8") {
                body = stripPrefix(data, 3)
            }
        case Some(BomKind.Utf16Le) =>
            if (name == "utf-16le" || name == "utf-16" || name == "utf16") {
                body = stripPrefix(data, 2)
            }
        case Some(BomKind.Utf16Be) =>
            if (name == "utf-16be") {
                body = stripPrefix(data, 2)
            }
        case None => ()
    }
    try {
        return charset.newDecoder().decode(body)
    } catch (e: Exception) {
        throw LrcException(ParseError.EncodingError("按 '${charsetName}' 解码失败：${e.message}", NoPosition))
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
