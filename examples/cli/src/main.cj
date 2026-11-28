// CLI 演示程序：链接 lrc4cj 动态库，读取歌词/字幕文件，
// 打印时间轴、播放模拟、互转格式或批量转换目录。
// 用法:
//   lrc4cjcli <文件路径> [选项]           单文件处理
//   lrc4cjcli --batch <目录> [选项]       批量转换目录
//   lrc4cjcli --stdin [选项]              从标准输入读取
//   lrc4cjcli --path-env <变量名> [选项]  从环境变量读取路径
//
// 输出编码（v0.6.0）：--encoding <名称>，写盘时生效，如 gbk / gb18030 / utf-16le。
// 默认 utf-8。不写盘（打印到终端）时不受影响。
// 输入编码（v0.7.0）：--input-encoding <名称|auto>，读盘时生效；auto 走自动检测。
// 默认不指定，沿用解析器原有的 UTF-8 校验 + GBK 回落行为。
package lrc4cjcli

import std.fs.*
import std.env.*
import std.time.*
import std.convert.*
import std.collection.*
import std.unicode.*
import lrc4cj.core.*
import lrc4cj.model.*
import lrc4cj.encoding.decodeText
import lrc4cj.encoding.decodeWithCharset
import lrc4cj.encoding.encodeText
import lrc4cj.id3.parseId3LyricsBytes

