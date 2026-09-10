// 解析错误定义：错误分类枚举 + 统一异常类型。
// 设计方案第 9 节：为将来的 docparser4cj / epub4cj 预留统一抽象，
// 本项目按第 4 节目录树将错误定义放在 model 包。
package lrc4cj.model

// 解析错误分类。可被 match 用于精细错误处理；
// 也可通过 LrcException.error 取出后分类处理。
public enum ParseError {
    | InvalidTimestamp(String) // 时间标签非法，附原始片段
    | EncodingError(String) // 编码不支持或 UTF-8 校验失败
    | MalformedLine(String) // 行结构损坏
    | UnsupportedFormat(String) // 格式无法识别
    | IoError(String) // 文件读写错误

    // 转为可读消息（不包含构造器参数以外的上下文）
    public func message(): String {
        match (this) {
            case InvalidTimestamp(s) => "无效的时间标签: ${s}"
            case EncodingError(s) => "编码错误: ${s}"
            case MalformedLine(s) => "行结构损坏: ${s}"
            case UnsupportedFormat(s) => "不支持的格式: ${s}"
            case IoError(s) => "IO 错误: ${s}"
        }
    }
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
