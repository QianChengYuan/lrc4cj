// 示例 7：offset 二次校准
package lrc4cjexamples

import lrc4cj.core.*
import lrc4cj.model.*

func exampleOffset(): Unit {
    let lyrics = LrcParser().parse("../../testcase/sample.lrc")
    println("原始 offset: ${lyrics.meta.offset}")
    // 解析时已自动应用 [offset:N]
    // 此处在解析结果基础上再平移 500ms
    let adjusted = lyrics.applyOffset(500)
    var i = Int64(0)
    while (i < adjusted.size) {
        println("${formatLrcTime(adjusted[i].start)}  ${adjusted[i].text}")
        i += 1
    }
}
