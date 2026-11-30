# 更新日志

本项目的所有重要变更都记录在此文件。

格式基于 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，
版本遵循 [语义化版本](https://semver.org/lang/zh-CN/)。

> ⚠️ **0.x 阶段说明**：minor 版本号（如 0.2.0 → 0.3.0）**可能包含 breaking change**。
> 生产环境请锁定精确版本，升级前请阅读本文件的「迁移说明」小节。

---

## [0.12.0]（2026-11-30）

### Added
- `parseAssStream` / `parseSmiStream` / `parseTtmlStream`：ASS/SSA、SMI、TTML 流式解析（批量与流式共用单趟扫描实现）
- `Id3Sylt` / `parseId3Sylt` / `parseId3SyltBytes`：读取 SYLT（v2.2 为 SLT）同步歌词帧
- GitHub Actions 增加 cjlint 报告步骤（`continue-on-error`，不阻塞构建）

### Changed
- ASS/SMI/TTML 解析器重构为 `xxxInto(..., onLine)` 形式，流式与批量解析结果保持一致
- ID3 USLT/ULT 读取重构为 `collectFrames`，SYLT 复用同一套帧遍历与 unsynchronisation 处理

### Tests
- 新增 `v012_test.cj` 9 例，329 → 338

## [0.11.0]（2026-11-30）

### Added
- `parse(path, strict: true)`：六个解析器文件入口支持严格模式
- `analyzeEncoding` / `EncodingGuess` / `EncodingCandidate`：编码检测置信度与候选列表

### Tests
- 新增 `v011_test.cj` 7 例，322 → 329

## [0.10.0]（2026-11-29）

### Added
- `LyricLine.end`（行结束毫秒，`-1` 未知）与 `durationMs()`；SRT/WebVTT/ASS/SMI/TTML 解析填充结束时间
- 严格模式：六个解析器 `parseText(..., strict: true)` 抛 `LrcException`（LRC 带 `ErrorPosition` 行号/字节偏移）
- `LyricsBuilder.line/enhancedLine/enhancedLineFromPairs` 新增 `end` 参数

### Changed
- `serializeSrt` / `serializeWebVtt` 优先使用真实 `line.end`，缺失时才回落到下一行起点或默认时长
- `LyricsEditor` 的 update/merge/split/offset/scaleTime 同步维护 `end`
- `exportJson` 新增每行 `end` 字段

### Fixed
- ASS 时间小数位容错：3 位及以上按毫秒解析（原 `centi * 10` 放大 10 倍）

### Tests
- 新增 `v0100_test.cj` 20 例，302 → 322
## [0.9.3]（2026-11-29）

### Added

- **TTML 逐字时间**：`<p>` 内的 `<span begin="...">` 转为 `LyricWord`，得到增强歌词；`ttm:role="x-translation"`
  译文从原文移除并以换行附在行文本后，不再与原文混排。真实 AMLL 文件解析出 137 / 602 个逐字时间。
- **TTML / AMLL 元数据**：读取 `<amll:meta key="musicName|artists|album">` 映射到 `meta.title/artist/album`
  （多个 artists 以 `/` 连接），Apple Music / AMLL 导出文件不再丢标题与歌手。
- **`parseAsyncWith` / `parseBatchAsyncWith`**：异步入口可注入自定义 `ParserRegistry`，修复 `parseAsync`
  每次新建默认注册表、用户注册项不生效的问题。

### Changed

- **LRC 序列化保留毫秒**：毫秒为 10 的整数倍时仍输出两位厘秒，否则输出三位毫秒，`parse → serializeLrc → parse`
  时间完全一致；真实文件 47 行往返由 41 行时间偏移降为 0。
- **WebVTT 容错**：块内多条时间行、cue 间缺空行、正文含 `-->` 时不再整块丢弃，批量与流式统一按
  「两侧都能解析成时间」切分 cue。

### Fixed

- **ID3 只取首个 USLT/ULT**：遇到空歌词帧会继续找下一个；支持标签级（flags 0x80）与 v2.4 帧级
  （flags2 0x02）unsynchronisation，`FF 00` 还原为 `FF`。

### Tests

- 新增 `src/test/v093_test.cj`（10 例），覆盖 TTML 逐字/译文/元数据、LRC 毫秒、VTT 容错、ID3 unsync 与空帧、
  异步注册表注入；TOTAL 292 → 302，全部通过。

---

## [已发布]（0.9.2）

### Fixed

- **TTML 裸秒 `begin` 被静默丢弃**：Apple Music / AMLL 导出的 TTML 常直接以秒为单位写 `begin`（如
  `begin="1.278"`），此前只识别时钟形式与带 `h/m/s/f/ms` 单位的偏移，导致真实文件中的行被丢弃
  （实测 AMLL 两个文件分别只解析出 6/18、53/78 行）。现将纯数字按秒 ×1000 取整解析，同两个文件
  解析结果恢复为 18/18、78/78。

### Tests

- 新增 `TtmlParserTests.bareSecondsBegin` 用例；TOTAL 291 → 292。

---

## [已发布]（0.9.1）

### Fixed

- **LRC offset 二次平移**：解析 `[offset:N]` 时已把 N 加到行/逐字时间，`serializeLrc` 又输出 `[offset:N]`，
  导致 `parse → serialize → parse` 时间翻倍。现序列化写回原始时间（行/词时间减 N）并保留标签，往返时间不变。
- **增强 LRC 文本丢失**：`serializeLrc` 只输出 `words`，丢弃 `<time>` 之前的普通文本前缀；现按
  `line.text.endsWith(words) 拼接` 还原前缀，失配时退化为纯文本行，保证文本不丢。
- **`Lyrics` 缓存与可变 `lines` 不一致**：删除构造时缓存的 `starts` 数组，`indexAt` 直接对 `lines` 二分；
  构造改为复制传入列表再排序，不再原地修改调用方列表，也不会因外部 `lines` 变动而越界崩溃。
- **WebVTT 首块被吞**：`WEBVTT` 头与首条 cue 之间缺少空行时整块被跳过；普通与流式解析均已修复。
- **解析器编码行为不一致**：`detectFormat` 会自动检测 UTF-16/Big5/Shift_JIS，但各 `parse` 只做 GBK 回落并抛错；
  六个解析器的 `parse` 统一启用 `autoDetect: true`。
- **`LyricsEditor` 污染原对象**：构造改为深拷贝 `meta`（含 `extra`）并继承 `fileName` / `fileNameOrder`，
  编辑不再修改原 `Lyrics`，`build()` 后文件名兜底仍可用。
- **同步器跨行漏字回调**：行切换时未重置 `lastWordIdx`，新行首字索引与旧值相同时不触发 `onWordChange`；已重置。
- **Builder.offset 与解析语义冲突**：`build()` 现把 offset 加到所有行/逐字时间，同时保留标签供序列化。
- **`updateLineText` / `mergeLines` / `splitLine` 的 words 与 text 失配**：改文本清空 words、合并拼接 words、
  拆分清空 words；`updateLineStart` / `offset` / `scaleTime` 同步平移/缩放逐字时间。
- **`parseFileName` 误截含点标题**：扩展名改为白名单剥离，`"Mr. Blue Sky"` 不再变成 `"Mr"`。
- **`detectFormat` 不支持无小数 LRC 且 `-->` 优先**：新增 `[mm:ss]` 识别，LRC 判定先于 `-->`。
- **ID3 帧越过标签边界**：帧大小校验改用 `frameEnd` 而非文件末尾。
- **`exportJson` 丢元数据/逐字信息**：补 `meta.extra`（按 key 排序）与每行 `words`。
- **`meta.extra` 序列化顺序不稳定**：`serializeLrc` 按 key 排序输出。

### Changed

- 字幕流式解析（SRT / WebVTT）改为逐块处理，文档内存契约订正为 O(单个字幕块)；LRC 仍为 O(单行缓冲)。
- `Lyrics` 新增 `sourceFileName()` / `sourceFileNameOrder()` 只读访问器。
- 文档订正：`scaleTime` 方向（`scaleTime(1,2)` 使时间减半）、Editor 不可变性、UTF-16 探测行为、流式内存契约。
- `cjpm.toml` / `README` 版本号 0.9.0 → 0.9.1；子包清单补 `async` / `id3` / `plugin`。

### Tests

- 新增 `src/test/regression_test.cj`（17 例），覆盖上述回归；总数 274 → 291，全部通过。

## [0.9.0] - 2026-11-28

### Added

- **插件化注册表**（`lrc4cj.plugin`）：`ParserRegistry` 与 `SerializerRegistry`，
  支持按格式注册/覆盖解析器与序列化器、按扩展名注册/覆盖格式映射；内置实现构造时自动注册。
  读写由 `Mutex` 保护，`ParserRegistry.parse(path)` 先按内容探测、失败时按扩展名兜底。
- **LyricFormat.ToString**：实现 `ToString` 接口，返回可读格式名（`LRC` / `WebVTT` / `ASS/SSA` 等）。
- **异步解析**（`lrc4cj.async`）：`parseAsync` / `parseTextAsync` / `parseBatchAsync` / `waitAll`，
  基于 `spawn` + `Future<Lyrics>` 把阻塞 IO 与解析放到独立仓颉线程；批量结果与输入顺序一致。
- 单元测试新增 `src/test/plugin_test.cj`（9 例）与 `src/test/async_test.cj`（4 例），总数 261 → 274。

### Changed

- `cjpm.toml` 版本号 `0.8.0` → `0.9.0`，description 补充「插件化注册表」。
- `LyricFormat` 的接口约束扩展为 `Equatable<LyricFormat> & ToString`。

### 无 Breaking Change（源码兼容）

- 内置解析/序列化行为未变；注册表为增量 API。

## [0.8.0] - 2026-11-28

### Added

- **SMI / SAMI 解析**（`lrc4cj.core.SmiParser`）：`<SYNC Start=毫秒>` 时间轴、`<TITLE>` 元数据、
  `<br>` 换行与 HTML 实体还原；无 `Start` 或非数字的 `<SYNC>` 跳过。
- **TTML / DFXP 解析**（`lrc4cj.core.TtmlParser`）：`<p begin="...">` 元素。
  `begin` 支持完整时钟（`HH:MM:SS.mmm`）、省略小时时钟（`MM:SS.mmm`）、无小数时钟、
  偏移（`1.5s` / `1500ms` / `1m30s` / `2h`）与帧（`10f`，按 `ttp:frameRate`，缺省 30fps）。
  `<span>` 等行内标签剥离，`<br>` 换行，`end` / `dur` 丢弃。
- **共用标记工具**（`lrc4cj.core.html_text.cj`）：`stripMarkup` / `unescapeEntities` / `attributeValue`，供两种新解析器复用。
- **格式探测与 CLI**：`LyricFormat.Smi` / `.Ttml`；`detectFormat` 识别，CLI 单文件与 `--batch` 扩展名扫描
  纳入 `.smi` / `.ttml` / `.dfxp`。
- **ID3v2 内嵌歌词**（`lrc4cj.id3`）：`parseId3Lyrics` / `parseId3LyricsBytes`，
  支持 v2.2 ULT / v2.3 / v2.4 USLT 帧、syncsafe 大小、扩展头跳过与 0/1/2/3 四种文本编码；
  提取文本按 `detectFormat` 分派到 LRC/SRT/WebVTT 解析器，纯文本走 `parsePlain`。只读，不写回标签。
- **CLI MP3 提取**：`.mp3` 在格式探测之前先尝试 ID3 提取（否则 USLT 正文的时间戳会让二进制文件被误判为 LRC）；
  `--batch` 扩展名扫描纳入 `.mp3`。
- 单元测试新增 `src/test/parser_smi_ttml_test.cj`（15 例）与 `src/test/id3_test.cj`（9 例），总数 237 → 261。

### Changed

- `cjpm.toml` 版本号 `0.7.0` → `0.8.0`，description 补充 SMI / TTML。
- 
ormalizeLineEndings` 对 LF-only 输入直接返回原串，避免两次全量 `replace` 产生的临时拷贝（大文件优化的低风险部分）。
- `serializeBytes` 对 `.Smi` / `.Ttml` 抛 `UnsupportedFormat`（与 `.Ass` 一致，解析-only）。

### Bug Fixes

- TTML `1500ms` 原被单位正则误拆为 `1500m`（分钟，90,000,000ms）；现优先处理 `ms` 后缀，结果 1500ms。

### 无 Breaking Change（源码兼容）

- 仅新增枚举构造器和类；既有 API 签名与行为未改动。注意 `match (LyricFormat)` 的穷举分支需补 `.Smi` / `.Ttml`。

## [0.7.0] - 2026-11-28

### Added

- **自动编码检测**（`lrc4cj.encoding`）：`DetectedEncoding` 枚举、`detectEncoding(data)`、`detectedEncodingName(e)`。
  判定顺序：BOM → 无 BOM UTF-16（NUL 占比 ≥20% + 端序）→ UTF-8 校验 → GB18030/Big5/Shift_JIS 替换符统计打分。
  统计打分为启发式，平局优先 GB18030；如需确定结果请用 `decodeWithCharset` 显式指定。
- **通用输入解码**（`lrc4cj.encoding`）：`decodeWithCharset(data, charsetName!)` —— `encodeText` 的输入侧对称出口。
  编码名大小写不敏感，直通 charset4cj 注册表（UTF-16LE/BE、Big5、Shift_JIS、GBK 等）；
  对 UTF-8 / UTF-16 的 BOM 按目标编码自动剥离（charset4cj 的 decoder 自身不处理 BOM）。
- **`decodeText(data, fallbackGbk!, autoDetect!)`**：新增 `autoDetect` 命名参数，默认 `false`。
  `true` 时 UTF-16 BOM、无 BOM UTF-16、Big5/Shift_JIS 等均可解码；`autoDetect` 优先于 `fallbackGbk`。
- **CLI `--input-encoding <名称|auto>`**：单文件与 `--batch` 批量模式在读盘时按指定编码（或自动检测）解码。
  未指定时行为与 v0.6.0 完全一致。`detectFormat` 同步支持新编码文件的格式探测。
- **GitCode CI**：`.gitcode/workflows/ci.yml`，Linux 托管资源池 + Windows 自托管 Runner 双矩阵
  （Runner 需预装 Cangjie SDK 1.1.0 LTS 并把 `cjc`/`cjpm` 加入 PATH）。

### Changed

- `cjpm.toml` 版本号 `0.6.0` → `0.7.0`，description 补充「自动编码检测」。
- `detectFormat` 的探测路径在严格解码失败（或解出文本含 NUL）后回落到自动检测，
  仅影响此前无法探测的 UTF-16/Big5/Shift_JIS 文件，原有 UTF-8/GBK 行为不变。
- `LyricFormat` 与 `DetectedEncoding` 改为手写 `Equatable`（成员 `operator func ==`），移除 `@Derive[Equatable]` 宏依赖。
  原因：部分 IDE 语言服务器无法展开 Derive 宏，会把所有引用该枚举的位置误报为「类型未声明 / 语法错误」；
  编译器侧两种方式均可通过，改用手写实现后 IDE 诊断与编译结果一致。

### 无 Breaking Change（源码兼容）

- `decodeText` 新增参数带默认值，既有调用无需修改；严格模式（默认）遇 UTF-16 BOM 仍抛 `EncodingError`。
- `encodeText` / `serializeBytes` / 各解析器与序列化器签名与行为均未改动。

### 测试与质量

- 单元测试 **208 → 237 例**，新增 `encoding_input_test.cj`（29 例）：
  编码检测 9 例、通用解码 11 例、自动检测联动 10 例（含 CLI 端到端等价的 UTF-16 解析路径）。
- 本地验证：Windows / Cangjie SDK 1.2.0，`cjpm test` 237/237 通过；CLI 实测读取 UTF-16LE LRC 正常。

### 迁移说明

**无 breaking change。** 需要新能力时按需打开：

```cj
// 旧：UTF-16 文件直接报错
let text = decodeText(bytes, fallbackGbk: true)

// 新：自动检测（UTF-8 / GBK / UTF-16 / Big5 / Shift_JIS）
let text = decodeText(bytes, autoDetect: true)

// 已知编码时显式指定，避免启发式误判
let text = decodeWithCharset(bytes, charsetName: "utf-16le")
```

CLI 示例：`lrc4cjcli song.lrc --input-encoding auto --srt`。

## [0.6.0] - 2026-10-16

### Added

- **编码输出 `encodeText(text, charsetName!)`**（`lrc4cj.encoding`）：`decodeText` 的对称出口，按 charset4cj 注册名输出字节流，支持 utf-8 / gbk / gb18030 / utf-16le / utf-16be / big5 / shift_jis 等 40+ 种编码。输出**不含 BOM**，需要 BOM 的消费端由调用方自行前置。
- **字节级序列化 `serializeBytes(lyrics, format!, outputEncoding!, defaultLastDurationMs!)`**（`lrc4cj.core`）：一步产出「指定格式 + 指定编码」的可写盘字节流（LRC / SRT / WebVTT），免去先拿 `String` 再自行编码的绕路。
- **CLI `--encoding <名称>`**：单文件与 `--batch` 批量模式在写盘时按指定编码输出（默认 `utf-8`）；只打印到终端或 `--play` 时不受影响。

### Changed

- `examples/cli` 与 `examples/api` 的 `lrc4cj` 依赖改为路径依赖 `{ path = "../.." }`，示例随工作区一起构建；需要按发布版本验证时改成 `lrc4cj = "0.6.0"`（见 `docs/BUILD.md`）。
- CLI 的编码类错误不再叠加「解析失败:」前缀 —— `ParseError.EncodingError` 的 `message()` 已自带「编码错误:」。
- 修复 `examples/api/src/detect.cj` 对 `LyricFormat` 的 `match` 未覆盖 `WebVtt` / `Ass`（此前被陈旧的 `examples/api/cjpm.lock`（锁在 lrc4cj 0.1.0）掩盖，示例改为路径依赖后才暴露）。

### 无 Breaking Change（源码兼容）

- `encodeText` / `serializeBytes` 为纯新增；`serializeLrc` / `serializeSrt` / `serializeWebVtt` 的签名与输出均未改动。
- SRT 的 `<b>` / `<i>` / `<u>` / `<font color=...>` 样式标签在解析与序列化两侧**本就原样保留**（v0.3.0 起的既有行为）。v0.6.0 为它补的是**回归测试**，不是行为变更。

### 说明

- 本版未做 ROADMAP 里 v0.6.0 的第三项「自动编码检测」：现有 BOM + UTF-8 校验 + GBK/GB18030 回落已覆盖常见场景，待误判样本积累后再评估引入 `chardet4cj` 或统计法。
- 单测由 188 例增至 208 例。

## [0.5.0] - 2026-09-27

### Added

- CLI 批量转换：`--batch <目录> --output-dir <目录> --format <lrc|srt|vtt|json|csv|txt>` 递归扫描批量转换
- CLI `--format` 参数：支持 lrc/srt/vtt/json/csv/txt 六种输出格式
- CLI `--output-dir` 参数：单文件或批量模式均支持输出到指定目录
- 英文文档 `README.en.md`
- 贡献指南 `CONTRIBUTING.md`
- 覆盖率报告（cjcov）：行覆盖 ~77%，分支覆盖 ~94%，函数覆盖 ~87%

### Changed

- `output-type` 评估结论：维持 `dynamic`（库体积小，DLL 成本可忽略；多工程共享避免重复内联）
- ROADMAP.md P1 任务清单完善：v0.5.0/v0.6.0/v0.7.0 版本规划
- ROADMAP.md P2 任务清单完善：v0.8.0/v0.9.0 远期规划

### 无 Breaking Change

v0.5.0 全部为 CLI 增强和文档新增，不改动库 API，与 v0.4.0 源码完全兼容。

---

## [0.4.0] - 2026-09-26

### Added

- **逐字定位**
  - `WordPosition` struct（lineIndex + wordIndex）
  - `Lyrics.locateWord(timeMs): ?WordPosition` — 定位当前行和字
  - `Lyrics.currentWord(timeMs): ?LyricWord` — 便捷获取当前高亮字

- **播放器同步器 `LyricsSynchronizer`**
  - 封装"检测行/字变化并触发回调"的常用逻辑
  - `onLineChange(callback)` / `onWordChange(callback)` 链式设置回调
  - `update(timeMs)` 检测变化并触发回调，`reset()` 重置状态
  - `currentLineIndex()` 获取当前行索引

- **双语歌词配对**
  - `BilingualPair` struct（original + translation + extra）
  - `pairBilingual(lines)` — 将同时间戳行配对为原文+翻译
  - `extractTranslations(lines)` — 提取所有翻译文本

- **ASS/SSA 基础解析**
  - `AssParser`（class <: DocumentParser<Lyrics>）
  - `LyricFormat.Ass` 格式枚举，`detectFormat` 支持 ASS 探测
  - 解析 [Events] 区段 Dialogue 行，提取 Start 时间和 Text
  - 样式标签（`{\b1}` 等）原样保留，不渲染
  - [Script Info] 的 Title 写入 meta.title

- **模糊测试与属性测试**
  - 随机输入不崩溃（LRC / SRT）
  - 解析 → 序列化 → 再解析往返一致
  - LRC ↔ SRT 转换保持行数和时间
  - indexAt 单调性、locateWord 一致性

### 测试与质量

- 单元测试 **138 → 188 个**，新增 5 个测试套件：
  `WordLocatorTests`(12)、`SynchronizerTests`(11)、`BilingualTests`(7)、`AssParserTests`(10)、`FuzzPropertyTests`(10)

### 迁移说明

**无 breaking change。** 本版本全部为新增 API，现有代码无需修改。

---

## [0.3.0] - 2026-09-11

### Added

- **WebVTT 解析与序列化**
  - `WebVttParser`（class <: DocumentParser<Lyrics>）+ `parseWebVttTime` / `formatWebVttTime`
  - `serializeWebVtt` / `lrcToWebVtt` / `webVttToLrc`
  - 支持标准时间 `HH:MM:SS.mmm` 与短格式 `MM:SS.mmm`
  - cue identifier 静默忽略，`NOTE` / `STYLE` 块跳过
  - 支持 LRC ↔ WebVTT 互转

- **歌词编辑 API `LyricsEditor`**
  - 增（`addLine` / `insertLine`）、删（`removeLineAt` / `removeEmptyLines`）、改（`updateLineText` / `updateLineStart`）
  - 合并（`mergeLines`）、拆分（`splitLine`）
  - 时间轴变换：偏移（`offset`）、缩放（`scaleTime`）
  - 整理：排序（`sortByTime`）、去重（`deduplicate`）
  - 元数据：`setTitle` / `setArtist` / `setAlbum`
  - 支持链式调用，`build()` 返回新 `Lyrics`（不修改原对象）

- **导出能力**
  - `exportJson`（含 JSON 字符串转义：`"` / `\` / `\n` / `\r` / `\t`）
  - `exportCsv`（含 CSV 转义：逗号/引号/换行时双引号包裹，内部引号加倍）
  - `exportPlainText`（每行一首歌词，不含时间戳）

- **Builder 模式 `LyricsBuilder`**
  - 链式构造 `Lyrics` 对象
  - 支持元数据、普通行、增强（逐字）行
  - 构造时自动排序，保证 `lines` 升序契约

- **流式解析**
  - `parseLrcStream` / `parseSrtStream` / `parseWebVttStream`
  - 逐行回调，库不持有全部行，内存 O(单行缓冲)
  - ⚠️ 流式模式**不保证全局有序**，排序由调用方负责
  - ⚠️ 流式模式**不自动应用 offset**（offset 标签可能在行之后出现），返回 `LyricMeta` 供调用方后处理

- **音轨序号前缀剥离**
  - `parseFileName` 新增 `stripTrackNumber!: Bool = true` 命名参数
  - 开启时自动剥离文件名开头的音轨序号前缀（如 `"01 - "`、`"[04] "`、`"02."`）
  - 剥离规则：2~3 位纯数字（可被 `[]` / `()` 包裹）+ 强分隔符，剩余非空
  - ⚠️ 已知误伤：`"21 Guns - Green Day"` → `"Guns - Green Day"`，可传 `stripTrackNumber: false` 关闭

### Changed

- `parseFileName` 默认开启音轨序号前缀剥离（`stripTrackNumber: true`）
  - 对文件名以 2~3 位数字 + 强分隔符开头的场景，推断结果与 v0.2.0 不同
  - 传 `stripTrackNumber: false` 可恢复旧行为
- 中心仓元数据更新
  - `description` 改为「LRC/SRT/WebVTT 歌词与字幕解析与编辑库，支持 JSON/CSV 导出、Builder 模式、流式解析（仓颉语言）」
  - 新增 tag：`webvtt`、`editor`、`export`

### Fixed

- 无（本版本为纯新增）

### 测试与质量

- 单元测试 **88 → 138 个**，新增 7 个测试套件：
  `BuilderTests`(5)、`EditorTests`(11)、`ExporterTests`(6)、`WebVttParserTests`(8)、`WebVttTimeTests`(4)、`StreamParserTests`(6)、`FileNameGuessTests` 新增 10 例 stripTrackNumber 用例
- 引入覆盖率统计：`cjpm build --coverage` + `cjcov --html-details`
- 项目源码覆盖率 **82.8%**（802/968），超过 >80% 目标

### 迁移说明

**无 breaking change。** 本版本新增 API 均带默认值，现有代码无需修改。

需注意的行为变更（`parseFileName` 默认开启音轨序号前缀剥离）：

```cj
// v0.2.0: parseFileName("01 - 海底.lrc", TitleFirst) → title="01 - 海底"
// v0.3.0: parseFileName("01 - 海底.lrc", TitleFirst) → title="海底"（默认剥离序号）
// 恢复旧行为：
parseFileName("01 - 海底.lrc", FileNameOrder.TitleFirst, stripTrackNumber: false)
```

流式解析的行为约定（非破坏性）：

```cj
// 流式解析不保证有序 —— 若依赖 indexAt 二分定位，需自行排序
let collected = ArrayList<LyricLine>()
parseLrcStream(text, { line: LyricLine => collected.add(line) })
// collected 为原始顺序，需排序后方可用于二分查找
```

---

## [0.2.0] - 2026-09-11

### Added

- **GBK / GB18030 解码**（集成 `charset4cj`）
  - GB18030 为 GBK 超集，实现其一即可覆盖
  - `charset4cj` 采用 MulanPSL-2.0，与本项目许可证一致
  - 新增 `decodeGbk(data)` 显式 GB18030 解码
  - `decodeText(data, fallbackGbk!)` 新增 `fallbackGbk` 命名参数

- **统一错误类型增强**
  - `ErrorPosition`（struct）：行号、列号、字节偏移
  - `NoPosition`（常量）：无位置信息常量
  - `LrcException`（class <: Exception）：携带 `ParseError` 的统一异常

- **容错解析**
  - 无小数时间标签 `[00:12]` → 返回 `Some(12000)`
  - 负时间截断为 0
  - 秒数 ≥ 60 按数值计算
  - 时间重叠保留所有行

- **文件名兜底元数据**
  - `parseFileName(path, order)` 独立纯函数
  - `Lyrics.bestTitle()` / `bestArtist()` 成对提供，优先 meta、回落文件名推断
  - 切分方向默认「歌名在前、歌手在后」（固定约定，非启发式）
  - `order` 三值 enum：`TitleFirst` / `ArtistFirst` / `NoSplit`
  - 保守规则：分隔符出现 ≥2 次时不切分
  - 已知限制：不解析目录名

- **CLI `--stdin`**
  - 支持管道输入，彻底规避 Windows 中文路径问题
  - `Get-Content "中文.lrc" -Raw | lrc4cjcli --stdin`

- **真实样本测试集**
  - `testcase/` 13 份样本纳入单测，覆盖 UTF-8 / GBK / BOM+CRLF / 脏数据 / 增强 LRC / 两位与三位小数时间戳

### Changed

- ⚠️ **【Breaking】`ParseError` 构造器签名变更**
  - 每个构造器新增 `ErrorPosition` 参数
  - v0.1.x：`EncodingError(String)` → v0.2.0：`EncodingError(String, ErrorPosition)`
  - 同理 `InvalidTimestamp` / `MalformedLine` / `UnsupportedFormat` / `IoError`
  - `ParseError.message()` 输出含位置后缀，如 `"无效的时间标签: abc (行 3, 列 1)"`

### Fixed

- 无（容错解析见上方 Added）

### 测试与质量

- 单元测试 **41 → 88 个**，新增 `EncodingTests`(10)、`FileNameGuessTests`(13)、`BestTitleArtistTests`(6)、`FixtureTests`(11)

### 迁移说明

**v0.1.x → v0.2.0 唯一 breaking change：`ParseError` 构造器签名。**

`ParseError` 每个构造器新增 `ErrorPosition` 参数。如果你的代码 `match` 了 `ParseError`，需要适配新参数：

```cj
// v0.1.x 写法
try {
    let lyrics = LrcParser().parse(path)
} catch (e: LrcException) {
    match (e.error) {
        case ParseError.EncodingError(msg)    => eprintln("编码: ${msg}")
        case ParseError.IoError(msg)          => eprintln("IO: ${msg}")
        case _                                => eprintln("其他: ${e.message}")
    }
}

// v0.2.0+ 写法
try {
    let lyrics = LrcParser().parse(path)
} catch (e: LrcException) {
    match (e.error) {
        case ParseError.EncodingError(msg, pos) =>
            eprintln("编码: ${msg} (行 ${pos.line})")
        case ParseError.IoError(msg, _) =>
            eprintln("IO: ${msg}")
        case _ =>
            eprintln("其他: ${e.message}")
    }
}
```

**迁移要点**：
- 构造处：`EncodingError(msg)` → `EncodingError(msg, NoPosition)`
- match 处：`case EncodingError(msg)` → `case EncodingError(msg, _)`

**兼容提示**：若希望一段代码同时兼容两个版本，可保留 `catch (e: Exception)` ——
`LrcException` 作为 `Exception` 的子类仍能被捕获，只是拿不到 `ParseError` 分类信息。

---

## [0.1.0] - 2026-09-10

首个发布版本。

### Added

- 基础 LRC 行级时间轴解析与序列化
- 增强 LRC 逐字时间轴（`<mm:ss.xx>` 词级高亮）
- 元数据标签：`[ti]` `[ar]` `[al]` `[by]` `[offset]` `[length]`
- plain 纯文本歌词模式
- SRT 字幕读写、LRC ↔ SRT 互转
- 播放器热路径二分定位 `Lyrics.indexAt(timeMs)`
- BOM 嗅探与 UTF-8 校验
- CLI 演示程序与 API 示例集
- 41 个单元测试

### Fixed

- 播放时间轴偏快：CLI 层误将时间 ×100，已修正单位换算
- 倍速精度偏差：`stepMs / speed` 整数截断 + `timeMs` 自累加导致误差累积，改用 `MonoTime` 真实时钟驱动

### 已知限制（首发）

- 仅支持 UTF-8 编码，GBK / GB18030 / UTF-16 会报错
- Windows 下命令行参数传入中文路径会失败（CRT argv 走 ANSI 代码页），
  需使用 `--path-env` 或开启系统级 UTF-8

---

## 版本时间线

| 版本 | 单测数 | 关键交付 |
|---|---|---|
| 0.1.0 | 41 | LRC / SRT 基础解析、二分定位 |
| 0.2.0 | 88 | GBK 解码、文件名兜底、`--stdin`、统一错误类型 |
| 0.3.0 | 138 | WebVTT、编辑 API、导出、Builder、流式解析、stripTrackNumber |
| 0.4.0 | 188 | 逐字定位、播放器同步器、双语配对、ASS 解析、模糊测试 |
| 0.5.0 | 188 | CLI 批量转换、英文文档、贡献指南、覆盖率报告、output-type 评估 |
| 0.6.0 | 208 | 输出编码指定、字节级序列化、CLI `--encoding` |
| 0.7.0 | 237 | 自动编码检测、UTF-16/Big5/Shift_JIS 输入、CLI `--input-encoding`、多平台 CI |
| 0.8.0 | 261 | SMI / TTML 解析、ID3v2 内嵌歌词、帧时间换算、共用标记工具 |
| 0.9.0 | 274 | 插件化注册表、扩展名映射、异步解析、LyricFormat.ToString |

---

## 附注：日期说明

- `v0.1.0` / `v0.2.0` / `v0.3.0` / `v0.4.0` 的具体发布日期请以中心仓（pkg.cangjie-lang.cn）
  与 GitCode 的 tag 记录为准，本文件中的日期为估算值，**发布前请核对**。