main(args: Array<String>) {
    var path = ""
    var fromStdin = false
    var outputSrt = false
    var outputLrc = false
    var plain = false
    var play = false
    var speed = Int64(1)
    // v0.5.0 新增：批量转换参数
    var batchDir = ""
    var outputDir = ""
    var outputFormat = "" // lrc/srt/vtt/json/csv/txt
    // v0.6.0 新增：输出编码（写盘时生效）
    var outputEncoding = "utf-8"
    // v0.7.0 新增：输入编码（读盘时生效），空串表示沿用解析器默认行为
    var inputEncoding = ""
    var i = 0
    while (i < args.size) {
        if (args[i] == "--path-env") {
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
        } else if (args[i] == "--batch") {
            // --batch <目录>：批量处理目录中的所有歌词/字幕文件
            if (i + 1 < args.size) {
                batchDir = args[i + 1]
                i += 2
            } else {
                eprintln("--batch 需要一个目录路径参数")
                exit(1)
            }
        } else if (args[i] == "--output-dir") {
            // --output-dir <目录>：输出到指定目录
            if (i + 1 < args.size) {
                outputDir = args[i + 1]
                i += 2
            } else {
                eprintln("--output-dir 需要一个目录路径参数")
                exit(1)
            }
        } else if (args[i] == "--format") {
            // --format <lrc|srt|vtt|json|csv|txt>：指定输出格式
            if (i + 1 < args.size) {
                outputFormat = args[i + 1]
                i += 2
            } else {
                eprintln("--format 需要一个格式参数")
                exit(1)
            }
        } else if (args[i] == "--encoding") {
            // --encoding <名称>：输出编码，仅写盘路径生效
            if (i + 1 < args.size) {
                outputEncoding = args[i + 1]
                i += 2
            } else {
                eprintln("--encoding 需要一个编码名参数（如 gbk / gb18030 / utf-16le）")
                exit(1)
            }
        } else if (args[i] == "--input-encoding") {
            // --input-encoding <名称|auto>：输入编码，仅读盘路径生效
            if (i + 1 < args.size) {
                inputEncoding = args[i + 1]
                i += 2
            } else {
                eprintln("--input-encoding 需要一个编码名参数（如 auto / utf-16le / big5 / shift_jis）")
                exit(1)
            }
        } else if (args[i] == "--stdin") {
            fromStdin = true
            i += 1
        } else if (path.isEmpty() && batchDir.isEmpty()) {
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
                    printUsage()
                    exit(0)
                case _ =>
                    eprintln("未知参数: ${args[i]}")
                    exit(1)
            }
            i += 1
        }
    }
    // 批量转换模式
    if (!batchDir.isEmpty()) {
        if (outputDir.isEmpty()) {
            eprintln("--batch 模式需要同时指定 --output-dir <目录>")
            exit(1)
        }
        if (outputFormat.isEmpty()) {
            // 未指定格式时，从 --srt/--lrc 推断
            if (outputSrt) {
                outputFormat = "srt"
            } else if (outputLrc) {
                outputFormat = "lrc"
            } else {
                eprintln("--batch 模式需要指定 --format <lrc|srt|vtt|json|csv|txt> 或 --srt/--lrc")
                exit(1)
            }
        }
        batchConvert(batchDir, outputDir, outputFormat, outputEncoding, inputEncoding)
        return
    }
    // 单文件模式
    if (!fromStdin && path.isEmpty()) {
        printUsage()
        exit(1)
    }
    try {
        let lyrics = if (fromStdin) {
            let text = match (getStdIn().readToEnd()) {
                case Some(t) => t
                case None =>
                    eprintln("标准输入读取失败")
                    exit(1)
            }
            if (text.contains("-->")) {
                SrtParser().parseText(text)
            } else if (plain) {
                LrcParser().parsePlain(text)
            } else {
                LrcParser().parseText(text)
            }
        } else {
            let bytes = File.readFrom(Path(path))
            parseInputBytes(bytes, path, inputEncoding, plain)
        }
        // 输出
        if (!outputDir.isEmpty()) {
            // 单文件输出到目录
            if (outputFormat.isEmpty()) {
                if (outputSrt) { outputFormat = "srt" }
                else if (outputLrc) { outputFormat = "lrc" }
                else { outputFormat = "lrc" }
            }
            let srcPath = if (fromStdin) { Path("stdin") } else { Path(path) }
            let outPath = Path(outputDir).join(srcPath.fileNameWithoutExtension + "." + outputFormat)
            let content = convertToFormat(lyrics, outputFormat)
            File.writeTo(outPath, encodeText(content, charsetName: outputEncoding))
            println("已输出: ${outPath}")
        } else if (play) {
            playTimeline(lyrics, speed)
        } else if (outputSrt) {
            println(serializeSrt(lyrics))
        } else if (outputLrc) {
            println(serializeLrc(lyrics))
        } else if (!outputFormat.isEmpty()) {
            println(convertToFormat(lyrics, outputFormat))
        } else {
            printTimeline(lyrics)
        }
    } catch (e: LrcException) {
        // 编码类错误已在 ParseError.message() 里带「编码错误:」前缀，不再叠加「解析失败」
        eprintln(match (e.error) {
            case ParseError.EncodingError(_, _) => e.message
            case _ => "解析失败: ${e.message}"
        })
        exit(1)
    } catch (e: Exception) {
        eprintln("错误: ${e.message}")
        exit(1)
    }
}

