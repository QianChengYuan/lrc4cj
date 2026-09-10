// 示例 2：播放定位（热路径）
// 演示 Lyrics.indexAt 的 O(log n) 二分定位能力。
package lrc4cjexamples

import lrc4cj.core.*
import lrc4cj.model.*

func examplePlayLocate(): Unit {
    let lyrics = LrcParser().parse("../../testcase/sample.lrc")
    // 播放器每帧查询当前应高亮的行
    var timeMs = Int64(0)
    while (timeMs < 60000) {
        match (lyrics.indexAt(timeMs)) {
            case Some(i) =>
                let line = lyrics.lines[i]
                println("[${formatLrcTime(timeMs)}] ▶ ${line.text}")
            case None => println("[${formatLrcTime(timeMs)}] 等待第一行...")
        }
        timeMs += 1000
    }
}
