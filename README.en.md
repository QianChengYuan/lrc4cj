# lrc4cj

> LRC / SRT lyrics and subtitle parser library for the Cangjie language.

[![CI](https://github.com/QianChengYuan/lrc4cj/actions/workflows/ci.yml/badge.svg)](https://github.com/QianChengYuan/lrc4cj/actions/workflows/ci.yml)

**Current version: v0.12.0** (v0.1.0 - v0.10.0 published; v0.11.0 and v0.12.0 pending) | Cangjie SDK 1.1.0 LTS

`Latest` **v0.12.0 (pending)** · 2026-11-30 · [Changelog](docs/CHANGELOG.md)

A third-party library that exercises Cangjie's **package organization, struct/enum/class, match pattern matching, Option error handling, cjpm test unit testing** full chain. Published as a **dynamic library**, with a CLI demo and API examples (both in [`examples/`](examples)).

## Features

- Basic LRC (line-level timeline)
- Enhanced LRC (word-level timeline / karaoke, `<mm:ss.xx>word` markup)
- Metadata tags: `[ti]` `[ar]` `[al]` `[by]` `[offset]` `[length]`, others stored in `extra`
- **Filename fallback metadata**: infers title/artist from filename when `[ti]` `[ar]` tags are absent (`bestTitle()` / `bestArtist()`), with track number prefix stripping (`stripTrackNumber`)
- Plain text lyrics (plain mode, no timeline)
- SRT subtitle format (read/write)
- **WebVTT subtitle format** (read/write): `WebVttParser` / `serializeWebVtt`
- LRC ↔ SRT ↔ WebVTT conversion
- Player hot-path binary search `Lyrics.indexAt(timeMs)`, O(log n)
- **GBK / GB18030 decoding**: automatic fallback on UTF-8 validation failure (via charset4cj)
- **Encoding output (v0.6.0)**: `encodeText(text, charsetName!)` produces bytes in any charset4cj encoding (gbk / gb18030 / utf-16le / big5 / shift_jis ...); `serializeBytes(...)` yields format+encoding bytes in one call; CLI `--encoding gbk` writes GBK output directly
- **Automatic encoding detection (v0.7.0)**: `detectEncoding` / `decodeText(data, autoDetect: true)` — BOM + UTF-8 validation + UTF-16 NUL heuristic + replacement-character scoring
- **Encoding input (v0.7.0)**: `decodeWithCharset` decodes UTF-16LE/BE (BOM stripped automatically), Big5, Shift_JIS, GBK, etc.; CLI `--input-encoding <name|auto>`
- BOM detection + UTF-8 validation; parsers auto-detect UTF-16/Big5/Shift_JIS input, while strict `decodeText` (default) still reports UTF-16 BOM with conversion guidance
- **Fault-tolerant parsing**: `[00:01]` (no fraction), negative timestamps clamped to 0, seconds ≥60 computed by value
- **Error position info**: `ParseError` carries `ErrorPosition` (line, column, byte offset)
- **Lyrics editor API**: `LyricsEditor` chained editing (add/remove/merge/split/offset/scale/sort/deduplicate)
- **Builder pattern**: `LyricsBuilder` for fluent construction
- **JSON / CSV / plain text export**: `exportJson` / `exportCsv` / `exportPlainText`
- **Streaming parsing**: `parseLrcStream` / `parseSrtStream` / `parseWebVttStream` line-by-line callback; LRC is O(single-line buffer), SRT/WebVTT is O(single cue block); v0.12.0 adds `parseAssStream` / `parseSmiStream` / `parseTtmlStream`
- **Word-level positioning**: `Lyrics.locateWord(timeMs)` returns line+word index, `currentWord()` convenience
- **Player synchronizer**: `LyricsSynchronizer` with `onLineChange` / `onWordChange` event callbacks
- **Bilingual lyrics pairing**: `pairBilingual()` pairs same-timestamp lines as original+translation
- **ASS/SSA basic parsing**: `AssParser` preserves style tags
- **SMI / TTML parsing (v0.8.0)**: `SmiParser` (SAMI `<SYNC Start=ms>`) and `TtmlParser` (TTML/DFXP with clock, bare-seconds, offset and frame time; v0.9.3 adds `<span begin>` word timing, translations and `amll:meta`); parse-only
- **MP3 embedded lyrics (v0.8.0)**: `parseId3Lyrics` reads ID3v2.2/2.3/2.4 USLT/ULT frames; CLI auto-extracts from `.mp3`
- **ID3 SYLT (v0.12.0)**: `parseId3Sylt` / `parseId3SyltBytes` read SYLT (SLT in v2.2) text+timestamp entries into `Lyrics`
- **Plugin registries (v0.9.0)**: `ParserRegistry` / `SerializerRegistry` with overridable format mappings and extension lookup
- **Line end times (v0.10.0)**: `LyricLine.end` + `durationMs()`; filled by SRT/VTT/ASS/SMI/TTML parsers, -1 for LRC; serializers prefer real end times
- **Strict mode (v0.10.0)**: `parseText(..., strict: true)` throws `LrcException` with line/byte position on malformed lines; default lenient behavior unchanged; v0.11.0 adds `parse(path, strict: true)`
- **Encoding confidence (v0.11.0)**: `analyzeEncoding(bytes)` returns `EncodingGuess` (best encoding + 0-1 confidence + candidates)
- **Async parsing (v0.9.0)**: `parseAsync` / `parseTextAsync` / `parseBatchAsync` / `waitAll` built on `spawn` + `Future`; v0.9.3 adds `parseAsyncWith` / `parseBatchAsyncWith` for custom registries
- **CLI batch conversion** (v0.5.0): `--batch <dir> --output-dir <dir> --format <lrc|srt|vtt|json|csv|txt>`

## Quick Start

Add dependency:

```toml
# Your project's cjpm.toml

# Option 1: Central repository (recommended)
[dependencies]
  lrc4cj = "0.5.0"

# Option 2: Local path (development)
[dependencies]
  lrc4cj = { path = "../lrc4cj" }

# Option 3: Git dependency
[dependencies]
  lrc4cj = { git = "https://gitcode.com/yuan_1992/lrc4cj.git", branch = "master" }
```

## Minimal Example

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let text = "[ti:Song]\n[ar:Artist]\n[00:12.46]First line\n[00:16.28]Second line"
    let lyrics = LrcParser().parseText(text)
    println("Title: ${lyrics.bestTitle()}")
    for (line in lyrics.lines) {
        println("${formatLrcTime(line.start)}  ${line.text}")
    }
}
```

## Supported Formats

| Format | Parse | Serialize | Mutate |
|--------|:-----:|:---------:|:------:|
| LRC | ✅ | ✅ | ✅ |
| Enhanced LRC | ✅ | ✅ | ✅ |
| SRT | ✅ | ✅ | ✅ |
| WebVTT | ✅ | ✅ | ✅ |
| ASS/SSA | ✅ (basic) | — | — |

## Encoding Support

| Encoding | Supported | Notes |
|----------|:---------:|-------|
| UTF-8 | ✅ | Default, with BOM detection |
| GBK / GB18030 | ✅ | Auto-fallback on UTF-8 failure (`fallbackGbk: true`), via charset4cj |
| UTF-16LE/BE | ✅ (auto-detect in parsers, v0.9.1) | BOM recognized; no-BOM detected via NUL ratio; `decodeWithCharset` strips BOM; strict `decodeText` still errors by default |
| Big5 / Shift_JIS | ✅ (auto-detect in parsers, v0.9.1) | Via `decodeWithCharset` / `autoDetect: true` |

## Build / Test

```bash
cjpm build          # Build
cjpm test           # Run 338 unit tests
```

See [docs/BUILD.md](docs/BUILD.md) for detailed instructions.

## CLI Usage

```bash
# Single file
lrc4cjcli song.lrc --srt           # Convert to SRT
lrc4cjcli song.lrc --format json   # Output JSON

# Batch conversion (v0.5.0)
lrc4cjcli --batch ./lyrics --output-dir ./out --format srt   # Batch convert to SRT
lrc4cjcli --batch ./lyrics --output-dir ./out --format json  # Batch convert to JSON

# Playback simulation
lrc4cjcli song.lrc --play --speed 2  # 2x speed playback

# Stdin (avoids Windows Chinese path issues)
cat song.lrc | lrc4cjcli --stdin
```

## Dependencies

| Dependency | Package | Version | License | Purpose |
|------------|---------|---------|---------|---------|
| charset4cj | `cangjie_tpc::charset4cj` | 1.0.5 | MulanPSL-2.0 | GBK / GB18030 encoding/decoding |

## Project Structure

```
lrc4cj/
├── src/
│   ├── model/     # Data models, errors, editor, builder, word positioning, synchronizer, bilingual
│   ├── encoding/  # BOM detection, UTF-8/GBK decoding
│   ├── core/      # Parsers (LRC/SRT/WebVTT/ASS), serializers, exporters, streaming
│   ├── sync/      # Binary search locator
│   └── test/      # Unit tests (188+ cases)
├── testcase/      # Test sample files
├── examples/      # CLI demo + API examples
└── docs/          # API.md, BUILD.md, CHANGELOG.md, ROADMAP.md
```

## Documentation

- [API Reference](docs/API.md) (Chinese)
- [Build Guide](docs/BUILD.md) (Chinese)
- [Changelog](docs/CHANGELOG.md)
- [Roadmap](docs/lrc4cj-ROADMAP.md) (Chinese)

## License

MulanPSL-2.0 (see [LICENSE](LICENSE)).

## Cangjie SDK Baseline

Cangjie SDK 1.1.0 LTS.