// 按 --input-encoding 解码并解析文件字节。
// inputEncoding 为空时沿用解析器默认（UTF-8 校验 + GBK 回落）与路径入口的文件名兜底元数据；
// 指定时先按名称（或 auto 自动检测）解码，再走 parseText 入口并传入 fileName 保持元数据对称。
func parseInputBytes(bytes: Array<UInt8>, path: String, inputEncoding: String, plain: Bool): Lyrics {
    let fileName = Path(path).fileName
    // MP3 内嵌歌词必须先于格式探测：USLT 正文里的 [mm:ss.xx] 会让二进制文件被误判成 LRC。
    if (Path(path).extensionName.toLower() == "mp3") {
        if (let Some(tagged) <- parseId3LyricsBytes(bytes)) {
            return tagged.lyrics
        }
    }
    let format = detectFormat(bytes)
    if (inputEncoding.isEmpty()) {
        return match (format) {
            case LyricFormat.Srt => SrtParser().parse(path)
            case LyricFormat.WebVtt => WebVttParser().parse(path)
            case LyricFormat.Ass => AssParser().parse(path)
            case LyricFormat.Smi => SmiParser().parse(path)
            case LyricFormat.Ttml => TtmlParser().parse(path)
            case _ =>
                if (plain) {
                    LrcParser().parsePlain(decodeText(bytes, fallbackGbk: true), fileName: fileName)
                } else {
                    LrcParser().parse(path)
                }
        }
    }
    let text = if (inputEncoding.toLower() == "auto") {
        decodeText(bytes, autoDetect: true)
    } else {
        decodeWithCharset(bytes, charsetName: inputEncoding)
    }
    return match (format) {
        case LyricFormat.Srt => SrtParser().parseText(text, fileName: fileName)
        case LyricFormat.WebVtt => WebVttParser().parseText(text, fileName: fileName)
        case LyricFormat.Ass => AssParser().parseText(text, fileName: fileName)
        case LyricFormat.Smi => SmiParser().parseText(text, fileName: fileName)
        case LyricFormat.Ttml => TtmlParser().parseText(text, fileName: fileName)
        case _ =>
            if (plain) {
                LrcParser().parsePlain(text, fileName: fileName)
            } else {
                LrcParser().parseText(text, fileName: fileName)
            }
    }
}

// 批量转换：递归扫描源目录中的歌词/字幕文件，转换为目标格式输出到目标目录。
func batchConvert(srcDir: String, dstDir: String, format: String, encoding: String, inputEncoding: String): Unit {
    let srcPath = Path(srcDir)
    let dstPath = Path(dstDir)
    if (!exists(srcPath)) {
        eprintln("源目录不存在: ${srcDir}")
        exit(1)
    }
    // 创建目标目录
    Directory.create(dstPath, recursive: true)
    // 用容器记录结果（Lambda 不能捕获 var 变量延迟调用）
    let successFiles = ArrayList<String>()
    let failFiles = ArrayList<String>()
    // 递归遍历源目录
    Directory.walk(srcPath, { fi: FileInfo =>
        let ext = fi.path.extensionName.toLower()
        if (ext == "lrc" || ext == "srt" || ext == "vtt" || ext == "ass" || ext == "ssa" ||
            ext == "smi" || ext == "ttml" || ext == "dfxp" || ext == "mp3") {
            // 解析文件
            try {
                let bytes = File.readFrom(fi.path)
                let lyrics = parseInputBytes(bytes, fi.path.toString(), inputEncoding, false)
                // 构造输出路径：保持文件名，更换扩展名
                let outName = fi.path.fileNameWithoutExtension + "." + format
                let outPath = dstPath.join(outName)
                let content = convertToFormat(lyrics, format)
                File.writeTo(outPath, encodeText(content, charsetName: encoding))
                println("✓ ${fi.path.fileName} → ${outName}")
                successFiles.add(fi.path.fileName)
            } catch (e: Exception) {
                eprintln("✗ ${fi.path.fileName}: ${e.message}")
                failFiles.add(fi.path.fileName)
            }
        }
        true // 继续遍历
    })
    println("---")
    println("成功: ${successFiles.size}, 失败: ${failFiles.size}")
}

// 将 Lyrics 转换为指定格式的字符串。
func convertToFormat(lyrics: Lyrics, format: String): String {
    match (format) {
        case "lrc" => serializeLrc(lyrics)
        case "srt" => serializeSrt(lyrics)
        case "vtt" => serializeWebVtt(lyrics)
        case "json" => exportJson(lyrics)
        case "csv" => exportCsv(lyrics)
        case "txt" => exportPlainText(lyrics)
        case _ =>
            eprintln("不支持的格式: ${format}（支持 lrc/srt/vtt/json/csv/txt）")
            exit(1)
    }
}

