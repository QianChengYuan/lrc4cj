# lrc4cj

> 仓颉语言（Cangjie）的 LRC / SRT 歌词与字幕解析库。

[![CI](https://github.com/QianChengYuan/lrc4cj/actions/workflows/ci.yml/badge.svg)](https://github.com/QianChengYuan/lrc4cj/actions/workflows/ci.yml)

**当前版本：v0.12.0**（已发布中心仓 v0.1.0 ～ v0.10.0；v0.11.0、v0.12.0 待发布）| 仓颉 SDK 1.1.0 LTS

`最新发布` **v0.12.0（待发布）** · 2026-11-30 · [变更记录](docs/CHANGELOG.md)

一个用最小格式代价跑通仓颉 **包组织、struct/enum/class、match 模式匹配、Option 错误处理、cjpm test 单元测试** 全链路的三方库。以**动态库**形态发布，附带 CLI 演示程序与 API 示例集（均位于 [`examples/`](examples)）。

## 特性

- 基础 LRC（行级时间轴）
- 增强 LRC（逐字时间轴 / 卡拉OK，`<mm:ss.xx>字` 标记）
- 元数据标签：`[ti]` `[ar]` `[al]` `[by]` `[offset]` `[length]`，其余写入 `extra`
- **文件名兜底元数据**：无 `[ti]` `[ar]` 标签时从文件名推断歌名/歌手（`bestTitle()` / `bestArtist()`），支持剥离音轨序号前缀（`stripTrackNumber`）
- 无时间轴的纯文本歌词（plain 模式）
- SRT 字幕格式（读写）
- **WebVTT 字幕格式**（读写）：`WebVttParser` / `serializeWebVtt`，支持 NOTE 块跳过、省略小时格式
- LRC ↔ SRT ↔ WebVTT 互转
- 播放器热路径二分定位 `Lyrics.indexAt(timeMs)`，O(log n)
- **GBK / GB18030 解码**：UTF-8 校验失败自动回落（集成 charset4cj）
- **编码输出**：`encodeText(text, charsetName!)` 按任意 charset4cj 编码产出字节流（gbk / gb18030 / utf-16le / big5 / shift_jis …）；`serializeBytes(...)` 一步得到「指定格式 + 指定编码」的可写盘字节
- **CLI 输出编码**：`--encoding gbk` 让转换结果直接落成 GBK 文件（老车机 / 老播放器友好）
- BOM 嗅探 + UTF-8 校验；解析器 `parse` 自动检测 UTF-16/Big5/Shift_JIS 等输入编码，`decodeText` 严格模式仍对 UTF-16 BOM 报错并给出转码指引
- **容错解析**：无小数时间标签 `[00:01]`、负时间截断为 0、秒数 ≥60 按数值计算、时间重叠保留所有行
- **错误位置信息**：`ParseError` 携带 `ErrorPosition`（行号、列号、字节偏移）
- **歌词编辑 API**：`LyricsEditor` 链式编辑（增删改行 / 合并 / 拆分 / 偏移 / 缩放 / 排序 / 去重）
- **Builder 模式**：`LyricsBuilder` 链式构造 Lyrics
- **JSON / CSV / 纯文本导出**：`exportJson` / `exportCsv` / `exportPlainText`
- **流式解析**：`parseLrcStream` / `parseSrtStream` / `parseWebVttStream` 逐行回调；LRC 为 O(单行缓冲)，SRT/WebVTT 为 O(单个字幕块)；v0.12.0 新增 `parseAssStream` / `parseSmiStream` / `parseTtmlStream`
- **逐字定位**：`Lyrics.locateWord(timeMs)` 返回行索引+字索引，`currentWord()` 便捷获取当前字
- **播放器同步器**：`LyricsSynchronizer` 封装行/字变化检测与事件回调（`onLineChange` / `onWordChange`）
- **双语歌词配对**：`pairBilingual()` 将同时间戳行配对为原文+翻译，`extractTranslations()` 提取翻译
- **ASS/SSA 基础解析**：`AssParser` 解析 ASS/SSA 字幕，保留样式标签
- **SMI / TTML 解析**（v0.8.0）：`SmiParser`（SAMI，`<SYNC Start=毫秒>`）/ `TtmlParser`（TTML/DFXP，支持时钟、裸秒、偏移与帧时间；v0.9.3 起解析 `<span begin>` 逐字时间、`x-translation` 译文与 `amll:meta` 元数据）；解析-only，不支持序列化
- **MP3 内嵌歌词**（v0.8.0）：`parseId3Lyrics` / `parseId3LyricsBytes` 读取 ID3v2.2/2.3/2.4 的 USLT/ULT 帧（Latin-1 / UTF-16 / UTF-8），CLI 与 `--batch` 对 `.mp3` 自动提取；只读不改标签
- **ID3 SYLT 同步歌词**（v0.12.0）：`parseId3Sylt` / `parseId3SyltBytes` 读取 SYLT（v2.2 为 SLT）逐条 [文本 + 时间戳]，毫秒格式直接生成带 start 的 `Lyrics`
- **插件化注册表**（v0.9.0）：`ParserRegistry` / `SerializerRegistry` 可按格式注册或覆盖解析器与序列化器，并维护扩展名映射；内置实现默认注册，线程安全
- **行结束时间**（v0.10.0）：`LyricLine.end` 记录字幕结束时间（`durationMs()`），SRT/VTT/ASS/SMI/TTML 解析填充；LRC 无结束时间保持 -1；序列化优先使用真实结束时间，缺失时回落下一行起点/默认时长
- **严格模式**（v0.10.0）：各解析器 `parseText(..., strict: true)` 对无法解析的时间戳或坏行抛 `LrcException`（带 `ErrorPosition` 行号/字节偏移），默认宽松模式行为不变；v0.11.0 起 `parse(path, strict: true)` 同样可用
- **编码置信度**（v0.11.0）：`analyzeEncoding(bytes)` 返回 `EncodingGuess`（最优编码 + 0~1 置信度 + 候选列表），`detectEncoding` 保持原样
- **异步解析**（v0.9.0）：`parseAsync` / `parseTextAsync` / `parseBatchAsync` / `waitAll` 基于 `spawn` + `Future`，把阻塞 IO 与解析放到独立仓颉线程；v0.9.3 新增 `parseAsyncWith` / `parseBatchAsyncWith` 注入自定义 `ParserRegistry`
- **CLI 批量转换**（v0.5.0）：`--batch <目录> --output-dir <目录> --format <lrc|srt|vtt|json|csv|txt>` 递归扫描批量转换
- **自动编码检测**（v0.7.0）：`detectEncoding` / `decodeText(data, autoDetect: true)`，BOM + UTF-8 校验 + UTF-16 NUL 特征 + 统计打分
- **输入编码扩展**（v0.7.0）：`decodeWithCharset` 支持 UTF-16LE/BE（自动剥 BOM）、Big5、Shift_JIS、GBK 等 charset4cj 注册编码；CLI `--input-encoding <名称|auto>`

## 快速开始

引入依赖：

```toml
# 你的工程 cjpm.toml

# 方式一：中心仓依赖（推荐）
[dependencies]
  lrc4cj = "0.7.0"

# 方式二：本地路径依赖（开发期）
[dependencies]
  lrc4cj = { path = "../lrc4cj" }

# 方式三：git 依赖（直接引用 GitCode 仓库）
[dependencies]
  lrc4cj = { git = "https://gitcode.com/yuan_1992/lrc4cj.git", branch = "master" }
```

## 最小实现

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let text = "[ti:示例]\n[ar:歌手]\n[00:12.46]第一行歌词\n[00:16.28]第二行歌词"
    let lyrics = LrcParser().parseText(text)
    println("歌名: ${lyrics.meta.title}")
    for (line in lyrics.lines) {
        println("${formatLrcTime(line.start)}  ${line.text}")
    }
    // 当前播放到 13s 时应高亮第几行
    match (lyrics.indexAt(13000)) {
        case Some(i) => println("当前行: ${i}")
        case None    => println("尚未开始")
    }
}
```


## 支持的格式矩阵

| 格式 | 解析 | 序列化 | 备注 |
|---|---|---|---|
| LRC（行级） | ✅ | ✅ | 多标签并列展开为多行 |
| 增强 LRC（逐字） | ✅ | ✅ | `<mm:ss.xx>字` 标记 |
| SRT | ✅ | ✅ | 序号缺失/不连续容错；结束时间在解析侧丢弃，序列化时估算 |
| WebVTT | ✅ | ✅ | `WebVttParser` / `serializeWebVtt`，NOTE/STYLE 跳过 |
| ASS / SSA | ✅ | — | `AssParser`，样式标签原样保留；暂无序列化 |
| SMI / SAMI | ✅（v0.8.0） | — | `SmiParser`，`<SYNC Start=毫秒>`；暂无序列化 |
| TTML / DFXP | ✅（v0.8.0） | — | `TtmlParser`，begin 支持时钟/裸秒/偏移/帧；v0.9.3 起支持逐字 `<span begin>`、译文与 `amll:meta`；暂无序列化 |
| MP3 内嵌（ID3v2） | ✅（v0.8.0） | — | `parseId3Lyrics`，读取 USLT/ULT 帧后按文本内容分派解析 |
| plain 文本 | ✅ | — | `LrcParser().parsePlain(text)`，时间轴置 0 |

## 编码支持

| 编码 | 支持 | 说明 |
|---|---|---|
| UTF-8（无 BOM） | ✅ | 默认 |
| UTF-8（带 BOM） | ✅ | 自动剥离 |
| GBK / GB18030 | ✅ | UTF-8 校验失败自动回落（`fallbackGbk: true`），集成 charset4cj |
| UTF-16LE / UTF-16BE | ✅（v0.7.0） | 带 BOM 直接识别；无 BOM 按 NUL 占比启发式；`decodeWithCharset` 自动剥 BOM |
| Big5 / Shift_JIS | ✅（v0.7.0） | `decodeWithCharset` 或 `autoDetect` 统计打分；显式指定最可靠 |
| 其他 charset4cj 编码 | ✅（v0.7.0） | `decodeWithCharset(data, charsetName: ...)` 直通注册名 |

严格模式（`decodeText` 默认）对 UTF-16 BOM 仍报错，保持 v0.6.0 行为；需新能力时传 `autoDetect: true`。
统计打分为启发式，平局时优先 GB18030；结果不符请用 `decodeWithCharset` 显式指定。

以上是**输入**侧。**输出**侧（v0.6.0）由 `encodeText` / `serializeBytes` / CLI `--encoding` 指定，可选任意 charset4cj 编码：

| 输出编码 | 示例 | 说明 |
|---|---|---|
| UTF-8 | `--encoding utf-8`（默认） | 不写 BOM |
| GBK / GB18030 | `--encoding gbk` | 老播放器 / 车机常用 |
| UTF-16LE / BE | `--encoding utf-16le` | 不写 BOM，需要 BOM 时自行前置 |
| Big5 / Shift_JIS | `--encoding big5` | 繁体中文 / 日文 |

## API 概览

| 包 | 关键导出 |
|---|---|
| `lrc4cj.model` | `LyricWord` `LyricLine` `LyricMeta` `Lyrics` `ParseError` `LrcException` `ErrorPosition` `FileNameOrder` `FileNameGuess` `parseFileName` `NoPosition` |
| `lrc4cj.encoding` | `BomKind` `detectBom` `decodeText` `decodeGbk` `decodeWithCharset` `DetectedEncoding` `detectEncoding` `detectedEncodingName` `encodeText` |
| `lrc4cj.core` | `parseTimestamp` `parseSrtTime` `formatLrcTime` `formatSrtTime` `detectFormat` `LyricFormat` `LrcParser` `SrtParser` `WebVttParser` `AssParser` `SmiParser` `TtmlParser` `serializeLrc` `serializeSrt` `serializeBytes` `lrcToSrt` `srtToLrc` `DocumentParser` |
| `lrc4cj.id3` | `parseId3Lyrics` `parseId3LyricsBytes` `Id3Lyrics`（v0.8.0 新增） |
| `lrc4cj.plugin` | `ParserRegistry` `SerializerRegistry`（v0.9.0 新增） |
| `lrc4cj.async` | `parseAsync` `parseTextAsync` `parseBatchAsync` `waitAll` `parseAsyncWith` `parseBatchAsyncWith`（v0.9.0 新增，v0.9.3 补注入入口） |
| `lrc4cj.sync` | `locateIndex` |

> 完整 API 签名与使用示例见 [docs/API.md](docs/API.md)。

## 时间解析的厘秒/毫秒陷阱

`[00:12.46]` 的 `.46` 是**厘秒**（460ms），`[00:12.460]` 的 `.460` 才是毫秒。本库对小数位做归一化：2 位 ×10、3 位 ×1、1 位 ×100。这是 LRC 解析最经典的 bug，已被单元测试锁定。

## offset 语义

- 解析时自动应用 `[offset:N]`（毫秒，可为负），行时间与逐字时间均 `+= offset`，负值截断为 0。
- `serializeLrc` 写回**原始时间**（行/词时间减去 `N`）并保留 `[offset:N]` 标签，`parse → serializeLrc → parse` 时间不变（v0.9.1 修复）。
- `Lyrics.meta.offset` 保留原始 offset 值供校准。
- `LyricsBuilder.offset(N).build()` 与解析语义一致：把 `N` 加到所有行/逐字时间上。
- `Lyrics.applyOffset(deltaMs)` 返回对当前行（含逐字时间）再平移 `deltaMs` 的新列表（不修改原 `lines`，负值截断 0）。

## 项目结构

```
lrc4cj/                              # 动态库项目根目录
├── cjpm.toml                        # output-type = "dynamic" + 制品包元数据
├── LICENSE                          # MulanPSL-2.0
├── README.md                        # 项目说明
├── docs/                            # 文档
│   ├── API.md                       #   完整 API 参考 + 使用示例
│   └── BUILD.md                     #   构建运行指南 + FAQ
├── src/
│   ├── lib.cj                       # 根包占位（package lrc4cj）
│   ├── model/                       # 数据模型与错误定义
│   │   ├── types.cj                 #   LyricWord / LyricLine / LyricMeta / Lyrics（bestTitle/bestArtist）
│   │   ├── errors.cj                #   ParseError / LrcException / ErrorPosition
│   │   └── filename.cj              #   FileNameOrder / FileNameGuess / parseFileName
│   ├── encoding/                    # BOM 探测 + UTF-8 校验 + GBK 回落 + 自动检测 + 编码输入输出
│   │   └── encoding.cj              #   detectBom / decodeText / decodeGbk / decodeWithCharset /
│   │                                #   detectEncoding / DetectedEncoding / encodeText
│   ├── core/                        # 时间解析 / 格式探测 / 各格式解析与序列化
│   │   ├── timestamp.cj             #   parseTimestamp / parseSrtTime / formatLrcTime / formatSrtTime
│   │   ├── detect.cj                #   detectFormat / LyricFormat / DocumentParser
│   │   ├── parser_lrc.cj            #   LrcParser
│   │   ├── parser_srt.cj            #   SrtParser
│   │   ├── parser_vtt.cj            #   WebVttParser
│   │   ├── parser_ass.cj            #   AssParser
│   │   ├── parser_smi.cj            #   SmiParser（v0.8.0）
│   │   ├── parser_ttml.cj           #   TtmlParser / parseTtmlTime（v0.8.0）
│   │   ├── html_text.cj             #   SMI/TTML 共用标记工具（v0.8.0）
│   │   ├── serializer.cj            #   serializeLrc / serializeSrt / lrcToSrt / srtToLrc
│   │   └── serialize_bytes.cj       #   serializeBytes（格式 + 编码 → 字节，v0.6.0）
│   ├── id3/                         # MP3 内嵌歌词（ID3v2 USLT/ULT，v0.8.0）
│   │   └── id3.cj                   #   parseId3Lyrics / parseId3LyricsBytes / Id3Lyrics
│   ├── plugin/                      # 插件化注册表（v0.9.0）
│   │   └── plugin.cj                #   ParserRegistry / SerializerRegistry
│   ├── async/                       # 异步解析（v0.9.0）
│   │   └── async.cj                 #   parseAsync / parseTextAsync / parseBatchAsync / waitAll
│   ├── sync/                        # 二分查找定位器
│   │   └── locator.cj               #   locateIndex
│   └── test/                        # 单元测试（package lrc4cj.test，扁平结构）
│       ├── helpers.cj               #   测试公共工具（定位 testcase 目录）
│       ├── timestamp_test.cj        #   时间解析测试（13 例）
│       ├── parser_lrc_test.cj       #   LRC 解析测试（19 例）
│       ├── parser_srt_test.cj       #   SRT 解析测试（10 例）
│       ├── locator_test.cj          #   定位器测试（6 例）
│       ├── encoding_test.cj         #   编码解码测试（10 例）
│       ├── encoding_input_test.cj   #   输入编码检测 / UTF-16 / Big5 / Shift_JIS 测试（29 例）
│       ├── parser_smi_ttml_test.cj  #   SMI / TTML 解析测试（15 例，v0.8.0）
│       ├── id3_test.cj              #   ID3v2.2/2.3/2.4 内嵌歌词测试（9 例，v0.8.0）
│       ├── plugin_test.cj           #   插件注册表测试（9 例，v0.9.0）
│       ├── async_test.cj            #   异步解析测试（4 例，v0.9.0）
│       ├── filename_test.cj         #   文件名兜底测试（24 例，含音轨序号剥离 10 例）
│       ├── v0100_test.cj           #   行结束时间 / 严格模式测试（20 例，v0.10.0）
│       └── fixture_test.cj          #   真实样本端到端测试（11 例）
├── testcase/                        # 测试素材（27 个样本文件 + README.md）
└── examples/                        # 示例 workspace（api 示例 + cli 程序）
    ├── cjpm.toml                    # [workspace] members = ["api", "cli"]
    ├── api/                         # API 使用示例集（9 个示例）
    │   ├── cjpm.toml                # executable，依赖 lrc4cj
    │   └── src/
    │       ├── main.cj              # 入口分发（按编号/名称选择示例）
    │       ├── basic_parse.cj       # 示例 1：基本解析
    │       ├── play_locate.cj       # 示例 2：播放定位
    │       ├── convert.cj           # 示例 3：LRC↔SRT 互转
    │       ├── enhanced.cj          # 示例 4：增强 LRC
    │       ├── plain.cj             # 示例 5：plain 模式
    │       ├── error_handle.cj      # 示例 6：错误处理
    │       ├── offset.cj            # 示例 7：offset 校准
    │       ├── encoding.cj          # 示例 8：编码探测
    │       └── detect.cj            # 示例 9：格式探测
    └── cli/                         # CLI 演示程序
        ├── cjpm.toml                # executable，依赖 lrc4cj
        └── src/
            └── main.cj              # CLI 入口（含 --play --speed 播放模拟）
```

## 构建 / 测试 / 运行

> 详细指南见 [docs/BUILD.md](docs/BUILD.md)。

```bash
# 1. 构建动态库
cjpm build                       # 在 lrc4cj/ 下，生成 target/release/*.dll

# 2. 运行单元测试（338 例）
cjpm test                        # 在 lrc4cj/ 下

# 3. 构建并运行 CLI（在 examples/cli/ 下）
cjpm build                       # 链接 lrc4cj 动态库
cjpm run --run-args "../../testcase/sample.lrc"               # 打印时间轴
cjpm run --run-args "../../testcase/sample.lrc --play"        # 播放模拟（1x 实时）
cjpm run --run-args "../../testcase/sample.lrc --play --speed 10"  # 10x 加速播放
cjpm run --run-args "../../testcase/sample.lrc --srt"         # 转 SRT
cjpm run --run-args "../../testcase/sample.srt --lrc"         # 转 LRC

# 4. 构建并运行 API 示例（在 examples/api/ 下）
cjpm build
cjpm run --run-args "1"          # 示例 1：基本解析
cjpm run --run-args "2"          # 示例 2：播放定位
cjpm run --run-args "3"          # 示例 3：LRC↔SRT 互转
# ... 或用名称：basic / play / convert / enhanced / plain / error / offset / encoding / detect
```

## CLI 用法

```
用法: lrc4cjcli <文件路径> [选项]
      lrc4cjcli --path-env <环境变量名> [选项]
      lrc4cjcli --stdin [选项]
  默认:         打印时间轴（一次性列出所有行）
  --play:       播放模拟（按时间推进，逐行高亮显示当前歌词）
  --speed N:    播放加速比，默认 1（实时播放），N=10 为 10x 加速
  --srt/-s:     输出 SRT 格式
  --lrc/-l:     输出 LRC 格式
  --plain/-p:   按纯文本解析（无时间轴）
  --stdin:      从标准输入读取（支持管道，规避路径编码问题）
  --path-env:   从环境变量读取文件路径（Windows 中文路径 workaround）
  --encoding:   输出编码，写盘时生效（utf-8/gbk/gb18030/utf-16le/big5/shift_jis…），默认 utf-8
  --input-encoding <名称|auto>: 输入编码，读盘时生效；auto 自动检测（UTF-16/Big5/Shift_JIS 等）
```

## Windows 中文路径限制

**库本身完全支持中文路径**，限制仅在命令行参数传递层
（Windows CRT argv 使用 ANSI 代码页）。

如遇 `Invalid utf8 byte sequence`，请改用以下任一方式：
1. `Get-Content "中文.lrc" -Raw | lrc4cjcli --stdin`
2. `$env:LRC4CJ_FILE="..."; lrc4cjcli --path-env LRC4CJ_FILE`
3. 开启系统级 UTF-8（Beta 选项）后重启

注：`chcp 65001` 无效 —— 它只改控制台输出代码页，不影响 CRT argv。

## 变更记录

### v0.12.0（待发布）
- **新增** ASS/SMI/TTML 流式解析：`parseAssStream` / `parseSmiStream` / `parseTtmlStream`
- **新增** ID3 SYLT 同步歌词读取：`parseId3Sylt` / `parseId3SyltBytes`（SYLT/SLT 帧）
- **CI** GitHub Actions 增加 cjlint 报告步骤（不阻塞构建）
- **测试** 新增 `v012_test.cj` 9 例，329 → 338

### v0.11.0（待发布）
`n- **新增** `parse(path, strict: true)`：六个解析器文件入口直接支持严格模式
- **新增** `analyzeEncoding` / `EncodingGuess` / `EncodingCandidate`：编码检测置信度与候选列表
- **测试** 新增 `v011_test.cj` 7 例，322 → 329
`n### v0.10.0（2026-11-29）

- **新增** `LyricLine.end` 与 `durationMs()`；六种字幕解析器填充结束时间（SMI 取下一 SYNC、TTML 取 end/dur、ASS 识别 End 字段），SRT/VTT 序列化优先真实时长
- **新增** 严格模式：`parseText(..., strict: true)` 抛 `LrcException`，带行号/字节偏移；默认宽松模式不变
- **修复** ASS 时间小数位容错：3 位小数按毫秒解析（原按厘秒放大 10 倍）
- **测试** 新增 `v0100_test.cj` 20 例，302 → 322

### v0.9.3

- **新增** TTML 逐字时间：行内 `<span begin="...">` 转为 `LyricWord`，得到增强歌词；`ttm:role="x-translation"` 译文以换行附在行文本后，不再与原文混排
- **新增** `amll:meta` 元数据映射：`musicName` / `artists` / `album` 补全 `meta.title` / `meta.artist` / `meta.album`（Apple Music / AMLL 导出文件不再丢标题与歌手）
- **优化** LRC 序列化保留毫秒：非整十毫秒输出三位（`[00:15.525]`），真实文件往返由 41 行时间偏移降为 0
- **修复** WebVTT 块内多条时间行 / 正文含 `-->` 时整块丢弃；批量与流式统一按「两侧都能解析成时间」切分 cue
- **修复** ID3 USLT 只取首个帧：跳过空歌词帧；支持标签级与 v2.4 帧级 unsynchronisation
- **新增** `parseAsyncWith` / `parseBatchAsyncWith`：异步入口可注入自定义 `ParserRegistry`
- **测试** 新增 `v093_test.cj` 10 例，292 → 302；真实 AMLL TTML 解析出 137 / 602 个逐字时间

### v0.9.2

- **修复** TTML 裸秒 `begin`（如 Apple Music / AMLL 的 `begin="1.278"`）被丢弃；真实 AMLL 文件行数由 6/18、53/78 恢复为 18/18、78/78
- **测试** 新增 `bareSecondsBegin` 用例，291 → 292

### v0.9.1

- **修复** LRC `[offset]` 序列化往返：写回原始时间并保留标签，`parse → serialize → parse` 不再二次平移
- **修复** 增强 LRC 序列化丢失 `<time>` 之前的普通文本前缀；`words` 与 `text` 失配时退化为纯文本
- **修复** `Lyrics` 缓存 `starts` 与公开可变 `lines` 不一致导致的定位错误/越界崩溃；构造改为复制列表
- **修复** WebVTT 头与首条 cue 同块时首块被吞（普通与流式）
- **修复** 六个解析器 `parse` 未启用自动编码检测，UTF-16/Big5/Shift_JIS 文件被 `detectFormat` 识别后仍解析失败
- **修复** `LyricsEditor` 共享 `meta` 引用污染原对象、编辑后丢失文件名兜底
- **修复** 同步器跨行切换时漏发 `onWordChange`
- **修复** `LyricsBuilder.offset()` 只写标签不平移时间
- **修复** 编辑器的文本/时间修改、合并/拆分后 `words` 与 `text` 失配
- **修复** `parseFileName` 把 `"Mr. Blue Sky"` 截成 `"Mr"`；`detectFormat` 支持无小数 LRC
- **修复** ID3 帧越过标签边界；`exportJson` 输出 `extra` 与逐字 `words`；`extra` 序列化顺序稳定
- **优化** SRT/WebVTT 流式解析改为逐块处理（内存 O(单块)）
- 测试数量：274 → 291（新增 `regression_test.cj` 17 例）
- 文档订正：`scaleTime` 方向、Editor 不可变性、UTF-16 解析行为、流式内存契约、子包清单

### v0.9.0

- **新增** 插件化注册表：`ParserRegistry`（格式 → 解析器、扩展名 → 格式）/ `SerializerRegistry`（格式 → 序列化器），支持注册与覆盖；内置 6 种解析器与 3 种序列化器默认注册，读写由 `Mutex` 保护
- **新增** `LyricFormat` 实现 `ToString`（`LRC` / `SRT` / `WebVTT` / `ASS/SSA` / `SMI/SAMI` / `TTML/DFXP` / `Unknown`）
- **新增** 异步解析：`parseAsync` / `parseTextAsync` / `parseBatchAsync` / `waitAll`，基于 `spawn` + `Future`
- 测试数量：261 → 274（新增 `plugin_test.cj` 9 例、`async_test.cj` 4 例）

### v0.8.0

- **新增** SMI / SAMI 解析：`SmiParser`，`<SYNC Start=毫秒>` 时间轴、`<TITLE>` 元数据、`<br>` 与实体处理
- **新增** TTML / DFXP 解析：`TtmlParser`，`begin` 支持时钟（`HH:MM:SS.mmm` / `MM:SS.mmm`）、偏移（`1.5s` / `1500ms` / `1m30s`）与帧（`10f`，按 `ttp:frameRate`，缺省 30fps）
- **新增** `LyricFormat.Smi` / `.Ttml`；`detectFormat` 自动识别，CLI 单文件与 `--batch` 均支持读取
- **说明** 两种格式均为解析-only，`serializeBytes` 对其抛 `UnsupportedFormat`
- **新增** ID3v2 内嵌歌词：`parseId3Lyrics` / `parseId3LyricsBytes`（v2.2/2.3/2.4，USLT/ULT，Latin-1/UTF-16/UTF-8）；CLI 对 `.mp3` 自动提取
- **优化** `normalizeLineEndings` 对 LF-only 输入直接返回原串，避免两次全量拷贝
- 测试数量：237 → 261（新增 `parser_smi_ttml_test.cj` 15 例、`id3_test.cj` 9 例）

### v0.7.0

- **新增** 自动编码检测：`DetectedEncoding` / `detectEncoding(data)` / `detectedEncodingName(e)`，BOM + UTF-8 校验 + UTF-16 NUL 特征 + 替换符统计打分
- **新增** 输入侧通用解码：`decodeWithCharset(data, charsetName!)`，支持 UTF-16LE/BE（自动剥 BOM）、Big5、Shift_JIS、GBK 等 charset4cj 注册编码
- **新增** `decodeText(data, autoDetect: true)`，默认 false 保持 v0.6.0 严格行为完全兼容
- **新增** CLI `--input-encoding <名称|auto>`，单文件与 `--batch` 批量模式均支持；`detectFormat` 同步支持 UTF-16/Big5/Shift_JIS 文件探测
- **新增** GitCode CI（`.gitcode/workflows/ci.yml`）：Linux 托管池 + Windows 自托管 Runner 双矩阵
- 测试数量：208 → 237（新增 `encoding_input_test.cj` 29 例）

### v0.6.0（2026-10-16）

- **新增** 输出编码：`encodeText(text, charsetName!)`，按 charset4cj 注册名输出字节流（utf-8 / gbk / gb18030 / utf-16le / big5 / shift_jis 等 40+ 种），输出不含 BOM
- **新增** 字节级序列化：`serializeBytes(lyrics, format!, outputEncoding!)`，一步得到「指定格式 + 指定编码」的可写盘字节流
- **新增** CLI `--encoding <名称>`：单文件与 `--batch` 写盘时按指定编码输出，默认 utf-8；仅打印到终端或 `--play` 时不受影响
- **变更** `examples/` 的 `lrc4cj` 依赖改为路径依赖，示例随工作区最新代码构建
- **测试** SRT 样式标签（`<b>`/`<i>`/`<u>`/`<font>`）解析与序列化回归锁定；测试数量 188 → 208（新增 `encoding_output_test.cj`）

### v0.5.0

- **新增** CLI 批量转换：`--batch <目录> --output-dir <目录> --format <lrc|srt|vtt|json|csv|txt>` 递归扫描批量转换
- **新增** CLI `--format` 参数：支持 lrc/srt/vtt/json/csv/txt 六种输出格式
- **新增** CLI `--output-dir` 参数：单文件或批量模式均支持输出到指定目录
- **新增** 英文文档：`README.en.md`
- **新增** 贡献指南：`CONTRIBUTING.md`
- **新增** 覆盖率报告：行覆盖 ~77%，分支覆盖 ~94%，函数覆盖 ~87%
- **决策** `output-type` 评估结论：维持 `dynamic`（库体积小，DLL 成本可忽略）
- 测试数量：188（不变，本版无新库 API）

### v0.4.0

- **新增** 逐字定位：`Lyrics.locateWord(timeMs)` 返回 `WordPosition`（行索引+字索引），`currentWord()` 便捷获取当前字
- **新增** 播放器同步器：`LyricsSynchronizer` 封装行/字变化检测与事件回调（`onLineChange` / `onWordChange` / `update` / `reset`）
- **新增** 双语歌词配对：`pairBilingual()` / `extractTranslations()` / `BilingualPair`
- **新增** ASS/SSA 基础解析：`AssParser` / `LyricFormat.Ass`，保留样式标签
- **新增** 模糊测试与属性测试：随机输入不崩溃、解析/序列化往返一致
- 测试数量：138 → 188

### v0.3.0

- **新增** WebVTT 解析与序列化：`WebVttParser` / `serializeWebVtt` / `lrcToWebVtt` / `webVttToLrc`
- **新增** 歌词编辑 API：`LyricsEditor` 链式编辑（增删改行 / 合并 / 拆分 / 偏移 / 缩放 / 排序 / 去重）
- **新增** JSON / CSV / 纯文本导出：`exportJson` / `exportCsv` / `exportPlainText`
- **新增** Builder 模式：`LyricsBuilder` 链式构造 Lyrics
- **新增** 流式解析：`parseLrcStream` / `parseSrtStream` / `parseWebVttStream` 逐行回调，O(单行缓冲)
- **新增** `LyricFormat.WebVtt` 格式枚举，`detectFormat` 支持 WebVTT 探测
- **新增** `parseFileName` 音轨序号前缀剥离：`stripTrackNumber!: Bool = true`，自动剥离 `"01 - "` / `"[04] "` / `"02."` 等前缀
- **变更** `parseFileName` 默认开启音轨序号剥离（传 `stripTrackNumber: false` 可关闭）
- 测试数量：88 → 138

### v0.2.0

- **新增** GBK / GB18030 解码：集成 charset4cj，`decodeText(data, fallbackGbk: true)` 自动回落
- **新增** 文件名兜底元数据：`parseFileName` 纯函数 + `FileNameOrder` 三值 enum + `Lyrics.bestTitle()` / `bestArtist()`
- **新增** 错误位置信息：`ErrorPosition` struct（行号、列号、字节偏移），`ParseError` 每个构造器携带位置
- **新增** 容错解析：无小数时间标签 `[00:01]`、负时间截断为 0、秒数 ≥60 按数值计算
- **新增** CLI `--stdin`：从标准输入读取，支持管道输入
- **新增** 真实样本端到端测试集（UTF-8 / GBK / BOM / CRLF / 脏数据 / SRT）
- **变更** `ParseError` 构造器签名：每个构造器新增 `ErrorPosition` 参数（⚠️ breaking change，0.x 版本允许）
- 测试数量：41 → 88

### v0.1.0

- 初始版本：LRC / SRT 解析与序列化、增强 LRC、offset、播放定位、BOM 嗅探、UTF-8 校验

## 依赖

| 依赖 | 包名 | 版本 | 许可证 | 用途 |
|---|---|---|---|---|
| charset4cj | `cangjie_tpc::charset4cj` | 1.0.5 | MulanPSL-2.0 | GBK / GB18030 编码解码（UTF-8 校验失败时自动回落） |

> `std.*` 标准库随仓颉 SDK 发布，不计入第三方依赖。charset4cj 许可证与本库相同（MulanPSL-2.0），无兼容性问题。

## 许可证

MulanPSL-2.0（见 [LICENSE](LICENSE) 全文，协议规范见 https://license.coscl.org.cn/MulanPSL2/）。

## 仓颉版本基线

Cangjie SDK 1.1.0 LTS 。
