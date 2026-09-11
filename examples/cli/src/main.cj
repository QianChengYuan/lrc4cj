// CLI 演示程序：链接 lrc4cj 动态库，读取歌词/字幕文件，
// 打印时间轴、播放模拟或互转格式。
// 用法: lrc4cjcli <文件路径> [--srt|--lrc] [--plain] [--play] [--speed N] [--stdin] [--help]
package lrc4cjcli

import std.fs.*
import std.env.*
import std.time.*
import std.convert.*
import lrc4cj.core.*
import lrc4cj.model.*
import lrc4cj.encoding.decodeText

main(args: Array<String>) {
    var path = ""
    var fromStdin = false
    var outputSrt = false
    var outputLrc = false
    var plain = false
    var play = false
    var speed = Int64(1) // 默认 1x 实时播放
    var i = 0
    while (i < args.size) {
        if (args[i] == "--path-env") {
            // --path-env <环境变量名>：从环境变量读取文件路径
            // 用于 Windows 命令行参数编码问题（中文路径无法直接传参）
            if (i + 1 < args.size) {
                let envName = args[i + 1]
                match (getVariable(envName)) {
                    case Some(p) =>
                        if (p.isEmpty()) {
                            eprintln("环境变量 ${envName} 为空")
                            exit(1)
                        }
                        path = p
                    case None =>
                        eprintln("环境变量 ${envName} 未设置")
                        exit(1)
                }
                i += 2
            } else {
                eprintln("--path-env 需要一个环境变量名参数")
                exit(1)
            }
        } else if (args[i] == "--speed") {
            // --speed 需要一个整数参数
            if (i + 1 < args.size) {
                match (Int64.tryParse(args[i + 1])) {
                    case Some(v) =>
                        if (v >= 1) {
                            speed = v
                        } else {
                            eprintln("--speed 必须 >= 1")
                            exit(1)
                        }
                    case None =>
                        eprintln("--speed 需要一个整数参数")
                        exit(1)
                }
                i += 2
            } else {
                eprintln("--speed 需要一个整数参数")
                exit(1)
            }
        } else if (args[i] == "--stdin") {
            fromStdin = true
            i += 1
        } else if (path.isEmpty()) {
            // 第一个非选项参数作为文件路径
            path = args[i]
            i += 1
        } else {
            match (args[i]) {
                case "--srt" | "-s" => outputSrt = true
                case "--lrc" | "-l" => outputLrc = true
                case "--plain" | "-p" => plain = true
                case "--play" => play = true
                case "--help" | "-h" =>
                    printUsage();
                    exit(0)
                case _ =>
                    eprintln("未知参数: ${args[i]}");
                    exit(1)
            }
            i += 1
        }
    }
    if (!fromStdin && path.isEmpty()) {
        printUsage()
        exit(1)
    }
    try {
        let lyrics = if (fromStdin) {
            // 从标准输入读取全部文本
            let text = match (getStdIn().readToEnd()) {
                case Some(t) => t
                case None =>
                    eprintln("标准输入读取失败")
                    exit(1)
            }
            // 通过文本内容判断格式
            if (text.contains("-->")) {
                SrtParser().parseText(text)
            } else if (plain) {
                LrcParser().parsePlain(text)
            } else {
                LrcParser().parseText(text)
            }
        } else {
            let bytes = File.readFrom(Path(path))
            let format = detectFormat(bytes)
            match (format) {
                case LyricFormat.Srt => SrtParser().parse(path)
                case _ =>
                    if (plain) {
                        LrcParser().parsePlain(decodeText(bytes, fallbackGbk: true))
                    } else {
                        LrcParser().parse(path)
                    }
            }
        }
        if (play) {
            playTimeline(lyrics, speed)
        } else if (outputSrt) {
            println(serializeSrt(lyrics))
        } else if (outputLrc) {
            println(serializeLrc(lyrics))
        } else {
            printTimeline(lyrics)
        }
    } catch (e: LrcException) {
        eprintln("解析失败: ${e.message}")
        exit(1)
    } catch (e: Exception) {
        eprintln("错误: ${e.message}")
        exit(1)
    }
}

