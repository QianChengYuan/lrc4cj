// lrc4cj API 示例集入口：根据命令行参数选择运行哪个示例。
//
// 用法: lrc4cj-examples-api <示例编号或名称>
//   1 | basic    基本解析与时间轴打印
//   2 | play     播放定位（热路径）
//   3 | convert  LRC ↔ SRT 互转
//   4 | enhanced 增强 LRC（逐字/卡拉OK）
//   5 | plain    plain 模式（纯文本歌词）
//   6 | error    错误处理
//   7 | offset   offset 二次校准
//   8 | encoding 编码探测
//   9 | detect   格式自动探测
package lrc4cjexamples

main(args: Array<String>) {
    if (args.size < 1) {
        printUsage()
    } else {
        match (args[0]) {
            case "1" | "basic" => exampleBasicParse()
            case "2" | "play" => examplePlayLocate()
            case "3" | "convert" => exampleConvert()
            case "4" | "enhanced" => exampleEnhanced()
            case "5" | "plain" => examplePlain()
            case "6" | "error" => exampleErrorHandle()
            case "7" | "offset" => exampleOffset()
            case "8" | "encoding" => exampleEncoding()
            case "9" | "detect" => exampleDetect()
            case "--help" | "-h" => printUsage()
            case _ =>
                eprintln("未知示例: ${args[0]}");
                printUsage()
        }
    }
}

func printUsage(): Unit {
    println("用法: lrc4cj-examples-api <示例编号或名称>")
    println("")
    println("可用示例：")
    println("  1 | basic    基本解析与时间轴打印")
    println("  2 | play     播放定位（热路径）")
    println("  3 | convert  LRC ↔ SRT 互转")
    println("  4 | enhanced 增强 LRC（逐字/卡拉OK）")
    println("  5 | plain    plain 模式（纯文本歌词）")
    println("  6 | error    错误处理")
    println("  7 | offset   offset 二次校准")
    println("  8 | encoding 编码探测")
    println("  9 | detect   格式自动探测")
}
