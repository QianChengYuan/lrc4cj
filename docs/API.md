# lrc4cj API 使用说明

> 本文档基于源码实际签名编写，与 `src/` 下实现一致。
> 仓颉 SDK 基线：1.1.0 LTS。
> 库版本：0.12.0

## 目录

- [包结构总览](#包结构总览)
- [lrc4cj.model — 数据模型与错误](#lrc4cjmodel--数据模型与错误)
- [lrc4cj.model — 文件名兜底元数据](#lrc4cjmodel--文件名兜底元数据)
- [lrc4cj.model — 歌词编辑器（v0.3.0 新增）](#lrc4cjmodel--歌词编辑器v030-新增)
- [lrc4cj.model — Builder 模式（v0.3.0 新增）](#lrc4cjmodel--builder-模式v030-新增)
- [lrc4cj.model — 逐字定位（v0.4.0 新增）](#lrc4cjmodel--逐字定位v040-新增)
- [lrc4cj.model — 播放器同步器（v0.4.0 新增）](#lrc4cjmodel--播放器同步器v040-新增)
- [lrc4cj.model — 双语歌词配对（v0.4.0 新增）](#lrc4cjmodel--双语歌词配对v040-新增)
- [lrc4cj.encoding — 编码探测与解码](#lrc4cjencoding--编码探测与解码)
- [lrc4cj.encoding — 自动编码检测与通用解码（v0.7.0 新增）](#lrc4cjencoding--自动编码检测与通用解码v070-新增)
- [lrc4cj.encoding — 编码输出（v0.6.0 新增）](#lrc4cjencoding--编码输出v060-新增)
- [lrc4cj.core — 解析器与序列化器](#lrc4cjcore--解析器与序列化器)
- [lrc4cj.core — ASS/SSA 解析器（v0.4.0 新增）](#lrc4cjcore--assssa-解析器v040-新增)
- [lrc4cj.core — SMI / TTML 解析器（v0.8.0 新增）](#lrc4cjcore--smi--ttml-解析器v080-新增)
- [lrc4cj.core — 严格模式（v0.10.0 新增）](#lrc4cjcore--严格模式v0100-新增)
- [lrc4cj.core — 导出器（v0.3.0 新增）](#lrc4cjcore--导出器v030-新增)
- [lrc4cj.core — 流式解析（v0.3.0 新增）](#lrc4cjcore--流式解析v030-新增)
- [lrc4cj.sync — 二分定位器](#lrc4cjsync--二分定位器)
- [lrc4cj.id3 — MP3 内嵌歌词（v0.8.0 新增）](#lrc4cjid3--mp3-内嵌歌词v080-新增)
- [lrc4cj.plugin — 插件化注册表（v0.9.0 新增）](#lrc4cjplugin--插件化注册表v090-新增)
- [lrc4cj.async — 异步解析（v0.9.0 新增）](#lrc4cjasync--异步解析v090-新增)
- [完整使用示例](#完整使用示例)
- [v0.2.0 变更摘要](#v020-变更摘要)
- [v0.3.0 变更摘要](#v030-变更摘要)
- [v0.4.0 变更摘要](#v040-变更摘要)

---

## 包结构总览

```
lrc4cj              根包（动态库占位，无公共 API）
├── lrc4cj.model    数据模型、错误定义、文件名兜底元数据、歌词编辑器、Builder、逐字定位、播放器同步器、双语配对
├── lrc4cj.encoding BOM 探测 + UTF-8 解码 + GBK/GB18030 回落
├── lrc4cj.core     时间解析 / 格式探测 / LRC·SRT·WebVTT·ASS 解析与序列化 / 导出器 / 流式解析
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
| `end` | `Int64` | 行结束毫秒；`-1` 表示未知（LRC 或未提供结束时间的来源） |

| 方法 | 签名 | 说明 |
|---|---|---|
| `isEnhanced` | `func isEnhanced(): Bool` | `words` 非空即为增强格式 |
| `durationMs` | `func durationMs(): ?Int64` | `end > start` 时返回时长（毫秒），否则 `None` |

```cangjie
public struct LyricLine {
    public let start: Int64
    public let text: String
    public let words: ArrayList<LyricWord>
    public let end: Int64
    public init(start: Int64, text: String, words: ArrayList<LyricWord>, end!: Int64 = -1)
    public func isEnhanced(): Bool
    public func durationMs(): ?Int64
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

解析结果。构造时把传入的 `lines` **复制一份**并按 `start` 升序稳定排序（不修改调用方传入的列表）；`indexAt` 直接对 `lines` 二分查找，不再单独缓存时间戳数组。

| 成员 | 类型 | 说明 |
|---|---|---|
| `meta` | `LyricMeta` | 元数据（let 引用，不可替换但可修改其 var 字段） |
| `lines` | `ArrayList<LyricLine>` | 已按 `start` 升序排列的副本 |
| `enhanced` | `Bool` | 任一行是增强格式即为 true |

> `fileName` / `fileNameOrder` 为私有字段，由解析器从文件路径自动填充，供 `bestTitle()` / `bestArtist()` 懒推断使用，可用 `sourceFileName()` / `sourceFileNameOrder()` 只读访问。`parseText` / `parsePlain` 可通过 `fileName!` 命名参数显式传入。
>
> ⚠️ `lines` 仍是可变 `ArrayList`：外部 `add` / `remove` / `sort` 会破坏"按 start 升序"的约定，此后 `indexAt` 结果不再可靠。需要修改请通过 `LyricsEditor` 或新建 `Lyrics`。

| 方法 | 签名 | 说明 |
|---|---|---|
| `bestTitle` | `func bestTitle(): String` | 优先取 `meta.title`，为空时回落文件名推断（ROADMAP 6.1） |
| `bestArtist` | `func bestArtist(): String` | 优先取 `meta.artist`，为空时回落文件名推断 |
| `indexAt` | `func indexAt(timeMs: Int64): ?Int64` | 返回最后一个 `start <= timeMs` 的行索引；无匹配返回 `None`。O(log n) |
| `locateWord` | `func locateWord(timeMs: Int64): ?WordPosition` | 逐字定位：返回当前行索引+当前字索引（v0.4.0 新增） |
| `currentWord` | `func currentWord(timeMs: Int64): ?LyricWord` | 便捷获取当前正在高亮的字（v0.4.0 新增） |
| `applyOffset` | `func applyOffset(deltaMs: Int64): ArrayList<LyricLine>` | 对所有行与逐字时间平移 `deltaMs` 毫秒，返回新列表（不修改原 `lines`，负值截断 0） |
| `sourceFileName` | `func sourceFileName(): ?String` | 解析入口捕获的原始文件路径（v0.9.1 新增） |
| `sourceFileNameOrder` | `func sourceFileNameOrder(): FileNameOrder` | 文件名兜底切分顺序约定（v0.9.1 新增） |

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
    public func locateWord(timeMs: Int64): ?WordPosition
    public func currentWord(timeMs: Int64): ?LyricWord
    public func applyOffset(deltaMs: Int64): ArrayList<LyricLine>
    public func sourceFileName(): ?String
    public func sourceFileNameOrder(): FileNameOrder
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
public func parseFileName(
    path: String,
    order: FileNameOrder,
    stripTrackNumber!: Bool = true
): FileNameGuess
```

从文件路径推断 `title` / `artist`。纯函数，无副作用，可独立使用。

**处理流程**：
1. 提取文件名（剥离目录路径与扩展名）——扩展名仅按白名单剥离（`.lrc/.srt/.vtt/.ass/.ssa/.smi/.sami/.ttml/.dfxp/.txt/.json/.csv` 及常见音视频扩展名，大小写不敏感），`"Mr. Blue Sky"` 这类含点标题不再被误截断（v0.9.1 修复）
2. 剥离音轨序号前缀（如 `"01 - "`、`"[04] "`，可关闭）
3. `NoSplit` 或空文件名 → 整体作为 `title`，`artist` 留空
4. 按分隔符优先级依次尝试：出现恰好 1 次 → 切分；0 次或 ≥2 次 → 跳过
5. 所有分隔符均未命中 → 不切分，整体作为 `title`

**音轨序号前缀剥离**（`stripTrackNumber`，默认开启）：

在切分之前，先尝试剥离文件名开头的音轨序号前缀。须同时满足以下条件才剥：

1. 开头是纯数字（可能被 `[]` 或 `()` 包裹）
2. 数字位数为 2~3（排除 1 位如 `"7 Years"` 与 4 位如 `"1984"`）
3. 后跟强分隔符之一：`" - "` / `"."` / `"_"` / `" "`（括号形式后跟空格即可）
4. 剥离后剩余内容非空

| 输入 | 剥离后 |
|---|---|
| `"01 - 海底"` | `"海底"` |
| `"02.月亮之上"` | `"月亮之上"` |
| `"03 荷塘月色"` | `"荷塘月色"` |
| `"[04] 自由飞翔"` | `"自由飞翔"` |
| `"(05) 大漠长河"` | `"大漠长河"` |
| `"7 Years"` | 不剥（1 位） |
| `"1984"` | 不剥（4 位） |

> ⚠️ **已知误伤**：`"21 Guns - Green Day"` 会被剥离为 `"Guns - Green Day"`（标题少了 `"21 "`）。
> 如需避免，传入 `stripTrackNumber: false` 关闭剥离。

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
| `"01 - 海底.lrc"` | `TitleFirst` | `"海底"` | `""` |
| `"21 Guns - Green Day.lrc"` | `TitleFirst` | `"Guns"` | `"Green Day"` |
| `"21 Guns - Green Day.lrc"`（`stripTrackNumber: false`） | `TitleFirst` | `"21 Guns"` | `"Green Day"` |

---

## lrc4cj.model — 歌词编辑器（v0.3.0 新增）

### `LyricsEditor`（class）

链式编辑 API，从现有 `Lyrics` 构造，支持增删改行、合并、拆分、偏移、缩放、排序、去重等操作，最终 `build()` 返回新的 `Lyrics`。

> **设计模式**：Builder 变体。构造时**深拷贝** `meta`（含 `extra`）与 `lines`，并继承原 `Lyrics` 的 `fileName` / `fileNameOrder`；编辑过程不会修改原 `Lyrics` 任何字段。

```cangjie
public class LyricsEditor {
    public init(lyrics: Lyrics)
    public func build(): Lyrics
}
```

**用法**：

```cangjie
let edited = LyricsEditor(lyrics)
    .removeLineAt(0)      // 删除第一行
    .offset(500)           // 全体 +500ms
    .deduplicate()         // 去重
    .build()
```

#### 增删改行

| 方法 | 签名 | 说明 |
|---|---|---|
| `addLine` | `func addLine(start: Int64, text: String): LyricsEditor` | 在末尾添加一行 |
| `insertLine` | `func insertLine(index: Int64, start: Int64, text: String): LyricsEditor` | 在指定位置插入一行（越界静默忽略） |
| `removeLineAt` | `func removeLineAt(index: Int64): LyricsEditor` | 删除指定索引的行（越界静默忽略） |
| `removeEmptyLines` | `func removeEmptyLines(): LyricsEditor` | 删除所有文本为空的行 |
| `updateLineText` | `func updateLineText(index: Int64, text: String): LyricsEditor` | 修改指定行的文本；文本变化时清空该行 `words`（逐字时间无法自动映射） |
| `updateLineStart` | `func updateLineStart(index: Int64, start: Int64): LyricsEditor` | 修改指定行的起始时间；`words` 按相同差值平移 |

#### 合并 / 拆分

| 方法 | 签名 | 说明 |
|---|---|---|
| `mergeLines` | `func mergeLines(index: Int64): LyricsEditor` | 合并 `index` 和 `index+1` 行，文本与 `words` 按顺序拼接，时间取第一行 |
| `splitLine` | `func splitLine(index: Int64, pos: Int64): LyricsEditor` | 在指定行的字符位置 `pos` 拆分为两行，第二行时间与原行相同；两行 `words` 均被清空（逐字时间无法按字符位置可靠切分） |

> `splitLine` 的 `pos` 按 Rune（字符）计数，非字节索引。

#### 偏移 / 缩放

| 方法 | 签名 | 说明 |
|---|---|---|
| `offset` | `func offset(deltaMs: Int64): LyricsEditor` | 所有行与逐字时间平移 `deltaMs` 毫秒，负值截断为 0 |
| `scaleTime` | `func scaleTime(numerator: Int64, denominator: Int64): LyricsEditor` | 时间缩放 `start = start * numerator / denominator`（行与逐字时间同步），用整数比避免浮点精度 |

> `scaleTime(1, 2)` 使时间减半（对应播放速度 ×2）；`scaleTime(2, 1)` 使时间加倍（对应播放速度 ×0.5）。`denominator == 0` 静默忽略。

#### 排序 / 去重

| 方法 | 签名 | 说明 |
|---|---|---|
| `sortByTime` | `func sortByTime(): LyricsEditor` | 按 `start` 升序稳定排序 |
| `deduplicate` | `func deduplicate(): LyricsEditor` | 去除完全相同的行（相同 `start` 且相同 `text`），保留首次出现 |

#### 元数据

| 方法 | 签名 | 说明 |
|---|---|---|
| `setTitle` | `func setTitle(title: String): LyricsEditor` | 设置 `meta.title` |
| `setArtist` | `func setArtist(artist: String): LyricsEditor` | 设置 `meta.artist` |
| `setAlbum` | `func setAlbum(album: String): LyricsEditor` | 设置 `meta.album` |

---

## lrc4cj.model — Builder 模式（v0.3.0 新增）

### `LyricsBuilder`（class）

链式 API 从零构造 `Lyrics`。与 `LyricsEditor` 的区别：Builder 从零开始（无初始 `Lyrics`），Editor 从现有 `Lyrics` 编辑。

```cangjie
public class LyricsBuilder {
    public init()
    public func build(): Lyrics
}
```

**用法**：

```cangjie
let lyrics = LyricsBuilder()
    .title("海底").artist("凤凰传奇")
    .line(12460, "海风吹过沙滩")
    .line(16280, "浪花拍打海岸")
    .build()
```

#### 元数据

| 方法 | 签名 | 说明 |
|---|---|---|
| `title` | `func title(value: String): LyricsBuilder` | 设置 `meta.title` |
| `artist` | `func artist(value: String): LyricsBuilder` | 设置 `meta.artist` |
| `album` | `func album(value: String): LyricsBuilder` | 设置 `meta.album` |
| `author` | `func author(value: String): LyricsBuilder` | 设置 `meta.author` |
| `offset` | `func offset(value: Int64): LyricsBuilder` | 设置 `meta.offset`；`build()` 时把该值加到所有行/逐字时间上（与解析语义一致），并保留标签供序列化输出 |
| `length` | `func length(value: Int64): LyricsBuilder` | 设置 `meta.length` |

#### 添加行

| 方法 | 签名 | 说明 |
|---|---|---|
| `line` | `func line(start: Int64, text: String): LyricsBuilder` | 添加一行普通歌词 |
| `enhancedLine` | `func enhancedLine(start: Int64, words: ArrayList<LyricWord>): LyricsBuilder` | 添加一行增强（逐字）歌词，`text` 自动拼接 |
| `enhancedLineFromPairs` | `func enhancedLineFromPairs(start: Int64, pairs: Array<(Int64, String)>): LyricsBuilder` | 从 `(start, text)` 对列表构造增强行 |

---

## lrc4cj.model — 逐字定位（v0.4.0 新增）

### `WordPosition`（struct）

逐字定位结果。`lineIndex` 为当前行在 `lyrics.lines` 中的索引，`wordIndex` 为当前字在该行 `words` 中的索引（非增强行为 0）。

```cangjie
public struct WordPosition {
    public let lineIndex: Int64
    public let wordIndex: Int64
    public init(lineIndex: Int64, wordIndex: Int64)
}
```

### `Lyrics.locateWord`

```cangjie
public func locateWord(timeMs: Int64): ?WordPosition
```

逐字定位：给定播放位置（毫秒），返回当前行索引和当前字索引。

**行为约定**：
1. 先用 `indexAt` 定位当前行，无匹配（空歌词或未到首行）返回 `None`
2. 非增强行（无 `words`）：`wordIndex` 为 0（整行高亮）
3. 增强行：`wordIndex` 为该行 `words` 中最后一个 `word.start <= timeMs` 的索引（`words` 须按 `start` 升序，由解析器保证）
4. 若 `timeMs` 早于首个 `word.start`，`wordIndex` 为 0（行已开始，高亮首字）

**典型用法**（卡拉OK 滚动）：

```cangjie
match (lyrics.locateWord(timeMs)) {
    case Some(pos) =>
        let line = lyrics.lines[pos.lineIndex]
        if (line.isEnhanced()) {
            let word = line.words[pos.wordIndex]
            // 高亮 word.text
        }
    case None => () // 尚未到首行
}
```

### `Lyrics.currentWord`

```cangjie
public func currentWord(timeMs: Int64): ?LyricWord
```

便捷方法：返回当前正在高亮的字。非增强行或无匹配时返回 `None`。

---

## lrc4cj.model — 播放器同步器（v0.4.0 新增）

### `LyricsSynchronizer`（class）

封装"检测行/字变化并触发回调"的常用逻辑。播放器每帧调用 `update(timeMs)`，同步器检测当前行/字是否变化，仅在变化时触发回调，避免播放器重复处理同一行。

> **设计模式**：观察者/回调模式。持有 `Lyrics` 引用与上次行/字索引，`update()` 时检测变化并触发回调。

```cangjie
public class LyricsSynchronizer {
    public init(lyrics: Lyrics)
    public func onLineChange(callback: (Int64, LyricLine) -> Unit): LyricsSynchronizer
    public func onWordChange(callback: (Int64, LyricWord) -> Unit): LyricsSynchronizer
    public func update(timeMs: Int64): Unit
    public func currentLineIndex(): ?Int64
    public func reset(): Unit
}
```

**用法**：

```cangjie
let sync = LyricsSynchronizer(lyrics)
    .onLineChange({ idx, line => println("行 ${idx}: ${line.text}") })
    .onWordChange({ lineIdx, word => println("字: ${word.text}") })
// 播放循环中：
sync.update(currentTimeMs)
```

| 方法 | 签名 | 说明 |
|---|---|---|
| `onLineChange` | `func onLineChange(callback: (Int64, LyricLine) -> Unit): LyricsSynchronizer` | 设置行变化回调。参数：(行索引, 行对象)。仅在行索引变化时触发（首次命中某行时也会触发）。返回 `this` 支持链式 |
| `onWordChange` | `func onWordChange(callback: (Int64, LyricWord) -> Unit): LyricsSynchronizer` | 设置字变化回调。参数：(行索引, 当前字)。仅在字索引变化时触发。非增强行不触发。返回 `this` 支持链式。v0.9.1 起跨行时字索引自动重置，新行首字必定触发 |
| `update` | `func update(timeMs: Int64): Unit` | 更新播放位置（毫秒），检测行/字变化并触发回调。无匹配时不触发回调但重置内部状态 |
| `currentLineIndex` | `func currentLineIndex(): ?Int64` | 当前行索引（未到首行或空歌词返回 `None`） |
| `reset` | `func reset(): Unit` | 重置同步器状态（下次 `update` 会重新触发回调） |

---

## lrc4cj.model — 双语歌词配对（v0.4.0 新增）

### `BilingualPair`（struct）

双语行对。`original` 为原文行（同时间戳的第一行），`translation` 为翻译行（同时间戳的第二行，可能没有），`extra` 为额外的同时间戳行（第三行及以后，如罗马音）。

```cangjie
public struct BilingualPair {
    public let original: LyricLine
    public let translation: ?LyricLine
    public let extra: ArrayList<LyricLine>
    public init(original: LyricLine, translation: ?LyricLine, extra: ArrayList<LyricLine>)
}
```

### `pairBilingual`

```cangjie
public func pairBilingual(lines: ArrayList<LyricLine>): ArrayList<BilingualPair>
```

将歌词行按时间戳配对为双语行。

**规则**：
- 相同 `start` 的连续行归为一组
- 每组第一行为 `original`，第二行为 `translation`（如有），其余为 `extra`
- `lines` 须已按 `start` 升序排列（由 `Lyrics` 构造保证）

**示例**：

```
[00:12.46]海风吹过沙滩     → BilingualPair(original=行0, translation=行1)
[00:12.46]Sea wind blows
[00:16.28]浪花拍打海岸     → BilingualPair(original=行2, translation=None)
```

### `extractTranslations`

```cangjie
public func extractTranslations(lines: ArrayList<LyricLine>): ArrayList<(Int64, String)>
```

提取所有翻译文本（忽略无翻译的行）。返回 `(行索引, 翻译文本)` 列表，行索引对应原 `lines` 中的位置（翻译行在原文行后一行）。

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
public func decodeText(data: Array<UInt8>, fallbackGbk!: Bool = false, autoDetect!: Bool = false): String
```

将字节流解码为字符串。处理流程：

1. 空输入 → 空字符串
2. UTF-8 BOM → 剥离 3 字节后校验并构造
3. UTF-16 BOM → `autoDetect=true` 时调用 `decodeWithCharset`；否则抛 `EncodingError`（v0.6.0 行为）
4. 无 BOM 且 `autoDetect=true` → 先按 NUL 占比识别无 BOM UTF-16，再校验 UTF-8，失败则调用 `detectEncoding` + `decodeWithCharset`
5. 无 BOM 且 `autoDetect=false` → 校验 UTF-8
   - 合法 → 直接构造
   - 非法且 `fallbackGbk=true` → 回落 GB18030 解码（GBK 超集）
   - 非法且 `fallbackGbk=false` → 抛 `EncodingError`

**`fallbackGbk` 参数**：
- `false`（默认）：严格 UTF-8，校验失败即抛异常。底层 API 调用保持严格。
- `true`：UTF-8 校验失败时自动回落 GB18030 解码。解析器入口（`LrcParser`/`SrtParser.parse` 文件）默认传 `true`。

**`autoDetect` 参数（v0.7.0 新增）**：
- `false`（默认）：与 v0.6.0 完全一致的严格行为。
- `true`：打开自动检测（BOM + UTF-16 NUL 特征 + UTF-8 校验 + 统计打分），支持 UTF-16 / Big5 / Shift_JIS 等输入。
- 两者同时为 `true` 时 `autoDetect` 优先。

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

## lrc4cj.encoding — 自动编码检测与通用解码（v0.7.0 新增）

### `DetectedEncoding`（enum）

```cangjie
public enum DetectedEncoding <: Equatable<DetectedEncoding> {
    | Utf8
    | Utf16Le
    | Utf16Be
    | Gb18030
    | Big5
    | ShiftJis
    | Unknown
}
```

判等通过成员 `public operator func ==(rhs: DetectedEncoding): Bool` 手写实现（`!=` 由 `Equatable` 默认提供）。
未使用 `@Derive[Equatable]`，避免部分 IDE 语言服务器无法展开 Derive 宏时误报语法错误。

### `detectEncoding`

```cangjie
public func detectEncoding(data: Array<UInt8>): DetectedEncoding
```

判定顺序：

1. BOM：UTF-8 / UTF-16LE / UTF-16BE 直接确定；
2. 无 BOM 且 NUL 字节占比 ≥20%（长度偶数）→ 按首两个字节判断 UTF-16 端序；
   **必须先于 UTF-8 校验** —— UTF-16 的 ASCII 字节流本身也是合法 UTF-8（只是夹带 NUL）；
3. 合法 UTF-8 → `Utf8`；
4. 其余候选 GB18030 / Big5 / Shift_JIS 逐一解码，取替换符 `U+FFFD` 最少者；全部失败返回 `Unknown`。

> 第 4 步为**启发式**，平局时优先 GB18030（中文 LRC 最常见）。若结果不符，请用 `decodeWithCharset` 显式指定。

### `analyzeEncoding` 与 `EncodingGuess`（v0.11.0 新增）

```cangjie
public struct EncodingCandidate {
    public let encoding: DetectedEncoding
    public let failureCount: Int64
    public let confidence: Float64
}

public struct EncodingGuess {
    public let encoding: DetectedEncoding
    public let confidence: Float64              // 0.0 ~ 1.0，启发式、未校准
    public let candidates: ArrayList<EncodingCandidate>
}

public func analyzeEncoding(data: Array<UInt8>): EncodingGuess
```

判定顺序与 `detectEncoding` 完全一致，额外给出置信度与候选列表：

| 场景 | 置信度 |
|---|---|
| BOM 命中（UTF-8 / UTF-16LE / UTF-16BE） | `1.0` |
| 无 BOM 的 UTF-16 字节特征 | `0.85` |
| 合法 UTF-8（含非 ASCII） | `0.95` |
| 合法 UTF-8（纯 ASCII） | `0.9` |
| 替换符打分（GB18030 / Big5 / Shift_JIS） | `0.2 ~ 0.8`，按失败数与最优/次优差距估计；平局 `0.25` |

```cangjie
import lrc4cj.encoding.*

let guess = analyzeEncoding(File.readFrom("song.lrc"))
println("${detectedEncodingName(guess.encoding)} confidence=${guess.confidence}")
for (c in guess.candidates) {
    println("  ${detectedEncodingName(c.encoding)}: failures=${c.failureCount} p=${c.confidence}")
}
```

### `detectedEncodingName`

```cangjie
public func detectedEncodingName(e: DetectedEncoding): String
```

映射为 charset4cj 注册名（`utf-8` / `utf-16le` / `utf-16be` / `gb18030` / `big5` / `shift_jis`）；`Unknown` 返回空串。

### `decodeWithCharset`

```cangjie
public func decodeWithCharset(data: Array<UInt8>, charsetName!: String): String
```

`encodeText` 的输入侧对称出口。编码名大小写不敏感，直通 charset4cj 注册表（UTF-16LE/BE、Big5、Shift_JIS、GBK 等 40+ 种）。

charset4cj 的 decoder **不处理 BOM**，因此本函数按目标编码自动剥离：

- UTF-8 BOM（`EF BB BF`）仅在目标编码为 `utf-8` 时剥离；
- UTF-16LE BOM（`FF FE`）/ UTF-16BE BOM（`FE FF`）在对应编码时剥离 2 字节；
- 其他编码原样送解码器。

```cangjie
import lrc4cj.encoding.*

let text = "[00:12.46]中文歌词"
let bytes = encodeText(text, charsetName: "utf-16le")
// Windows 记事本另存为 UTF-16LE 时会带 FF FE BOM：
let withBom = ArrayList<UInt8>()
withBom.add(0xFF)
withBom.add(0xFE)
for (b in bytes) { withBom.add(b) }
@Expect(decodeWithCharset(withBom.toArray(), charsetName: "utf-16le"), text)
```

**抛出**：`LrcException(EncodingError(..., NoPosition))` —— 编码名无法识别，或解码过程失败。未知名不静默回落。

---

## lrc4cj.encoding — 编码输出（v0.6.0 新增）

### `encodeText`

```cangjie
public func encodeText(text: String, charsetName!: String = "utf-8"): Array<UInt8>
```

`decodeText` 的对称出口：把字符串按指定编码编成字节流。`charsetName` 取 charset4cj 的规范名或其别名，**大小写不敏感**，常用的有：

| 名称 | 说明 |
|---|---|
| `utf-8`（默认） | 输出不含 BOM |
| `gbk` / `gb18030` | 简体中文旧编码（GB18030 是 GBK 超集） |
| `utf-16le` / `utf-16be` | **不写 BOM**；需要 BOM 的消费端（如 Windows 记事本）请自行前置 `FF FE` / `FE FF` |
| `big5` / `shift_jis` | 繁体中文 / 日文 |

完整可选列表以 `charset4cj` 注册表为准（40+ 种，含 EUC-KR / EUC-JP / ISO-2022-JP 等）。

```cangjie
import lrc4cj.encoding.encodeText

let bytes = encodeText("[00:12.46]中文歌词", charsetName: "gbk")
File.writeTo(Path("out.lrc"), bytes)   // 落盘即 GBK 文件
```

**抛出**：`LrcException(EncodingError(..., NoPosition))` —— 编码名无法识别，或编码过程失败。未知名的报错会列出常用名便于自查。

> **为什么不写 BOM**：同一份文本在不同消费端对 BOM 的要求相反（Windows 记事本要 UTF-16 带 BOM，多数播放器却把 BOM 当正文首字符）。库只负责「正文的编码字节」，BOM 这类容器层约定留给调用方。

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

#### `parseWebVttTime`（v0.3.0 新增）

```cangjie
public func parseWebVttTime(s: String): ?Int64
```

解析 WebVTT 时间（`HH:MM:SS.mmm` 或 `MM:SS.mmm`），返回毫秒；失败返回 `None`。与 SRT 的区别：毫秒分隔符为 `.` 而非 `,`，小时部分可选。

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

#### `formatWebVttTime`（v0.3.0 新增）

```cangjie
public func formatWebVttTime(ms: Int64): String
```

毫秒 → WebVTT 时间字符串 `HH:MM:SS.mmm`。负值截断为 0。与 SRT 的区别：毫秒分隔符为 `.` 而非 `,`。

### 格式探测

#### `LyricFormat`（enum）

```cangjie
public enum LyricFormat <: Equatable<LyricFormat> {
    | Lrc
    | Srt
    | WebVtt    // v0.3.0 新增
    | Ass       // v0.4.0 新增
    | Smi       // v0.8.0 新增
    | Ttml      // v0.8.0 新增
    | Unknown
}
```

同样以成员 `operator func ==(rhs: LyricFormat): Bool` 手写判等，不依赖 `@Derive` 宏。

#### `detectFormat`

```cangjie
public func detectFormat(content: Array<UInt8>): LyricFormat
```

探测字节流的歌词/字幕格式。内部对非法 UTF-8 / UTF-16 BOM 使用自动编码检测，仅当完全无法解码时返回 `Unknown`；各解析器的 `parse` 已同步启用 autoDetect，因此探测成功的文件通常可直接解析。

判定顺序（v0.9.1 调整）：

- WebVTT 特征：首行以 `"WEBVTT"` 开头
- LRC 特征：含 `[mm:ss.xx]` **或** `[mm:ss]` 时间标签（先于 `"-->"` 判定，避免歌词正文含 `-->` 时误判为 SRT）
- SRT 特征：含 `"-->"` 且不满足上述条件
- ASS/SSA 特征：含 `[Script Info]` 区段头（v0.4.0 新增）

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
    public func parseText(text: String, fileName!: ?String = None, strict!: Bool = false): Lyrics   // 从文本解析（标准模式）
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
    public func parseText(text: String, fileName!: ?String = None, strict!: Bool = false): Lyrics
}
```

按空行分块，每块：序号行（容错忽略）+ 时间行（含 `-->`）+ 正文行（可多行）。v0.10.0 起 `Start`/`End` 分别写入 `LyricLine.start` / `LyricLine.end`；序列化优先使用真实 `end`。`parse` 自动填充 `fileName` 并启用自动编码检测（GBK 回落）。

### WebVTT 解析器（v0.3.0 新增）

#### `WebVttParser`（class <: DocumentParser<Lyrics>）

```cangjie
public class WebVttParser <: DocumentParser<Lyrics> {
    public init()
    public func parse(path: String): Lyrics
    public func detect(content: Array<UInt8>): Bool
    public func parseText(text: String, fileName!: ?String = None, strict!: Bool = false): Lyrics
}
```

解析 WebVTT 字幕文件。WebVTT 规范要点：

- 首行以 `"WEBVTT"` 开头（必须），可跟空格和注释
- 空行分隔 cue，每个 cue 含可选 identifier + 时间行 + 正文行
- 时间格式 `HH:MM:SS.mmm` 或 `MM:SS.mmm`（毫秒分隔符为 `.`）
- `NOTE` 块为注释，`STYLE` 块为样式定义，均跳过
- cue settings（`align`/`position`/`size`/`line`）在时间行后，解析侧丢弃
- `Start`/`End` 写入 `LyricLine.start` / `LyricLine.end`（v0.10.0）
- 正文中的样式标签（`<c>`/`<b>`/`<i>`/`<u>`）原样保留在 `text` 中
- **容错**（v0.9.3）：cue 之间缺少空行、同一块内出现多条时间行时按时间行切分；只有 `-->` 两侧都能解析成时间才算时间行，正文里的 `-->` 不会误判；`WEBVTT` 头与首条 cue 同块也能解析（v0.9.1）

`parse` 自动填充 `fileName` 并启用自动编码检测（GBK 回落）。

### ASS/SSA 解析器（v0.4.0 新增）

#### `AssParser`（class <: DocumentParser<Lyrics>）

```cangjie
public class AssParser <: DocumentParser<Lyrics> {
    public init()
    public func parse(path: String): Lyrics
    public func detect(content: Array<UInt8>): Bool
    public func parseText(text: String, fileName!: ?String = None, strict!: Bool = false): Lyrics
}
```

解析 ASS/SSA 字幕文件的基础结构。ASS (Advanced SubStation Alpha) / SSA (SubStation Alpha) 格式要点：

- 区段结构：`[Script Info]` / `[V4+ Styles]` / `[Events]`
- `[Events]` 含 `Format:` 和 `Dialogue:` 行
- 时间格式 `H:MM:SS.cc`（百分之一秒）；v0.10.0 起小数位容错：1 位按 0.1s、2 位按 0.01s、3 位及以上按毫秒
- 文本可能含样式标签 `{\b1}粗体{\b0}` 等，基础解析原样保留

**解析范围**（基础解析，不渲染）：
- 提取 `[Events]` 区段的 `Dialogue` 行
- 解析 `Start` 时间 → `LyricLine.start`（毫秒）
- `Start`/`End` 写入 `LyricLine.start` / `LyricLine.end`（v0.10.0 起）
- 文本原样保留（含样式标签），不渲染
- `[Script Info]` 的 `Title` 写入 `meta.title`
- `Comment` 行跳过

**时间转换**：`H:MM:SS` → 毫秒，小数位按位数解析（1 位 ×100、2 位 ×10、3 位及以上按毫秒）。例：`0:00:01.00` → 1000ms，`1:23:45.67` → 5025670ms，`0:00:01.500` → 1500ms。

**Dialogue 行分割**：按 `Format:` 定义的字段数分割前 n-1 个字段（按逗号），第 n 个字段（`Text`）保留剩余部分（可能含逗号）。

`parse` 自动填充 `fileName` 并启用 GBK 回落。

### SMI / TTML 解析器（v0.8.0 新增）

两者均为**解析-only**，序列化请看 `serializeBytes`（对这两种格式抛 `UnsupportedFormat`）。

#### `SmiParser`（class <: DocumentParser<Lyrics>）

```cangjie
public class SmiParser <: DocumentParser<Lyrics> {
    public init()
    public func parse(path: String): Lyrics
    public func detect(content: Array<UInt8>): Bool
    public func parseText(text: String, fileName!: ?String = None, strict!: Bool = false): Lyrics
}
```

解析 SMI / SAMI（Windows Media Player 早期字幕格式）：

- `<SYNC Start=NNNN>` 的 `NNNN` 单位为毫秒，直接作为 `LyricLine.start`；`end` 取下一个 `<SYNC>` 的 Start（末条为 -1，v0.10.0）；
- 每段正文取相邻 `<SYNC>` 之间的内容，剥离 `<P>` / `<FONT>` 等结构标签，`<br>` 转换行，`&amp;` 等实体还原；
- `<TITLE>` 写入 `meta.title`，无标题时由 `fileName` 兜底；
- 无 `Start` 或值非数字的 `<SYNC>` 跳过。

#### `TtmlParser`（class <: DocumentParser<Lyrics>）

```cangjie
public class TtmlParser <: DocumentParser<Lyrics> {
    public init()
    public func parse(path: String): Lyrics
    public func detect(content: Array<UInt8>): Bool
    public func parseText(text: String, fileName!: ?String = None, strict!: Bool = false): Lyrics
}
```

解析 TTML / DFXP（XML 定时文本标准）的 `<p begin="...">` 元素。`begin` 支持：

| 形式 | 示例 | 换算 |
|---|---|---|
| 完整时钟 | `00:00:01.000` | 复用 `parseSrtTime` |
| 省略小时 | `00:02.500` | 复用 `parseWebVttTime` |
| 无小数时钟 | `00:00:05` | 补 `.000` 后解析 |
| 裸秒（Apple Music / AMLL） | `1.278` | 按秒 ×1000 取整（v0.9.2 新增） |
| 偏移 | `1.5s` / `1500ms` / `1m30s` / `2h` | 按单位累加；`ms` 优先于 `m` 处理 |
| 帧 | `10f` | `10 * 1000 / frameRate`；帧率取 `ttp:frameRate`，缺省 30fps |

**逐字与译文**（v0.9.3 新增）：`<p>` 内的 `<span begin="...">` 会转为 `LyricWord`（`start` 取 `begin`，`text` 取 span 内文本），得到增强歌词；`ttm:role="x-translation"` 的译文 span 会从原文中移除，并以换行附在行文本之后（`原文\n译文`），不丢失译文。无 `begin` 的 span 仅剥离标签。

**元数据**（v0.9.3 新增）：除 `<title>` 外，还读取 AMLL / Apple Music 的 `<amll:meta key="..." value="..."/>`，把 `musicName` / `artists` / `album` 映射到 `meta.title` / `meta.artist` / `meta.album`（多个 `artists` 以 `/` 连接，值保留原始大小写）。

`<span>` 等行内标签剥离，`<br>` 转换行；`<p>` 的 `end` 写入 `LyricLine.end`，缺失时用 `begin + dur`，都无则 -1（v0.10.0）；`<title>` 写入 `meta.title`。
无 `begin` 的 `<p>` 跳过；`Lyrics` 构造时按 `start` 升序稳定排序。

### 序列化器

#### `serializeLrc`

```cangjie
public func serializeLrc(lyrics: Lyrics): String
```

将 `Lyrics` 序列化为 LRC 文本。输出：元数据行 + `[mm:ss.cc]text` 行。增强行输出 `<mm:ss.cc>word` 逐字标记，并保留 `<time>` 之前的普通文本前缀（v0.9.1 修复）；`words` 与 `text` 失配时退化为纯文本行，保证文本不丢失。

> **毫秒精度**（v0.9.3）：毫秒为 10 的整数倍时输出两位厘秒（`[00:16.28]`），否则输出三位毫秒（`[00:15.525]`），因此 `parse → serializeLrc → parse` 时间完全一致；真实 AMLL 文件 47 行往返由 41 行时间偏移降为 0。

> **offset 往返**（v0.9.1 修复）：解析时 `[offset:N]` 已加到行/词时间上，序列化时写回原始时间（减去 `N`）并保留 `[offset:N]` 标签，因此 `parse → serializeLrc → parse` 时间不变。
>
> `meta.extra` 按 key 排序输出，保证跨进程/多次序列化结果稳定。

#### `serializeSrt`

```cangjie
public func serializeSrt(lyrics: Lyrics, defaultLastDurationMs!: Int64 = 3000): String
```

将 `Lyrics` 序列化为 SRT 文本。结束时间：优先使用 `line.end`（v0.10.0，须 `> start`）；否则非末行用下一行 `start`（若 `<=` 当前行 `start` 则回退到默认时长），末行用 `start + defaultLastDurationMs`。

#### `lrcToSrt` / `srtToLrc`

```cangjie
public func lrcToSrt(lyrics: Lyrics, defaultLastDurationMs!: Int64 = 3000): String
public func srtToLrc(lyrics: Lyrics): String
```

便捷转换函数。`srtToLrc` 丢弃 end 信息，仅用 start。

#### `serializeWebVtt`（v0.3.0 新增）

```cangjie
public func serializeWebVtt(lyrics: Lyrics, defaultLastDurationMs!: Int64 = 3000): String
```

将 `Lyrics` 序列化为 WebVTT 文本。输出：`WEBVTT` 头 + 空行 + cue 块（时间行 + 正文）。结束时间估算逻辑同 `serializeSrt`。

#### `lrcToWebVtt` / `webVttToLrc`（v0.3.0 新增）

```cangjie
public func lrcToWebVtt(lyrics: Lyrics, defaultLastDurationMs!: Int64 = 3000): String
public func webVttToLrc(lyrics: Lyrics): String
```

便捷转换函数。`webVttToLrc` 丢弃 end 信息，仅用 start。

#### `DEFAULT_LAST_DURATION_MS`

```cangjie
public let DEFAULT_LAST_DURATION_MS = Int64(3000)
```

默认末行时长（毫秒），用于 LRC→SRT 转换时估算最后一行的结束时间。

#### `serializeBytes`（v0.6.0 新增）

```cangjie
public func serializeBytes(lyrics: Lyrics, format!: LyricFormat,
    outputEncoding!: String = "utf-8",
    defaultLastDurationMs!: Int64 = DEFAULT_LAST_DURATION_MS): Array<UInt8>
```

一步产出可直接写盘的字节流：先按 `format` 序列化（`Lrc` / `Srt` / `WebVtt`），再按 `outputEncoding` 编码。

**分层约定**：`serializeLrc` / `serializeSrt` / `serializeWebVtt` 一律返回 `String`，**不假设任何落盘编码**；需要字节时才用本函数（或自行调 `encodeText`）。这样「文本长什么样」与「字节长什么样」是两件独立的事。

```cangjie
import lrc4cj.core.serializeBytes

let bytes = serializeBytes(lyrics, format: LyricFormat.Srt, outputEncoding: "gbk")
File.writeTo(Path("out.srt"), bytes)
```

**抛出**：`LrcException(UnsupportedFormat(...))` —— `format` 为 `Ass`（ASS/SSA 当前只支持解析，不支持序列化）或 `Unknown`；`LrcException(EncodingError(...))` —— 编码名无法识别。

---

## lrc4cj.core — 严格模式（v0.10.0 新增）

默认所有解析器为**宽松模式**：无法解析的时间戳、无时间轴的块或未知标签会被静默跳过。传入 `strict: true` 可改为抛错：

```cangjie
public func parseText(text: String, fileName!: ?String = None, strict!: Bool = false): Lyrics
// 六个解析器（Lrc / Srt / WebVtt / Ass / Smi / Ttml）签名一致
```

| 解析器 | 严格模式下的报错 |
|---|---|
| `LrcParser` | 无时间戳且非元数据的行：以 `[` 开头抛 `InvalidTimestamp`，否则 `MalformedLine`；均带 `ErrorPosition(line, byteOffset)` |
| `SrtParser` | 无 `-->` 的块抛 `MalformedLine`；start 解析失败抛 `InvalidTimestamp` |
| `WebVttParser` | 块内含 `-->` 却没有任何 cue 解析成功时抛 `MalformedLine` |
| `AssParser` | `Dialogue` 字段不全抛 `MalformedLine`；Start 非法抛 `InvalidTimestamp` |
| `SmiParser` | `<SYNC Start=...>` 的 Start 非法抛 `InvalidTimestamp` |
| `TtmlParser` | `<p begin="...">` 的 begin 无法解析抛 `MalformedLine` |

错误类型为 `LrcException`，内部 `ParseError` 携带文本与位置：

```cangjie
try {
    LrcParser().parseText("no timestamp", strict: true)
} catch (e: LrcException) {
    println(e.error.message())   // 带行号/字节偏移（LRC）
}
```

> `parse(path, strict: true)` 与 `parseText(..., strict: true)` 等价；`parse(path)` 默认宽松。
## lrc4cj.core — 导出器（v0.3.0 新增）

### `exportJson`

```cangjie
public func exportJson(lyrics: Lyrics): String
```

将 `Lyrics` 导出为 JSON 字符串。输出格式：

```json
{
  "meta": {
    "title": "...", "artist": "...", "album": "...", "author": "...", "offset": 0, "length": 0,
    "extra": { "re": "..." }
  },
  "enhanced": false,
  "lines": [
    { "start": 12460, "text": "...", "words": [ { "start": 12460, "text": "..." } ] },
    ...
  ]
}
```

> v0.9.1 起输出 `meta.extra`（按 key 排序）与每行的 `words`（普通行为空数组）。手动构建 JSON 字符串，不依赖 `stdx.json`，保持轻量无额外依赖。字符串值经 JSON 转义（`"` / `\` / `\n` / `\r` / `\t`）。

### `exportCsv`

```cangjie
public func exportCsv(lyrics: Lyrics): String
```

将 `Lyrics` 导出为 CSV 字符串。列：`index, start_ms, start_time, text`。`start_time` 为 LRC 格式 `mm:ss.cc`，便于人工阅读。`text` 字段按 CSV 规范转义（含逗号/引号/换行时用双引号包裹，内部引号加倍）。

### `exportPlainText`

```cangjie
public func exportPlainText(lyrics: Lyrics): String
```

将 `Lyrics` 导出为纯文本（每行一首歌词，不含时间戳）。

---

## lrc4cj.core — 流式解析（v0.3.0 新增）

流式解析：逐行回调，库**不持有全部行**。适用于大文件处理与低内存场景。

> **内存契约**（v0.12.0 订正）：LRC 流式解析只维护单行缓冲，内存为 **O(单行缓冲)**；SRT / WebVTT 按空行分块流式处理，一次只保留当前字幕块，内存为 **O(单个字幕块)**；ASS/SSA 逐行扫描（O(单行)）。SMI/SAMI 与 TTML/DFXP 依赖整段已解码文本来定位 `<SYNC>` / `<p>`，额外内存为 **O(单段正文)**（不累积生成的 `LyricLine`）。不保证全局有序（调用方如需有序须自行排序）。不自动应用 `offset`（`offset` 标签可能在行之后出现，流式模式下行已通过回调发出）。返回 `LyricMeta` 供调用方后处理。

### `parseLrcStream`

```cangjie
public func parseLrcStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta
```

LRC 流式解析：逐行扫描，遇到时间标签行即通过 `onLine` 回调发出。元数据标签写入返回的 `LyricMeta`。多时间戳行展开为多次回调。不排序、不应用 offset。

### `parseSrtStream`

```cangjie
public func parseSrtStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta
```

SRT 流式解析：按空行分块，每块解析后通过 `onLine` 回调发出。SRT 无元数据标签，返回空 `LyricMeta`。

### `parseWebVttStream`

```cangjie
public func parseWebVttStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta
```

WebVTT 流式解析：逐行扫描，遇到可解析的时间行（`start --> end`，两侧都能解析为时间）即回调上一条 cue，
块内多条时间行、cue 之间缺少空行、正文包含 `-->` 均可正确处理。`NOTE` / `STYLE` 块跳过。返回空 `LyricMeta`。

### `parseAssStream`（v0.12.0 新增）

```cangjie
public func parseAssStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta
```

ASS/SSA 流式解析：逐行扫描 `[Events]` 的 `Dialogue:` 行并经 `onLine` 回调；`Format:` 行决定字段索引，
`Title:` 写入返回的 `LyricMeta`。与 `AssParser` 共用同一套扫描逻辑，结果与批量解析一致。

### `parseSmiStream`（v0.12.0 新增）

```cangjie
public func parseSmiStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta
```

SAMI 流式解析：每个 `<SYNC Start=毫秒>` 到下一个 `<SYNC>` 之间的正文作为一个 `LyricLine` 回调，
`<TITLE>` 写入 `LyricMeta`。需要整段已解码文本（内部按 `<SYNC>` 顺序单趟扫描）。

### `parseTtmlStream`（v0.12.0 新增）

```cangjie
public func parseTtmlStream(text: String, onLine: (LyricLine) -> Unit): LyricMeta
```

TTML/DFXP 流式解析：逐个 `<p>` 元素回调，支持逐字 `<span begin>`、`x-translation` 译文与 `amll:meta`
元数据；内存额外为 O(单段正文)，不累积生成的 `LyricLine`。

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

## lrc4cj.id3 — MP3 内嵌歌词（v0.8.0 新增）

从 MP3 的 ID3v2 标签中读取 USLT（v2.3/v2.4）/ ULT（v2.2）帧，以及 SYLT（v2.3/v2.4）/ SLT（v2.2）同步歌词帧。**只读，不写回标签**。

### `Id3Lyrics`（struct）

| 字段 | 类型 | 说明 |
|---|---|---|
| `version` | `Int64` | ID3v2 主版本号：2 / 3 / 4 |
| `language` | `String` | ISO-639-2 语言码，如 `eng` / `zho` |
| `description` | `String` | 帧描述（可能为空） |
| `text` | `String` | 原始歌词文本 |
| `lyrics` | `Lyrics` | 按文本内容自动分派解析器后的结果 |

### `parseId3Lyrics`

```cangjie
public func parseId3Lyrics(path: String): ?Id3Lyrics
```

读取文件并解析。IO 失败抛 `LrcException(IoError)`；无 ID3 标签或无歌词帧返回 `None`。

### `parseId3LyricsBytes`

```cangjie
public func parseId3LyricsBytes(data: Array<UInt8>): ?Id3Lyrics
```

从内存字节解析（适合已经读入文件或网络流的场景）。无标签/无歌词帧/文本解码失败返回 `None`。

**支持范围**：syncsafe 标签/帧大小（v2.4）、扩展头跳过、文本编码 0=Latin-1 / 1=UTF-16 with BOM /
2=UTF-16BE / 3=UTF-8；**unsynchronisation**（v0.9.3）：标签级（头 flags 0x80）与 v2.4 帧级（帧 flags2 0x02）
均会把 `FF 00` 还原为 `FF`；遇到空歌词帧会继续找下一个 USLT/ULT 帧。

**歌词分派**：提取出的文本交给 `detectFormat`，按 LRC / SRT / WebVTT 选择解析器；无法识别时按纯文本
（`LrcParser().parsePlain`，时间轴置 0）。CLI 对 `.mp3` 扩展名在格式探测之前先尝试 ID3 提取，
避免 USLT 正文里的 `[mm:ss.xx]` 把二进制文件误判成 LRC。

### `Id3Sylt`（struct，v0.12.0 新增）

| 字段 | 类型 | 说明 |
|---|---|---|
| `version` | `Int64` | ID3v2 主版本号：2 / 3 / 4 |
| `language` | `String` | ISO-639-2 语言码 |
| `description` | `String` | 内容描述（同时写入返回 `Lyrics` 的 `meta.title`） |
| `contentType` | `UInt8` | SYLT 内容类型（1=歌词，其余值透传） |
| `timestampFormat` | `UInt8` | 1=MPEG 帧（毫秒），2=MPEG 帧号 |
| `lyrics` | `Lyrics` | 每条同步歌词生成一行，`start` 为毫秒时间戳 |

### `parseId3Sylt`（v0.12.0 新增）

```cangjie
public func parseId3Sylt(path: String): ?Id3Sylt
```

读取文件并解析 SYLT/SLT 帧。IO 失败抛 `LrcException(IoError)`；无标签或无同步歌词帧返回 `None`。

### `parseId3SyltBytes`（v0.12.0 新增）

```cangjie
public func parseId3SyltBytes(data: Array<UInt8>): ?Id3Sylt
```

从内存字节解析。`timestampFormat == 1` 时直接使用毫秒时间戳；`timestampFormat == 2`（MPEG 帧号）因缺少
每帧采样数与采样率，`start` 暂置 0（不猜测），文本仍完整保留。SYLT 帧内的空文本条目会被跳过。

---

## lrc4cj.plugin — 插件化注册表（v0.9.0 新增）

把「格式 → 解析器 / 序列化器 / 扩展名」的硬编码分派改为可注册、可覆盖的注册表。
内置实现在构造时自动注册，因此默认行为与直接调用各 `Parser` / `serializeXxx` 一致。
所有读写由 `Mutex` 保护。

### `ParserRegistry`

```cangjie
public class ParserRegistry {
    public init()
    public func register(format: LyricFormat, parser: DocumentParser<Lyrics>): Unit
    public func registerExtension(ext: String, format: LyricFormat): Unit
    public func parserFor(format: LyricFormat): ?DocumentParser<Lyrics>
    public func formatForExtension(ext: String): ?LyricFormat
    public func detectFormat(path: String): LyricFormat
    public func parse(path: String): Lyrics
}
```

- 构造时注册 6 种内置解析器（LRC / SRT / WebVTT / ASS / SMI / TTML）与 8 个扩展名映射；
- `register` 按格式覆盖，`registerExtension` 按扩展名覆盖（大小写不敏感，可带前导点）；
- `detectFormat(path)` 先按文件内容探测，失败时按扩展名兜底；
- 未注册格式的 `parse` 抛 `LrcException(UnsupportedFormat)`。

```cangjie
import lrc4cj.plugin.*

let registry = ParserRegistry()
registry.register(LyricFormat.Lrc, MyCustomParser())   // 覆盖内置 LRC 解析器
registry.registerExtension(".lrcx", LyricFormat.Lrc)   // 新增扩展名别名
let lyrics = registry.parse("song.lrcx")
```

### `SerializerRegistry`

```cangjie
public class SerializerRegistry {
    public init()
    public func register(format: LyricFormat, serializer: (Lyrics) -> String): Unit
    public func serializerFor(format: LyricFormat): ?(Lyrics) -> String
    public func serialize(lyrics: Lyrics, format: LyricFormat): String
}
```

- 构造时注册 LRC / SRT / WebVTT 序列化器；
- `serialize` 对未注册格式（如 ASS / SMI / TTML）抛 `LrcException(UnsupportedFormat)`；
- 序列化结果是字符串；如需按编码写盘，再用 `serializeBytes` 或 `encodeText`。

### `LyricFormat.ToString`

`LyricFormat` 现实现 `ToString`，返回 `LRC` / `SRT` / `WebVTT` / `ASS/SSA` / `SMI/SAMI` / `TTML/DFXP` / `Unknown`。

---

## lrc4cj.async — 异步解析（v0.9.0 新增）

把同步解析器包装为 `spawn` + `Future<Lyrics>` 入口。仓颉 std.io 是同步 IO，
但 M:N 线程模型下可把阻塞读取与解析放到独立仓颉线程，不阻塞调用方。

### `parseAsync`

```cangjie
public func parseAsync(path: String): Future<Lyrics>
```

在独立线程中完成格式探测与解析（内部走 `ParserRegistry` 默认注册项）。

### `parseAsyncWith` / `parseBatchAsyncWith`（v0.9.3 新增）

```cangjie
public func parseAsyncWith(registry: ParserRegistry, path: String): Future<Lyrics>
public func parseBatchAsyncWith(registry: ParserRegistry, paths: Array<String>): Array<Future<Lyrics>>
```

与 `parseAsync` / `parseBatchAsync` 相同，但使用调用方传入的 `ParserRegistry`，因此自定义注册的格式、
扩展名与解析器在异步入口同样生效：

```cangjie
let registry = ParserRegistry()
registry.register(LyricFormat.Lrc, CustomLrcParser())
let lyrics = parseAsyncWith(registry, "song.lrc").get()
```

`parseAsync(path)` 等价于 `parseAsyncWith(ParserRegistry(), path)`（每次新建默认注册表）。

### `parseTextAsync`

```cangjie
public func parseTextAsync(text: String, format: LyricFormat): Future<Lyrics>
```

异步解析文本；`format` 必须是具体格式，`Unknown` 会抛 `UnsupportedFormat`。

### `parseBatchAsync` / `waitAll`

```cangjie
public func parseBatchAsync(paths: Array<String>): Array<Future<Lyrics>>
public func waitAll(futures: Array<Future<Lyrics>>): Array<Lyrics>
```

并行启动多个解析任务，结果与输入顺序一致。`waitAll` 遇到任一任务异常会重新抛出，
但其余任务仍继续运行。

```cangjie
import lrc4cj.async.*

let futures = parseBatchAsync(["a.lrc", "b.srt"])
let lyricsList = waitAll(futures)   // 阻塞等待，顺序与输入一致
```

> 注意：主线程退出会杀死未完成的仓颉线程，调用方必须 `get()` / `waitAll()` 等待；
> 子线程异常在 `get()` 处重新抛出。超大文件集合请自行分批以控制并发数。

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

`detectBom` 只判断 BOM 类型；能否解码取决于 `decodeText` 的参数（默认严格 UTF-8，`autoDetect: true` 时按 BOM/启发式解码）。

```cangjie
import lrc4cj.encoding.*
import lrc4cj.model.*
import std.fs.*

main() {
    let bytes = File.readFrom(Path("song.lrc"))
    match (detectBom(bytes)) {
        case Some(BomKind.Utf8)    => println("UTF-8 BOM")
        case Some(BomKind.Utf16Le) => println("UTF-16LE BOM（autoDetect 时可解码）")
        case Some(BomKind.Utf16Be) => println("UTF-16BE BOM（autoDetect 时可解码）")
        case None                  => println("无 BOM（按 UTF-8 处理）")
    }
    // 解码：默认严格 UTF-8，非法编码抛 LrcException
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
        case LyricFormat.WebVtt  => println("WebVTT 格式")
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

    // 音轨序号前缀剥离（默认开启）
    let guess2 = parseFileName("01 - 海底.lrc", FileNameOrder.TitleFirst)
    println("${guess2.title} / ${guess2.artist}")  // 海底 /

    // 关闭剥离（避免误伤如 "21 Guns - Green Day"）
    let guess3 = parseFileName("21 Guns - Green Day.lrc", FileNameOrder.TitleFirst, stripTrackNumber: false)
    println("${guess3.title} / ${guess3.artist}")  // 21 Guns / Green Day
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

### 13. WebVTT 解析与互转（v0.3.0 新增）

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let text = "WEBVTT\n\n00:00:01.000 --> 00:00:02.000\n第一行\n\n00:00:03.000 --> 00:00:04.000\n第二行"
    let lyrics = WebVttParser().parseText(text)
    for (line in lyrics.lines) {
        println("${formatWebVttTime(line.start)}  ${line.text}")
    }
    // WebVTT → LRC
    let lrcText = webVttToLrc(lyrics)
    println(lrcText)
    // LRC → WebVTT
    let lrcLyrics = LrcParser().parseText("[00:05.00]第五行")
    let vttText = lrcToWebVtt(lrcLyrics)
    println(vttText)
}
```

### 14. 歌词编辑（v0.3.0 新增）

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let lyrics = LrcParser().parseText("[00:12.46]海风吹过沙滩\n[00:16.28]浪花拍打海岸\n[00:16.28]浪花拍打海岸")
    let edited = LyricsEditor(lyrics)
        .offset(500)           // 全体 +500ms
        .deduplicate()         // 去除重复行
        .removeEmptyLines()    // 去除空行
        .setTitle("海底")
        .setArtist("凤凰传奇")
        .build()
    for (line in edited.lines) {
        println("${formatLrcTime(line.start)}  ${line.text}")
    }
    println("歌名: ${edited.meta.title}")
}
```

### 15. Builder 模式构造（v0.3.0 新增）

```cangjie
import lrc4cj.model.*
import lrc4cj.core.*
import std.collection.*

main() {
    let lyrics = LyricsBuilder()
        .title("海底").artist("凤凰传奇").album("海底")
        .line(12460, "海风吹过沙滩")
        .line(16280, "浪花拍打海岸")
        .build()
    println("歌名: ${lyrics.meta.title}")
    println(serializeLrc(lyrics))

    // 构造增强（逐字）行
    let words = ArrayList<LyricWord>([LyricWord(1000, "海"), LyricWord(1500, "底")])
    let enhanced = LyricsBuilder()
        .enhancedLine(1000, words)
        .build()
    println("增强: ${enhanced.enhanced}")
}
```

### 16. JSON / CSV 导出（v0.3.0 新增）

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let lyrics = LrcParser().parseText("[ti:海底]\n[ar:凤凰传奇]\n[00:12.46]海风吹过沙滩\n[00:16.28]浪花拍打海岸")
    // JSON 导出
    let json = exportJson(lyrics)
    println(json)
    // CSV 导出
    let csv = exportCsv(lyrics)
    println(csv)
    // 纯文本导出
    let plain = exportPlainText(lyrics)
    println(plain)
}
```

### 17. 流式解析（v0.3.0 新增）

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*
import std.collection.*

main() {
    let text = "[ti:海底]\n[ar:凤凰传奇]\n[00:12.46]海风吹过沙滩\n[00:16.28]浪花拍打海岸"
    // 逐行回调，库不持有全部行
    let collected = ArrayList<LyricLine>()
    let meta = parseLrcStream(text, { line: LyricLine =>
        collected.add(line)
    })
    println("歌名: ${meta.title}")    // 海底
    println("歌手: ${meta.artist}")   // 凤凰传奇
    println("行数: ${collected.size}") // 2
    // 注意：流式模式不排序、不应用 offset
}

### 18. 逐字定位（v0.4.0 新增）

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let text = "[00:01.00]<00:01.00>海<00:01.50>底<00:02.00>世<00:02.50>界"
    let lyrics = LrcParser().parseText(text)
    // 逐字定位：给定播放位置，返回当前行+字索引
    match (lyrics.locateWord(1800)) {
        case Some(pos) =>
            let line = lyrics.lines[pos.lineIndex]
            println("行 ${pos.lineIndex}, 字 ${pos.wordIndex}")
            if (line.isEnhanced()) {
                println("当前字: ${line.words[pos.wordIndex].text}")  // 底
            }
        case None => println("尚未到首行")
    }
    // 便捷方法：直接获取当前字
    match (lyrics.currentWord(1800)) {
        case Some(word) => println("当前字: ${word.text}")  // 底
        case None => ()
    }
}
```

### 19. 播放器同步器（v0.4.0 新增）

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let text = "[00:01.00]<00:01.00>海<00:01.50>底<00:02.00>世<00:02.50>界"
    let lyrics = LrcParser().parseText(text)
    let sync = LyricsSynchronizer(lyrics)
        .onLineChange({ idx, line => println("▶ 行 ${idx}: ${line.text}") })
        .onWordChange({ lineIdx, word => println("  字: ${word.text}") })
    // 模拟播放循环
    var t = Int64(0)
    while (t < 3000) {
        sync.update(t)
        t += 500
    }
    // 重置后下次 update 会重新触发回调
    sync.reset()
}
```

### 20. 双语歌词配对（v0.4.0 新增）

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*
import std.collection.*

main() {
    // 双语 LRC：同时间戳两行（原文+翻译）
    let text = "[00:12.46]海风吹过沙滩\n[00:12.46]Sea wind blows\n[00:16.28]浪花拍打海岸"
    let lyrics = LrcParser().parseText(text)
    // 配对为双语行
    let pairs = pairBilingual(lyrics.lines)
    for (pair in pairs) {
        println("原文: ${pair.original.text}")
        match (pair.translation) {
            case Some(t) => println("翻译: ${t.text}")
            case None => println("(无翻译)")
        }
    }
    // 提取所有翻译文本
    let translations = extractTranslations(lyrics.lines)
    for ((idx, text) in translations) {
        println("行 ${idx}: ${text}")
    }
}
```

### 21. ASS/SSA 解析（v0.4.0 新增）

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let text = "[Script Info]\nTitle: 测试字幕\n\n[V4+ Styles]\nFormat: Name, Fontname, Fontsize\nStyle: Default,Arial,20\n\n[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\nDialogue: 0,0:00:01.00,0:00:03.00,Default,,0,0,0,,第一行字幕\nDialogue: 0,0:00:04.50,0:00:06.00,Default,,0,0,0,,第二行字幕"
    let lyrics = AssParser().parseText(text)
    println("标题: ${lyrics.meta.title}")  // 测试字幕
    for (line in lyrics.lines) {
        println("${line.start}ms  ${line.text}")
    }
    // 格式探测
    let bytes = text.toArray()
    match (detectFormat(bytes)) {
        case LyricFormat.Ass => println("ASS 格式")
        case _ => println("其他格式")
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
| `parseFileName(path, order, stripTrackNumber!)` | `lrc4cj.model` | 纯函数，从路径推断 title/artist，可选剥离音轨序号前缀 |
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
---

## v0.3.0 变更摘要

### 新增 API

| API | 包 | 说明 |
|---|---|---|
| `WebVttParser`（class） | `lrc4cj.core` | WebVTT 字幕解析器 |
| `parseWebVttTime(s)` | `lrc4cj.core` | 解析 WebVTT 时间（`HH:MM:SS.mmm` / `MM:SS.mmm`） |
| `formatWebVttTime(ms)` | `lrc4cj.core` | 毫秒 → WebVTT 时间字符串 |
| `serializeWebVtt(lyrics)` | `lrc4cj.core` | 序列化为 WebVTT 文本 |
| `lrcToWebVtt(lyrics)` | `lrc4cj.core` | LRC → WebVTT 便捷转换 |
| `webVttToLrc(lyrics)` | `lrc4cj.core` | WebVTT → LRC 便捷转换 |
| `LyricFormat.WebVtt` | `lrc4cj.core` | 格式枚举新增 WebVTT |
| `LyricsEditor`（class） | `lrc4cj.model` | 链式歌词编辑器（增删改行/合并/拆分/偏移/缩放/排序/去重） |
| `LyricsBuilder`（class） | `lrc4cj.model` | 链式 Builder 模式构造 Lyrics |
| `exportJson(lyrics)` | `lrc4cj.core` | 导出为 JSON 字符串 |
| `exportCsv(lyrics)` | `lrc4cj.core` | 导出为 CSV 字符串 |
| `exportPlainText(lyrics)` | `lrc4cj.core` | 导出为纯文本 |
| `parseLrcStream(text, onLine)` | `lrc4cj.core` | LRC 流式解析（逐行回调） |
| `parseSrtStream(text, onLine)` | `lrc4cj.core` | SRT 流式解析 |
| `parseWebVttStream(text, onLine)` | `lrc4cj.core` | WebVTT 流式解析 |

### 变更 API

| API | 包 | 说明 |
|---|---|---|
| `parseFileName(path, order, stripTrackNumber!)` | `lrc4cj.model` | 新增 `stripTrackNumber` 命名参数（默认 `true`），开启时剥离文件名开头的音轨序号前缀 |

### 行为变更

`parseFileName` 默认开启音轨序号前缀剥离（`stripTrackNumber: true`）。对于文件名以 2~3 位数字 + 强分隔符开头的场景（如 `"01 - 海底.lrc"`），推断结果会与 v0.2.0 不同。如需保持旧行为，传入 `stripTrackNumber: false`。

### 无 Breaking Change

v0.3.0 全部为新增 API 或新增带默认值的命名参数，不破坏现有调用，与 v0.2.0 源码兼容。

### 测试覆盖

单元测试从 88 个增至 **138 个**（新增 50 个：WebVTT 12 + 编辑器 11 + 导出器 6 + Builder 5 + 流式解析 6 + stripTrackNumber 10）。

---

## v0.4.0 变更摘要

### 新增 API

| API | 包 | 说明 |
|---|---|---|
| `WordPosition`（struct） | `lrc4cj.model` | 逐字定位结果（行索引+字索引） |
| `Lyrics.locateWord(timeMs)` | `lrc4cj.model` | 逐字定位：返回当前行索引+当前字索引 |
| `Lyrics.currentWord(timeMs)` | `lrc4cj.model` | 便捷获取当前正在高亮的字 |
| `LyricsSynchronizer`（class） | `lrc4cj.model` | 播放器同步器（行/字变化检测+事件回调） |
| `BilingualPair`（struct） | `lrc4cj.model` | 双语行对（原文+翻译+额外行） |
| `pairBilingual(lines)` | `lrc4cj.model` | 将歌词行按时间戳配对为双语行 |
| `extractTranslations(lines)` | `lrc4cj.model` | 提取所有翻译文本 |
| `AssParser`（class） | `lrc4cj.core` | ASS/SSA 字幕基础解析器 |
| `LyricFormat.Ass` | `lrc4cj.core` | 格式枚举新增 ASS/SSA |

### 无 Breaking Change

v0.4.0 全部为新增 API，不破坏现有调用，与 v0.3.0 源码兼容。

### 测试覆盖

单元测试从 138 个增至 **188 个**（新增 50 个：逐字定位 12 + 同步器 11 + 双语配对 7 + ASS 解析 10 + 模糊/属性测试 10）。