// 打印时间轴：元信息 + 每行 mm:ss.cc  text
func printTimeline(lyrics: Lyrics): Unit {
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
func playTimeline(lyrics: Lyrics, speed: Int64): Unit {
    let n = lyrics.lines.size
    if (n == 0) {
        println("（无歌词行）")
        return
    }
    let lastStart = lyrics.lines[n - 1].start
    let endMs = lastStart + 3000
    let frameIntervalMs = Int64(50)
    var currentIdx = Int64(-2)
    let start = MonoTime.now()
    while (true) {
        let realMs = (MonoTime.now() - start).toMilliseconds()
        let timeMs = realMs * speed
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
            print("\u{1B}[2J\u{1B}[H")
            println("播放进度: ${formatLrcTime(timeMs)} / ${formatLrcTime(endMs)}  (${speed}x)")
            println("")
            if (newIdx < 0) {
                println("  ▶ （等待第一行...）")
                let first = lyrics.lines[0]
                println("    ${formatLrcTime(first.start)}  ${first.text}")
            } else {
                if (newIdx > 0) {
                    let prev = lyrics.lines[newIdx - 1]
                    println("    ${formatLrcTime(prev.start)}  ${prev.text}")
                }
                let curr = lyrics.lines[newIdx]
                println("  ▶ ${formatLrcTime(curr.start)}  ${curr.text}")
                if (newIdx + 1 < n) {
                    let next = lyrics.lines[newIdx + 1]
                    println("    ${formatLrcTime(next.start)}  ${next.text}")
                }
            }
        }
        let frameCost = MonoTime.now() - frameStart
        let costMs = frameCost.toMilliseconds()
        let sleepMs = frameIntervalMs - costMs
        if (sleepMs > 0) {
            sleep(sleepMs * Duration.millisecond)
        }
    }
    print("\u{1B}[2J\u{1B}[H")
    println("播放结束，总时长: ${formatLrcTime(endMs)}")
}

func printUsage(): Unit {
    println("用法:")
    println("  lrc4cjcli <文件路径> [选项]           单文件处理")
    println("  lrc4cjcli --batch <目录> [选项]       批量转换目录")
    println("  lrc4cjcli --stdin [选项]              从标准输入读取")
    println("  lrc4cjcli --path-env <变量名> [选项]  从环境变量读取路径")
    println("")
    println("选项:")
    println("  默认:         打印时间轴（一次性列出所有行）")
    println("  --play:       播放模拟（按时间推进，逐行高亮显示当前歌词）")
    println("  --speed N:    播放加速比，默认 1（实时播放），N=10 为 10x 加速")
    println("  --srt/-s:     输出 SRT 格式")
    println("  --lrc/-l:     输出 LRC 格式")
    println("  --plain/-p:   按纯文本解析（无时间轴）")
    println("  --stdin:      从标准输入读取（支持管道，规避路径编码问题）")
    println("  --path-env:   从环境变量读取文件路径（Windows 中文路径 workaround）")
    println("")
    println("批量转换选项 (v0.5.0 新增):")
    println("  --batch <目录>:       批量处理目录中的所有歌词/字幕文件（递归扫描）")
    println("  --output-dir <目录>:  输出到指定目录")
    println("  --format <格式>:      指定输出格式 (lrc/srt/vtt/json/csv/txt)")
    println("  --encoding <名称>:    输出编码 (utf-8/gbk/gb18030/utf-16le/big5/shift_jis)，写盘时生效")
    println("  --input-encoding <名称|auto>: 输入编码，读盘时生效；auto 自动检测 (UTF-16/Big5/Shift_JIS 等)")
    println("")
    println("示例:")
    println("  lrc4cjcli song.lrc --srt              # LRC 转 SRT，输出到 stdout")
    println("  lrc4cjcli song.lrc --format json      # 输出 JSON 格式")
    println("  lrc4cjcli --batch ./lyrics --output-dir ./out --format srt  # 批量转 SRT")
    println("  lrc4cjcli --batch ./lyrics --output-dir ./out --format json # 批量转 JSON")
}
