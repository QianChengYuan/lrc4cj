// 解析错误定义：错误分类枚举 + 位置信息 + 统一异常类型。
// 设计方案第 9 节：为将来的 docparser4cj / epub4cj 预留统一抽象，
// 本项目按第 4 节目录树将错误定义放在 model 包。
//
// v0.2.0 增强（ROADMAP 3.1/3.3）：
// - ParseError 每个构造器携带 ErrorPosition（行号、列号、字节偏移）
// - 编码错误含转码指引
// - LrcException 消息自动拼接位置信息
package lrc4cj.model

import std.collection.*

// 错误位置信息。
// line / column 为 1-based，0 表示不适用（如编码错误是文件级）。
// byteOffset 为字节偏移，-1 表示不适用。
public struct ErrorPosition {
    public let line: Int64
    public let column: Int64
    public let byteOffset: Int64

    public init(line!: Int64 = 0, column!: Int64 = 0, byteOffset!: Int64 = -1) {
        this.line = line
        this.column = column
        this.byteOffset = byteOffset
    }
}

// 无位置信息常量（文件级错误如编码不支持、IO 失败）。
public let NoPosition: ErrorPosition = ErrorPosition()

// 解析错误分类。每个构造器携带描述文本与位置信息。
// 可被 match 用于精细错误处理；也可通过 LrcException.error 取出后分类处理。
public enum ParseError {
    | InvalidTimestamp(String, ErrorPosition) // 时间标签非法，附原始片段与位置
    | EncodingError(String, ErrorPosition) // 编码不支持或校验失败，含转码指引
    | MalformedLine(String, ErrorPosition) // 行结构损坏
    | UnsupportedFormat(String, ErrorPosition) // 格式无法识别
    | IoError(String, ErrorPosition) // 文件读写错误

    // 转为可读消息（含位置信息）
    public func message(): String {
        match (this) {
            case InvalidTimestamp(s, pos) => "无效的时间标签: ${s}${formatPos(pos)}"
            case EncodingError(s, pos) => "编码错误: ${s}${formatPos(pos)}"
            case MalformedLine(s, pos) => "行结构损坏: ${s}${formatPos(pos)}"
            case UnsupportedFormat(s, pos) => "不支持的格式: ${s}${formatPos(pos)}"
            case IoError(s, pos) => "IO 错误: ${s}${formatPos(pos)}"
        }
    }
}

// 格式位置信息为可读后缀。无位置信息时返回空串。
func formatPos(pos: ErrorPosition): String {
    var parts = ArrayList<String>()
    if (pos.line > 0) {
        parts.add("行 ${pos.line}")
    }
    if (pos.column > 0) {
        parts.add("列 ${pos.column}")
    }
    if (pos.byteOffset >= 0) {
        parts.add("偏移 ${pos.byteOffset}")
    }
    if (parts.isEmpty()) {
        return ""
    }
    let sb = StringBuilder()
    sb.append(" (")
    var first = true
    for (p in parts) {
        if (!first) {
            sb.append(", ")
        }
        sb.append(p)
        first = false
    }
    sb.append(")")
    return sb.toString()
}

// 解析异常：携带错误分类，可通过 `e.error` 取出后 match 分类处理。
// 继承自标准库 Exception，可被 try/catch 捕获。
public class LrcException <: Exception {
    public let error: ParseError

    public init(error: ParseError) {
        super(error.message())
        this.error = error
    }

    public init(error: ParseError, detail: String) {
        super("${error.message()} (${detail})")
        this.error = error
    }
}
