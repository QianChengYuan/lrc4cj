// 示例 9：格式自动探测
package lrc4cjexamples

import lrc4cj.core.*
import std.fs.*

func exampleDetect(): Unit {
    let bytes = File.readFrom(Path("../../testcase/sample.lrc"))
    match (detectFormat(bytes)) {
        case LyricFormat.Lrc => println("LRC 格式")
        case LyricFormat.Srt => println("SRT 格式")
        case LyricFormat.WebVtt => println("WebVTT 格式")
        case LyricFormat.Ass => println("ASS/SSA 格式")
        case LyricFormat.Smi => println("SMI/SAMI 格式")
        case LyricFormat.Ttml => println("TTML/DFXP 格式")
        case LyricFormat.Unknown => println("未知格式")
    }
}
