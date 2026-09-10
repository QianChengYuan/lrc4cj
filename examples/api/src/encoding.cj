// 示例 8：编码探测
package lrc4cjexamples

import lrc4cj.encoding.*
import lrc4cj.model.*
import std.fs.*

func exampleEncoding(): Unit {
    let bytes = File.readFrom(Path("../../testcase/sample.lrc"))
    match (detectBom(bytes)) {
        case Some(BomKind.Utf8) => println("UTF-8 BOM")
        case Some(BomKind.Utf16Le) => println("UTF-16LE BOM（不支持）")
        case Some(BomKind.Utf16Be) => println("UTF-16BE BOM（不支持）")
        case None => println("无 BOM（按 UTF-8 处理）")
    }
    // 解码（非法编码会抛 LrcException）
    try {
        let text = decodeText(bytes)
        println("解码成功，长度: ${text.size}")
    } catch (e: LrcException) {
        eprintln("解码失败: ${e.message}")
    }
}
