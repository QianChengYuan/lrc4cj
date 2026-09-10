// 示例 3：LRC ↔ SRT 互转
package lrc4cjexamples

import lrc4cj.core.*

func exampleConvert(): Unit {
    // LRC → SRT（末行默认 +3s）
    let lyrics = LrcParser().parse("../../testcase/sample.lrc")
    let srtText = lrcToSrt(lyrics)
    println("=== LRC → SRT ===")
    println(srtText)
    // 自定义末行时长
    let srtText2 = lrcToSrt(lyrics, defaultLastDurationMs: 5000)
    println("=== LRC → SRT（末行 +5s）===")
    println(srtText2)
    // SRT → LRC
    let srtLyrics = SrtParser().parse("../../testcase/sample.srt")
    let lrcText = srtToLrc(srtLyrics)
    println("=== SRT → LRC ===")
    println(lrcText)
}