// 打印时间轴：元信息 + 每行 mm:ss.cc  text
func printTimeline(lyrics: Lyrics): Unit {
    // 使用 bestTitle/bestArtist 展示文件名兜底元数据
    let title = lyrics.bestTitle()
    let artist = lyrics.bestArtist()
    if (!title.isEmpty()) {
        println("[ti] ${title}")
    }
    if (!artist.isEmpty()) {
        println("[ar] ${artist}")
    }
    if (!lyrics.meta.album.isEmpty()) {
        println("[al] ${lyrics.meta.album}")
    }
    if (lyrics.meta.offset != 0) {
        println("[offset] ${lyrics.meta.offset}")
    }
    println("---")
    for (line in lyrics.lines) {
        println("${formatLrcTime(line.start)}  ${line.text}")
    }
}

// 播放模拟：按时间推进，用 indexAt 二分定位当前行，原地刷新播放器界面。
// 展示歌词库核心能力——给定播放位置，O(log n) 定位当前应唱行。
//
// speed: 加速比。1 = 实时播放（播放进度与真实时间同步），
//        N = Nx 加速（每真实 1 秒推进播放进度 N 秒）。
// 计时基准为真实单调时钟：timeMs = realMs * speed，每帧从真实时钟重新计算，
// 避免 stepMs/speed 整数截断误差逐帧累积（speed=3/6/7/9 等非整除倍速）。
func playTimeline(lyrics: Lyrics, speed: Int64): Unit {
    let n = lyrics.lines.size
    if (n == 0) {
        println("（无歌词行）")
        return
    }
    let lastStart = lyrics.lines[n - 1].start
    let endMs = lastStart + 3000 // 末行 +3s 结束
    let frameIntervalMs = Int64(50) // 每帧间隔 50ms（约 20fps）
    var currentIdx = Int64(-2) // -2 = 未初始化，-1 = 未到首行
    let start = MonoTime.now() // 播放起始真实时间
    while (true) {
        // 从真实时钟计算播放进度，误差不累积
        let realMs = (MonoTime.now() - start).toMilliseconds()
        let timeMs = realMs * speed // 进度 = 真实时间 × 倍速
        if (timeMs > endMs) {
            break
        }
        let frameStart = MonoTime.now()
        let newIdx = match (lyrics.indexAt(timeMs)) {
            case Some(idx) => idx
            case None => Int64(-1)
        }
        if (newIdx != currentIdx) {
            currentIdx = newIdx
            // ANSI 清屏 + 光标回左上角
            print("\u{1B}[2J\u{1B}[H")
            println("播放进度: ${formatLrcTime(timeMs)} / ${formatLrcTime(endMs)}  (${speed}x)")
            println("")
            if (newIdx < 0) {
                // 未到首行
                println("  ▶ （等待第一行...）")
                let first = lyrics.lines[0]
                println("    ${formatLrcTime(first.start)}  ${first.text}")
            } else {
                // 前一行（预览）
                if (newIdx > 0) {
                    let prev = lyrics.lines[newIdx - 1]
                    println("    ${formatLrcTime(prev.start)}  ${prev.text}")
                }
                // 当前行（高亮）
                let curr = lyrics.lines[newIdx]
                println("  ▶ ${formatLrcTime(curr.start)}  ${curr.text}")
                // 后一行（预览）
                if (newIdx + 1 < n) {
                    let next = lyrics.lines[newIdx + 1]
                    println("    ${formatLrcTime(next.start)}  ${next.text}")
                }
            }
        }
        // 固定帧率：每帧间隔 frameIntervalMs，扣除循环体耗时后 sleep 剩余
        let frameCost = MonoTime.now() - frameStart
        let costMs = frameCost.toMilliseconds()
        let sleepMs = frameIntervalMs - costMs
        if (sleepMs > 0) {
            sleep(sleepMs * Duration.millisecond)
        }
    }
    // 播放结束
    print("\u{1B}[2J\u{1B}[H")
    println("播放结束，总时长: ${formatLrcTime(endMs)}")
}

func printUsage(): Unit {
    println("用法: lrc4cjcli <文件路径> [选项]")
    println("      lrc4cjcli --path-env <环境变量名> [选项]")
    println("      lrc4cjcli --stdin [选项]")
    println("  默认:         打印时间轴（一次性列出所有行）")
    println("  --play:       播放模拟（按时间推进，逐行高亮显示当前歌词）")
    println("  --speed N:    播放加速比，默认 1（实时播放），N=10 为 10x 加速")
    println("  --srt/-s:     输出 SRT 格式")
    println("  --lrc/-l:     输出 LRC 格式")
    println("  --plain/-p:   按纯文本解析（无时间轴）")
    println("  --stdin:      从标准输入读取（支持管道，规避路径编码问题）")
    println("  --path-env:   从环境变量读取文件路径（Windows 中文路径 workaround）")
}
