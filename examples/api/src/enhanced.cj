// 示例 4：增强 LRC（逐字/卡拉OK）
package lrc4cjexamples

import lrc4cj.core.*
import lrc4cj.model.*

func exampleEnhanced(): Unit {
    let text = "[00:01.00]<00:01.00>海<00:01.50>底<00:02.00>世<00:02.50>界"
    let lyrics = LrcParser().parseText(text)
    if (lyrics.enhanced) {
        println("增强格式，逐字时间轴：")
        for (line in lyrics.lines) {
            for (w in line.words) {
                println("  ${formatLrcTime(w.start)}  ${w.text}")
            }
        }
    }
    // 序列化回增强 LRC
    println("=== 序列化回增强 LRC ===")
    println(serializeLrc(lyrics))
}
