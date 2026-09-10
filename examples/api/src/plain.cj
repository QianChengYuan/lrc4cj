// 示例 5：plain 模式（纯文本歌词）
package lrc4cjexamples

import lrc4cj.core.*
import lrc4cj.model.*

func examplePlain(): Unit {
    let text = "第一行歌词\n第二行歌词\n第三行歌词"
    let lyrics = LrcParser().parsePlain(text)
    // 所有行 start = 0，保持文件行序
    for (line in lyrics.lines) {
        println("${line.start}  ${line.text}")
    }
}
