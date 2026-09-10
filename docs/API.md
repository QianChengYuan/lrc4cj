# lrc4cj API 使用说明

> 本文档基于源码实际签名编写，与 `src/` 下实现一致。
> 仓颉 SDK 基线：1.1.0 LTS。

## 目录

- [包结构总览](#包结构总览)
- [lrc4cj.model — 数据模型与错误](#lrc4cjmodel--数据模型与错误)
- [lrc4cj.encoding — 编码探测与解码](#lrc4cjencoding--编码探测与解码)
- [lrc4cj.core — 解析器与序列化器](#lrc4cjcore--解析器与序列化器)
- [lrc4cj.sync — 二分定位器](#lrc4cjsync--二分定位器)
- [完整使用示例](#完整使用示例)

---

## 包结构总览

```
lrc4cj              根包（动态库占位，无公共 API）
├── lrc4cj.model    数据模型与错误定义
├── lrc4cj.encoding BOM 探测 + UTF-8 解码
├── lrc4cj.core     时间解析 / 格式探测 / LRC·SRT 解析与序列化
└── lrc4cj.sync     二分查找定位器
```

导入方式（按需导入子包的全部公共成员）：

```cangjie
import lrc4cj.model.*
import lrc4cj.encoding.*
import lrc4cj.core.*
import lrc4cj.sync.*
```

---

## lrc4cj.model — 数据模型与错误

### `LyricWord`（struct）

逐字时间轴中的一个词（增强 LRC 用）。

| 成员 | 类型 | 说明 |
|---|---|---|
| `start` | `Int64` | 该词起始毫秒 |
| `text` | `String` | 该词文本 |

```cangjie
public struct LyricWord {
    public let start: Int64
    public let text: String
    public init(start: Int64, text: String)
}
```

### `LyricLine`（struct）

一行歌词。

| 成员 | 类型 | 说明 |
|---|---|---|
| `start` | `Int64` | 行起始毫秒 |
| `text` | `String` | 整行纯文本（已剥离逐字标记） |
| `words` | `ArrayList<LyricWord>` | 逐字序列；空数组表示非增强格式 |

| 方法 | 签名 | 说明 |
|---|---|---|
| `isEnhanced` | `func isEnhanced(): Bool` | `words` 非空即为增强格式 |

```cangjie
public struct LyricLine {
    public let start: Int64
    public let text: String
    public let words: ArrayList<LyricWord>
    public init(start: Int64, text: String, words: ArrayList<LyricWord>)
    public func isEnhanced(): Bool
}
```

### `LyricMeta`（class，引用语义）

元数据。所有字段带默认值，可直接 `LyricMeta()` 构造后按需修改。

> **设计说明**：设计方案示例为 struct，实现时调整为 class。理由：元数据是解析过程中逐行累积的可变对象，引用语义可使解析器在扫描行首标签时直接修改 `meta` 字段，避免 struct 值语义在多层函数调用间反复复制副本的繁琐与易错。

| 成员 | 类型 | 默认值 | 对应标签 |
|---|---|---|---|
| `title` | `String` | `""` | `[ti:...]` |
| `artist` | `String` | `""` | `[ar:...]` |
| `album` | `String` | `""` | `[al:...]` |
| `author` | `String` | `""` | `[by:...]` |
| `offset` | `Int64` | `0` | `[offset:...]`（毫秒，可为负） |
| `length` | `Int64` | `0` | `[length:...]`（毫秒） |
| `extra` | `HashMap<String, String>` | `{}` | 非标准标签（如 `[re:...]`、`[ve:...]`） |

```cangjie
public class LyricMeta {
    public var title: String = ""
    public var artist: String = ""
    public var album: String = ""
    public var author: String = ""
    public var offset: Int64 = 0
    public var length: Int64 = 0
    public var extra: HashMap<String, String> = HashMap<String, String>()
}
```

### `Lyrics`（class）

解析结果。构造时对 `lines` 按 `start` 升序稳定排序，并缓存时间戳数组供 `indexAt` 二分查找。

| 成员 | 类型 | 说明 |
|---|---|---|
| `meta` | `LyricMeta` | 元数据（let 引用，不可替换但可修改其 var 字段） |
| `lines` | `ArrayList<LyricLine>` | 已按 `start` 升序排列 |
| `enhanced` | `Bool` | 任一行是增强格式即为 true |

| 方法 | 签名 | 说明 |
|---|---|---|
| `indexAt` | `func indexAt(timeMs: Int64): ?Int64` | 返回最后一个 `start <= timeMs` 的行索引；无匹配返回 `None`。O(log n) |
| `applyOffset` | `func applyOffset(deltaMs: Int64): ArrayList<LyricLine>` | 对所有行平移 `deltaMs` 毫秒，返回新列表（不修改原 `lines`，负值截断 0） |

```cangjie
public class Lyrics {
    public let meta: LyricMeta
    public let lines: ArrayList<LyricLine>
    public let enhanced: Bool
    public init(meta: LyricMeta, lines: ArrayList<LyricLine>)
    public func indexAt(timeMs: Int64): ?Int64
    public func applyOffset(deltaMs: Int64): ArrayList<LyricLine>
}
```

**`indexAt` 返回值语义**：
- `Some(i)`：`i` 为当前应高亮的行索引（`0 <= i < lines.size`）
- `None`：数组为空，或 `timeMs` 早于首行起始（尚未到第一行）

### `ParseError`（enum）

解析错误分类。可被 `match` 用于精细错误处理。

| 构造器 | 携带信息 | 触发场景 |
|---|---|---|
| `InvalidTimestamp(String)` | 原始片段 | 时间标签非法 |
| `EncodingError(String)` | 错误描述 | 编码不支持或 UTF-8 校验失败 |
| `MalformedLine(String)` | 原始行 | 行结构损坏 |
| `UnsupportedFormat(String)` | 格式名 | 格式无法识别 |
| `IoError(String)` | 错误描述 | 文件读写错误 |

```cangjie
public enum ParseError {
    | InvalidTimestamp(String)
    | EncodingError(String)
    | MalformedLine(String)
    | UnsupportedFormat(String)
    | IoError(String)
    public func message(): String
}
```

### `LrcException`（class <: Exception）

统一异常类型，携带 `ParseError` 分类。

```cangjie
public class LrcException <: Exception {
    public let error: ParseError
    public init(error: ParseError)
    public init(error: ParseError, detail: String)
}
```

通过 `e.error` 取出后 `match` 分类处理：

```cangjie
try {
    let lyrics = LrcParser().parse("path.lrc")
} catch (e: LrcException) {
    match (e.error) {
        case ParseError.EncodingError(msg)    => eprintln("编码问题: ${msg}")
        case ParseError.IoError(msg)          => eprintln("文件读写: ${msg}")
        case ParseError.InvalidTimestamp(msg) => eprintln("时间标签: ${msg}")
        case _                                => eprintln("其他: ${e.message}")
    }
}
```

---

## lrc4cj.encoding — 编码探测与解码

### `BomKind`（enum）

字节序标记种类。

```cangjie
public enum BomKind {
    | Utf8
    | Utf16Le
    | Utf16Be
}
```

### `detectBom`

```cangjie
public func detectBom(data: Array<UInt8>): ?BomKind
```

嗅探字节序标记。返回 `Some(kind)` 表示识别到 BOM；`None` 表示无 BOM。

### `decodeText`

```cangjie
public func decodeText(data: Array<UInt8>): String
```

将字节流解码为字符串。处理流程：

1. 空输入 → 空字符串
2. UTF-8 BOM → 剥离 3 字节后校验并构造
3. UTF-16LE / UTF-16BE BOM → 抛 `EncodingError`（本项目仅支持 UTF-8）
4. 无 BOM → 校验 UTF-8，失败抛 `EncodingError`（提示可能为 GBK/GB18030）

**抛出**：`LrcException(EncodingError(...))` 当编码不支持或校验失败时。

> **实现说明**：内部使用 `String.checkUtf8Encoding` 校验后以 `unsafe { String.fromUtf8Unchecked(body) }` 构造，避免 `String.fromUtf8` 的过严格二次校验导致的 `IllegalArgumentException`。

---

## lrc4cj.core — 解析器与序列化器

### 时间解析与格式化

#### `parseTimestamp`

```cangjie
public func parseTimestamp(s: String): ?Int64
```

解析 LRC 时间标签内容（不含方括号），如 `"00:12.46"`、`"00:12:460"`、`"01:00.00"`。返回毫秒；失败返回 `None`。

**厘秒/毫秒归一化**：
- 3 位小数 → 毫秒，×1
- 2 位小数 → 厘秒，×10
- 1 位小数 → 容错，×100

> `[00:12.46]` 的 `.46` 是厘秒（460ms），`[00:12.460]` 的 `.460` 才是毫秒。

#### `parseSrtTime`

```cangjie
public func parseSrtTime(s: String): ?Int64
```

解析 SRT 时间（`HH:MM:SS,mmm` 或 `HH:MM:SS.mmm`），返回毫秒；失败返回 `None`。毫秒位数同样做归一化。

#### `formatLrcTime`

```cangjie
public func formatLrcTime(ms: Int64): String
```

毫秒 → LRC 时间字符串 `mm:ss.cc`（厘秒，两位小数）。负值截断为 0。分钟超过 99 时直接输出十进制（长音频容错）。

#### `formatSrtTime`

```cangjie
public func formatSrtTime(ms: Int64): String
```

毫秒 → SRT 时间字符串 `HH:MM:SS,mmm`。负值截断为 0。

### 格式探测

#### `LyricFormat`（enum）

```cangjie
@Derive[Equatable]
public enum LyricFormat {
    | Lrc
    | Srt
    | Unknown
}
```

#### `detectFormat`

```cangjie
public func detectFormat(content: Array<UInt8>): LyricFormat
```

探测字节流的歌词/字幕格式。编码问题（UTF-16 BOM、非法 UTF-8）不抛异常，返回 `Unknown`；调用方如需严格解码应使用 `LrcParser`/`SrtParser.parse`。

- SRT 特征：含 `"-->"`
- LRC 特征：含 `[mm:ss.xx]` 时间标签

### 解析器统一接口

#### `DocumentParser<T>`（interface）

```cangjie
public interface DocumentParser<T> {
    func parse(path: String): T
    func detect(content: Array<UInt8>): Bool
}
```

为将来的 `docparser4cj` / `epub4cj` 预留统一抽象。

### LRC 解析器

#### `LrcParser`（class <: DocumentParser<Lyrics>）

```cangjie
public class LrcParser <: DocumentParser<Lyrics> {
    public init()
    public func parse(path: String): Lyrics          // 从文件解析
    public func detect(content: Array<UInt8>): Bool   // 判断是否为 LRC
    public func parseText(text: String): Lyrics       // 从文本解析（标准模式）
    public func parsePlain(text: String): Lyrics      // 从文本解析（plain 模式）
}
```

- `parse`：读字节 → 解码 → `parseText`
- `parseText`：标准模式，无时间轴行跳过
- `parsePlain`：忽略时间标签与元数据，每行非空文本作为一行（`start=0`），保持文件行序

**解析流程**：
1. 规范换行（CRLF/CR → LF）
2. 逐行扫描行首连续 `[xxx]` 标签：时间标签记入时间戳列表，元数据写入 `meta`，未知标签跳过
3. 多时间戳 → 展开为多行（每行拷贝 `words` 避免引用共享）
4. 解析增强词 `<mm:ss.xx>word`
5. 应用 `[offset:N]`（所有时间戳 `+= offset`，负值截断 0）

### SRT 解析器

#### `SrtParser`（class <: DocumentParser<Lyrics>）

```cangjie
public class SrtParser <: DocumentParser<Lyrics> {
    public init()
    public func parse(path: String): Lyrics
    public func detect(content: Array<UInt8>): Bool
    public func parseText(text: String): Lyrics
}
```

按空行分块，每块：序号行（容错忽略）+ 时间行（含 `-->`）+ 正文行（可多行）。结束时间在解析侧丢弃（`Lyrics` 模型仅含 `start`），序列化时由 `serializer` 估算。

### 序列化器

#### `serializeLrc`

```cangjie
public func serializeLrc(lyrics: Lyrics): String
```

将 `Lyrics` 序列化为 LRC 文本。输出：元数据行 + `[mm:ss.cc]text` 行。增强行同时输出 `<mm:ss.cc>word` 逐字标记。

#### `serializeSrt`

```cangjie
public func serializeSrt(lyrics: Lyrics, defaultLastDurationMs!: Int64 = 3000): String
```

将 `Lyrics` 序列化为 SRT 文本。结束时间估算：非末行用下一行 `start`（若 `<=` 当前行 `start` 则回退到默认时长），末行用 `start + defaultLastDurationMs`。

#### `lrcToSrt` / `srtToLrc`

```cangjie
public func lrcToSrt(lyrics: Lyrics, defaultLastDurationMs!: Int64 = 3000): String
public func srtToLrc(lyrics: Lyrics): String
```

便捷转换函数。`srtToLrc` 丢弃 end 信息，仅用 start。

#### `DEFAULT_LAST_DURATION_MS`

```cangjie
public let DEFAULT_LAST_DURATION_MS = Int64(3000)
```

默认末行时长（毫秒），用于 LRC→SRT 转换时估算最后一行的结束时间。

---

## lrc4cj.sync — 二分定位器

### `locateIndex`

```cangjie
public func locateIndex(starts: Array<Int64>, timeMs: Int64): ?Int64
```

在升序时间戳数组 `starts` 中，返回最后一个满足 `starts[i] <= timeMs` 的索引。

| 返回值 | 含义 |
|---|---|
| `Some(i)` | 所求索引（`0 <= i < starts.size`） |
| `None` | 数组为空，或 `timeMs` 早于首个时间戳 |

时间复杂度 O(log n)。要求 `starts` 已按升序排列（由调用方保证）。

> `Lyrics.indexAt(timeMs)` 内部即调用此函数，使用构造时缓存的 `starts` 数组。

---

## 完整使用示例

### 1. 基本解析与时间轴打印

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let text = "[ti:海底]\n[ar:凤凰传奇]\n[00:12.46]海风吹过沙滩\n[00:16.28]浪花拍打海岸"
    let lyrics = LrcParser().parseText(text)
    println("歌名: ${lyrics.meta.title}")
    println("歌手: ${lyrics.meta.artist}")
    for (line in lyrics.lines) {
        println("${formatLrcTime(line.start)}  ${line.text}")
    }
}
```

### 2. 播放定位（热路径）

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let lyrics = LrcParser().parse("song.lrc")
    // 播放器每帧查询当前应高亮的行
    var timeMs = Int64(0)
    while (timeMs < 60000) {
        match (lyrics.indexAt(timeMs)) {
            case Some(i) =>
                let line = lyrics.lines[i]
                println("[${formatLrcTime(timeMs)}] ▶ ${line.text}")
            case None =>
                println("[${formatLrcTime(timeMs)}] 等待第一行...")
        }
        timeMs += 1000
    }
}
```

### 3. LRC → SRT 互转

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let lyrics = LrcParser().parse("song.lrc")
    // 转 SRT（末行默认 +3s）
    let srtText = lrcToSrt(lyrics)
    println(srtText)
    // 自定义末行时长
    let srtText2 = lrcToSrt(lyrics, defaultLastDurationMs: 5000)
    // SRT → LRC
    let srtLyrics = SrtParser().parse("sub.srt")
    let lrcText = srtToLrc(srtLyrics)
    println(lrcText)
}
```

### 4. 增强 LRC（逐字/卡拉OK）

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*
import std.collection.*

main() {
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
    println(serializeLrc(lyrics))
}
```

### 5. plain 模式（纯文本歌词）

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let text = "第一行歌词\n第二行歌词\n第三行歌词"
    let lyrics = LrcParser().parsePlain(text)
    // 所有行 start = 0，保持文件行序
    for (line in lyrics.lines) {
        println("${line.start}  ${line.text}")
    }
}
```

### 6. 错误处理

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    try {
        let lyrics = LrcParser().parse("song.lrc")
        for (line in lyrics.lines) {
            println("${formatLrcTime(line.start)}  ${line.text}")
        }
    } catch (e: LrcException) {
        match (e.error) {
            case ParseError.EncodingError(msg) =>
                eprintln("编码问题: ${msg}")
                eprintln("请将文件转码为 UTF-8 后重试")
            case ParseError.IoError(msg) =>
                eprintln("文件读写失败: ${msg}")
            case _ =>
                eprintln("解析失败: ${e.message}")
        }
    }
}
```

### 7. offset 二次校准

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let lyrics = LrcParser().parse("song.lrc")
    println("原始 offset: ${lyrics.meta.offset}")
    // 解析时已自动应用 [offset:N]
    // 此处在解析结果基础上再平移 500ms
    let adjusted = lyrics.applyOffset(500)
    for (i in 0..adjusted.size) {
        println("${formatLrcTime(adjusted[i].start)}  ${adjusted[i].text}")
    }
}
```

### 8. 编码探测

```cangjie
import lrc4cj.encoding.*
import lrc4cj.model.*
import std.fs.*

main() {
    let bytes = File.readFrom(Path("song.lrc"))
    match (detectBom(bytes)) {
        case Some(BomKind.Utf8)    => println("UTF-8 BOM")
        case Some(BomKind.Utf16Le) => println("UTF-16LE BOM（不支持）")
        case Some(BomKind.Utf16Be) => println("UTF-16BE BOM（不支持）")
        case None                  => println("无 BOM（按 UTF-8 处理）")
    }
    // 解码（非法编码会抛 LrcException）
    try {
        let text = decodeText(bytes)
        println("解码成功，长度: ${text.size}")
    } catch (e: LrcException) {
        eprintln("解码失败: ${e.message}")
    }
}
```

### 9. 格式自动探测

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*
import std.fs.*

main() {
    let bytes = File.readFrom(Path("subtitle"))
    match (detectFormat(bytes)) {
        case LyricFormat.Lrc     => println("LRC 格式")
        case LyricFormat.Srt     => println("SRT 格式")
        case LyricFormat.Unknown => println("未知格式")
    }
}
```