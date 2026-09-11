// 示例 6：错误处理
package lrc4cjexamples

import lrc4cj.core.*
import lrc4cj.model.*

func exampleErrorHandle(): Unit {
    try {
        let lyrics = LrcParser().parse("../../testcase/sample.lrc")
        for (line in lyrics.lines) {
            println("${formatLrcTime(line.start)}  ${line.text}")
        }
    } catch (e: LrcException) {
        match (e.error) {
            case ParseError.EncodingError(msg, _) =>
                eprintln("编码问题: ${msg}")
                eprintln("请将文件转码为 UTF-8 后重试")
            case ParseError.IoError(msg, _) => eprintln("文件读写失败: ${msg}")
            case _ => eprintln("解析失败: ${e.message}")
        }
    }
}
