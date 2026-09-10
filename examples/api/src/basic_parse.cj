// 示例 1：基本解析与时间轴打印
package lrc4cjexamples

import lrc4cj.core.*
import lrc4cj.model.*

func exampleBasicParse(): Unit {
    let text = "[ti:海底]\n[ar:凤凰传奇]\n[00:12.46]海风吹过沙滩\n[00:16.28]浪花拍打海岸"
    let lyrics = LrcParser().parseText(text)
    println("歌名: ${lyrics.meta.title}")
    println("歌手: ${lyrics.meta.artist}")
    for (line in lyrics.lines) {
        println("${formatLrcTime(line.start)}  ${line.text}")
    }
}
