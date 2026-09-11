# lrc4cj API 使用说明

> 本文档基于源码实际签名编写，与 `src/` 下实现一致。
> 仓颉 SDK 基线：1.1.0 LTS。
> 库版本：0.2.0

## 目录

- [包结构总览](#包结构总览)
- [lrc4cj.model — 数据模型与错误](#lrc4cjmodel--数据模型与错误)
- [lrc4cj.encoding — 编码探测与解码](#lrc4cjencoding--编码探测与解码)
- [lrc4cj.core — 解析器与序列化器](#lrc4cjcore--解析器与序列化器)
- [lrc4cj.sync — 二分定位器](#lrc4cjsync--二分定位器)
- [完整使用示例](#完整使用示例)
- [v0.2.0 变更摘要](#v020-变更摘要)

---

## 包结构总览

```
lrc4cj              根包（动态库占位，无公共 API）
├── lrc4cj.model    数据模型、错误定义、文件名兜底元数据
├── lrc4cj.encoding BOM 探测 + UTF-8 解码 + GBK/GB18030 回落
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

> `fileName` / `fileNameOrder` 为私有字段，由解析器从文件路径自动填充，供 `bestTitle()` / `bestArtist()` 懒推断使用。`parseText` / `parsePlain` 可通过 `fileName!` 命名参数显式传入。

| 方法 | 签名 | 说明 |
|---|---|---|
| `bestTitle` | `func bestTitle(): String` | 优先取 `meta.title`，为空时回落文件名推断（ROADMAP 6.1） |
| `bestArtist` | `func bestArtist(): String` | 优先取 `meta.artist`，为空时回落文件名推断 |
| `indexAt` | `func indexAt(timeMs: Int64): ?Int64` | 返回最后一个 `start <= timeMs` 的行索引；无匹配返回 `None`。O(log n) |
| `applyOffset` | `func applyOffset(deltaMs: Int64): ArrayList<LyricLine>` | 对所有行平移 `deltaMs` 毫秒，返回新列表（不修改原 `lines`，负值截断 0） |

```cangjie
public class Lyrics {
    public let meta: LyricMeta
    public let lines: ArrayList<LyricLine>
    public let enhanced: Bool
    public init(meta: LyricMeta, lines: ArrayList<LyricLine>,
                fileName!: ?String = None, fileNameOrder!: FileNameOrder = FileNameOrder.TitleFirst)
    public func bestTitle(): String
    public func bestArtist(): String
    public func indexAt(timeMs: Int64): ?Int64
    public func applyOffset(deltaMs: Int64): ArrayList<LyricLine>
}
```

**`indexAt` 返回值语义**：
- `Some(i)`：`i` 为当前应高亮的行索引（`0 <= i < lines.size`）
- `None`：数组为空，或 `timeMs` 早于首行起始（尚未到第一行）

**`bestTitle` / `bestArtist` 回退优先级**：
1. 元数据标签（`[ti:...]` / `[ar:...]`）— 非空则直接返回
2. 文件名推断（`parseFileName`）— 元数据为空且 `fileName` 已填充时
3. 空串 — 两者均无可用信息时

### `ErrorPosition`（struct）

错误位置信息。`line` / `column` 为 1-based，0 表示不适用（如编码错误是文件级）。`byteOffset` 为字节偏移，-1 表示不适用。

```cangjie
public struct ErrorPosition {
    public let line: Int64
    public let column: Int64
    public let byteOffset: Int64
    public init(line!: Int64 = 0, column!: Int64 = 0, byteOffset!: Int64 = -1)
}
```

### `NoPosition`（常量）

无位置信息常量，用于文件级错误（编码不支持、IO 失败等）。

```cangjie
public let NoPosition = ErrorPosition()
```

### `ParseError`（enum）

解析错误分类。每个构造器携带描述文本与位置信息。可被 `match` 用于精细错误处理。

> **⚠️ v0.2.0 breaking change**：每个构造器新增 `ErrorPosition` 参数。v0.1.x 的 `EncodingError(msg)` 需改为 `EncodingError(msg, NoPosition)` 或 `EncodingError(msg, _)`。

| 构造器 | 携带信息 | 触发场景 |
|---|---|---|
| `InvalidTimestamp(String, ErrorPosition)` | 原始片段 + 位置 | 时间标签非法 |
| `EncodingError(String, ErrorPosition)` | 错误描述 + 位置 | 编码不支持或 UTF-8 校验失败 |
| `MalformedLine(String, ErrorPosition)` | 原始行 + 位置 | 行结构损坏 |
| `UnsupportedFormat(String, ErrorPosition)` | 格式名 + 位置 | 格式无法识别 |
| `IoError(String, ErrorPosition)` | 错误描述 + 位置 | 文件读写错误 |

```cangjie
public enum ParseError {
    | InvalidTimestamp(String, ErrorPosition)
    | EncodingError(String, ErrorPosition)
    | MalformedLine(String, ErrorPosition)
    | UnsupportedFormat(String, ErrorPosition)
    | IoError(String, ErrorPosition)
    public func message(): String
}
```

`message()` 输出含位置后缀，如 `"无效的时间标签: abc (行 3, 列 1)"`。无位置信息时后缀为空。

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
        case ParseError.EncodingError(msg, _)    => eprintln("编码问题: ${msg}")
        case ParseError.IoError(msg, _)          => eprintln("文件读写: ${msg}")
        case ParseError.InvalidTimestamp(msg, _) => eprintln("时间标签: ${msg}")
        case _                                    => eprintln("其他: ${e.message}")
    }
}
```

---

## lrc4cj.model — 文件名兜底元数据

> 以下类型位于 `lrc4cj.model` 包，与上文数据模型同包。

### `FileNameOrder`（enum）

文件名切分顺序约定。库内不做启发式猜测，由调用方显式指定。

```cangjie
public enum FileNameOrder {
    | TitleFirst    // 歌名在前，歌手在后（网易云/QQ音乐主流格式）
    | ArtistFirst   // 歌手在前，歌名在后
    | NoSplit       // 显式禁用切分：整体作为 title，artist 留空
}
```

### `FileNameGuess`（struct）

文件名推断结果。`title` / `artist` 均可能为空串。

```cangjie
public struct FileNameGuess {
    public let title: String
    public let artist: String
    public init(title: String, artist: String)
}
```

### `parseFileName`

```cangjie
public func parseFileName(path: String, order: FileNameOrder): FileNameGuess
```

从文件路径推断 `title` / `artist`。纯函数，无副作用，可独立使用。

**处理流程**：
1. 提取文件名（剥离目录路径与扩展名）
2. `NoSplit` 或空文件名 → 整体作为 `title`，`artist` 留空
3. 按分隔符优先级依次尝试：出现恰好 1 次 → 切分；0 次或 ≥2 次 → 跳过
4. 所有分隔符均未命中 → 不切分，整体作为 `title`

**分隔符优先级**（从最具体到最宽松）：

| 优先级 | 分隔符 | Unicode |
|---|---|---|
| 1 | `" - "`（空格+连字符+空格） | U+002D |
| 2 | `"–"` en dash | U+2013 |
| 3 | `"—"` em dash | U+2014 |
| 4 | `"－"` 全角连字符 | U+FF0D |
| 5 | `"-"` 裸连字符 | U+002D |

> 分隔符出现 ≥2 次不切分（保守策略，避免误切如 `"A - B - C"` 的复合标题）。

**示例**：

| 输入 | order | title | artist |
|---|---|---|---|
| `"海底 - 凤凰传奇.lrc"` | `TitleFirst` | `"海底"` | `"凤凰传奇"` |
| `"凤凰传奇 - 海底.lrc"` | `ArtistFirst` | `"海底"` | `"凤凰传奇"` |
| `"海底.lrc"` | `TitleFirst` | `"海底"` | `""` |
| `"A - B - C.lrc"` | `TitleFirst` | `"A - B - C"` | `""` |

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
public func decodeText(data: Array<UInt8>, fallbackGbk!: Bool = false): String
```

将字节流解码为字符串。处理流程：

1. 空输入 → 空字符串
2. UTF-8 BOM → 剥离 3 字节后校验并构造
3. UTF-16LE / UTF-16BE BOM → 抛 `EncodingError`（提示先转码）
4. 无 BOM → 校验 UTF-8
   - 合法 → 直接构造
   - 非法且 `fallbackGbk=true` → 回落 GB18030 解码（GBK 超集）
   - 非法且 `fallbackGbk=false` → 抛 `EncodingError`

**`fallbackGbk` 参数**：
- `false`（默认）：严格 UTF-8，校验失败即抛异常。底层 API 调用保持严格。
- `true`：UTF-8 校验失败时自动回落 GB18030 解码。解析器入口（`LrcParser`/`SrtParser.parse` 文件）默认传 `true`。

**抛出**：`LrcException(EncodingError(..., NoPosition))` 当编码不支持或校验失败时。

> **实现说明**：内部使用 `String.checkUtf8Encoding` 校验后以 `unsafe { String.fromUtf8Unchecked(body) }` 构造，避免 `String.fromUtf8` 的过严格二次校验导致的 `IllegalArgumentException`。

### `decodeGbk`

```cangjie
public func decodeGbk(data: Array<UInt8>): String
```

显式以 GB18030（GBK 超集）解码字节流。GB18030 覆盖 GBK 全部编码，用其解码 GBK 文件同样正确。

**抛出**：`LrcException(EncodingError(..., NoPosition))` 当字节流既非合法 UTF-8 也非合法 GB18030 时。

> 依赖 `charset4cj`（组织包 `cangjie_tpc::charset4cj` v1.0.5，MulanPSL-2.0）。内部使用 `Charsets.GB18030.newDecoder().decode(data)`。

---

## lrc4cj.core — 解析器与序列化器

### 时间解析与格式化

#### `parseTimestamp`

```cangjie
public func parseTimestamp(s: String): ?Int64
```

解析 LRC 时间标签内容（不含方括号），如 `"00:12.46"`、`"00:12:460"`、`"01:00.00"`、`"00:12"`。返回毫秒；失败返回 `None`。

**厘秒/毫秒归一化**：
- 3 位小数 → 毫秒，×1
- 2 位小数 → 厘秒，×10
- 1 位小数 → 容错，×100
- 无小数 → 0（v0.2.0 新增，支持 `[00:12]` 格式）

> `[00:12.46]` 的 `.46` 是厘秒（460ms），`[00:12.460]` 的 `.460` 才是毫秒。

**容错（v0.2.0 新增）**：
- 负时间（如 `"-00:01.00"`）截断为 0，避免歌词行丢失
- `sec >= 60` 时不判失败，直接按数值计算（容错脏数据）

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
    public func parse(path: String): Lyrics          // 从文件解析（自动填充 fileName + GBK 回落）
    public func detect(content: Array<UInt8>): Bool   // 判断是否为 LRC
    public func parseText(text: String, fileName!: ?String = None): Lyrics   // 从文本解析（标准模式）
    public func parsePlain(text: String, fileName!: ?String = None): Lyrics  // 从文本解析（plain 模式）
}
```

- `parse`：读字节 → 解码（`fallbackGbk: true`）→ `parseText(text, fileName: Some(path))`
- `parseText`：标准模式，无时间轴行跳过。`fileName` 非空时供 `bestTitle()` / `bestArtist()` 回退推断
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
    public func parseText(text: String, fileName!: ?String = None): Lyrics
}
```

按空行分块，每块：序号行（容错忽略）+ 时间行（含 `-->`）+ 正文行（可多行）。结束时间在解析侧丢弃（`Lyrics` 模型仅含 `start`），序列化时由 `serializer` 估算。`parse` 自动填充 `fileName` 并启用 GBK 回落。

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
            case ParseError.EncodingError(msg, _) =>
                eprintln("编码问题: ${msg}")
                eprintln("请将文件转码为 UTF-8 后重试")
            case ParseError.IoError(msg, _) =>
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
### 10. 文件名兜底元数据（v0.2.0 新增）

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    // 真实中文 LRC 普遍无 [ti][ar] 标签，歌名与歌手全在文件名中
    // parse(path) 自动捕获文件名，bestTitle()/bestArtist() 懒推断
    let lyrics = LrcParser().parse("海底 - 凤凰传奇.lrc")
    println("歌名: ${lyrics.bestTitle()}")    // 海底（来自文件名）
    println("歌手: ${lyrics.bestArtist()}")   // 凤凰传奇（来自文件名）

    // parseText 可显式传入 fileName
    let text = "[00:12.46]海风吹过沙滩\n[00:16.28]浪花拍打海岸"
    let lyrics2 = LrcParser().parseText(text, fileName: Some("凤凰传奇 - 海底.lrc"))
    println("歌名: ${lyrics2.bestTitle()}")   // 海底
    println("歌手: ${lyrics2.bestArtist()}")  // 凤凰传奇

    // 独立使用 parseFileName
    let guess = parseFileName("海底 - 凤凰传奇.lrc", FileNameOrder.TitleFirst)
    println("${guess.title} / ${guess.artist}")  // 海底 / 凤凰传奇
}
```

### 11. GBK/GB18030 编码回落（v0.2.0 新增）

```cangjie
import lrc4cj.core.*
import lrc4cj.encoding.*
import lrc4cj.model.*
import std.fs.*

main() {
    // parse(path) 自动启用 GBK 回落，无需手动处理
    let lyrics = LrcParser().parse("gbk_file.lrc")
    println("行数: ${lyrics.lines.size}")

    // 底层 API 显式控制
    let bytes = File.readFrom(Path("maybe_gbk.lrc"))
    try {
        // 严格 UTF-8（默认）
        let text = decodeText(bytes)
        println("UTF-8 解码成功")
    } catch (e: LrcException) {
        // 回落 GB18030
        let text = decodeText(bytes, fallbackGbk: true)
        println("GBK 回落解码成功")
    }

    // 显式 GBK 解码
    let gbkText = decodeGbk(bytes)
    println("GB18030 解码: ${gbkText.size} 字符")
}
```

### 12. 从标准输入解析（CLI --stdin 模式）

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*
import std.env.*
import std.io.*

main() {
    // 从标准输入读取全部内容（管道/重定向）
    let input = getStdIn().readToEnd()
    match (input) {
        case Some(text) =>
            if (!text.isEmpty()) {
                let lyrics = LrcParser().parseText(text)
                println("歌名: ${lyrics.bestTitle()}")
                println("歌手: ${lyrics.bestArtist()}")
                for (line in lyrics.lines) {
                    println("${formatLrcTime(line.start)}  ${line.text}")
                }
            }
        case None => eprintln("无法读取标准输入")
    }
}
```

---

## v0.2.0 变更摘要

### 新增 API

| API | 包 | 说明 |
|---|---|---|
| `Lyrics.bestTitle()` | `lrc4cj.model` | 优先元数据，回落文件名推断 |
| `Lyrics.bestArtist()` | `lrc4cj.model` | 优先元数据，回落文件名推断 |
| `FileNameOrder`（enum） | `lrc4cj.model` | 文件名切分顺序约定 |
| `FileNameGuess`（struct） | `lrc4cj.model` | 文件名推断结果 |
| `parseFileName(path, order)` | `lrc4cj.model` | 纯函数，从路径推断 title/artist |
| `ErrorPosition`（struct） | `lrc4cj.model` | 错误位置信息（行/列/字节偏移） |
| `NoPosition`（常量） | `lrc4cj.model` | 无位置信息常量 |
| `decodeGbk(data)` | `lrc4cj.encoding` | 显式 GB18030 解码 |
| `decodeText(data, fallbackGbk!)` | `lrc4cj.encoding` | 新增 `fallbackGbk` 命名参数 |
| `parseText(text, fileName!)` | `lrc4cj.core` | 新增 `fileName` 命名参数（LrcParser/SrtParser） |
| `parsePlain(text, fileName!)` | `lrc4cj.core` | 新增 `fileName` 命名参数（LrcParser） |

### ⚠️ Breaking Change

`ParseError` 每个构造器新增 `ErrorPosition` 参数：

| v0.1.x | v0.2.0 |
|---|---|
| `EncodingError(String)` | `EncodingError(String, ErrorPosition)` |
| `InvalidTimestamp(String)` | `InvalidTimestamp(String, ErrorPosition)` |
| `MalformedLine(String)` | `MalformedLine(String, ErrorPosition)` |
| `UnsupportedFormat(String)` | `UnsupportedFormat(String, ErrorPosition)` |
| `IoError(String)` | `IoError(String, ErrorPosition)` |

**迁移指南**：
- 构造处：`EncodingError(msg)` → `EncodingError(msg, NoPosition)`
- match 处：`case EncodingError(msg)` → `case EncodingError(msg, _)`

### 容错增强

| 场景 | v0.1.x 行为 | v0.2.0 行为 |
|---|---|---|
| `[00:12]`（无小数） | 返回 `None` | 返回 `Some(12000)` |
| `[-00:01.00]`（负时间） | 返回 `None` | 返回 `Some(0)` |
| `sec >= 60` | 返回 `None` | 按数值计算 |
| GBK 文件 `parse(path)` | 抛 `EncodingError` | 自动回落 GB18030 |