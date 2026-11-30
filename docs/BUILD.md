# lrc4cj 构建与运行指南

> 仓颉 SDK 基线：1.1.0 LTS。本指南基于 Windows 环境验证，Linux/macOS 命令相同。

## 目录

- [环境要求](#环境要求)
- [一、构建 lrc4cj 动态库](#一构建-lrc4cj-动态库)
- [二、运行单元测试](#二运行单元测试)
- [三、构建并运行 CLI](#三构建并运行-cli)
- [四、构建并运行 API 示例](#四构建并运行-api-示例)
- [五、作为依赖引入你的工程](#五作为依赖引入你的工程)
- [六、常见问题](#六常见问题)

---

## 环境要求

| 项 | 要求 |
|---|---|
| 仓颉 SDK | 1.1.0 LTS（cjc / cjpm） |
| 操作系统 | Windows / Linux / macOS |
| 工具链 | `cjc`、`cjpm` 已加入 PATH |

验证环境：

```bash
cjc --version       # 应输出 1.1.0
cjpm --version      # 应输出对应版本
```

---

## 一、构建 lrc4cj 动态库

`lrc4cj` 以**动态库**形态发布（`cjpm.toml` 中 `output-type = "dynamic"`）。

```bash
# 在 lrc4cj/ 目录下
cjpm build
```

构建成功后，产物位于 `target/release/`：

- **Windows**：`lrc4cj.dll` 及依赖的 std 动态库（共 6 个 `.dll`）
- **Linux**：`liblrc4cj.so`
- **macOS**：`liblrc4cj.dylib`

> **注意**：动态库不能有 `main` 入口。原 CLI 入口已备份为 `src/main.cj.bak`，根包占位文件为 `src/lib.cj`。若需恢复为可执行程序，将 `output-type` 改为 `"executable"`、把 `main.cj.bak` 重命名为 `main.cj` 即可。

### 清理重建

```bash
cjpm clean          # 清理 target/
cjpm build          # 重新构建
```

---

## 二、运行单元测试

测试代码位于 `src/test/`（扁平结构，包名 `lrc4cj.test`），共 **338 个测试用例**：

| 测试文件 | 用例数 | 覆盖内容 |
|---|---|---|
| `timestamp_test.cj` | 13 | LRC/SRT/WebVTT 时间解析、厘秒/毫秒归一化、格式化、无小数容错、负时间截断 |
| `parser_lrc_test.cj` | 19 | LRC 解析：元数据、多标签、增强、offset、plain、容错（无小数/负时间/重叠/秒≥60） |
| `parser_srt_test.cj` | 10 | SRT 解析：序号容错、多行正文、时间行探测 |
| `parser_vtt_test.cj` | 12 | WebVTT 解析：WEBVTT 头、NOTE/STYLE 跳过、时间格式、序列化、互转（v0.3.0 新增） |
| `parser_ass_test.cj` | 10 | ASS/SSA 解析：区段结构、Dialogue 行、时间格式、样式标签保留（v0.4.0 新增） |
| `editor_test.cj` | 11 | 歌词编辑器：增删改行、合并、拆分、偏移、缩放、排序、去重（v0.3.0 新增） |
| `exporter_test.cj` | 6 | JSON/CSV/纯文本导出、转义正确性（v0.3.0 新增） |
| `builder_test.cj` | 5 | Builder 模式：元数据、普通行、增强行、链式构造（v0.3.0 新增） |
| `stream_parser_test.cj` | 6 | 流式解析：LRC/SRT/WebVTT 逐行回调、元数据返回（v0.3.0 新增） |
| `word_locator_test.cj` | 12 | 逐字定位：空歌词、边界、增强/非增强行、currentWord（v0.4.0 新增） |
| `synchronizer_test.cj` | 11 | 播放器同步器：行/字变化回调、reset、currentLineIndex（v0.4.0 新增） |
| `bilingual_test.cj` | 7 | 双语配对：基本配对、空行、三行、提取翻译、从 Lyrics 构造（v0.4.0 新增） |
| `fuzz_test.cj` | 10 | 模糊/属性测试：随机输入不崩溃、LRC/SRT 往返一致、indexAt 单调性（v0.4.0 新增） |
| `locator_test.cj` | 6 | 二分定位：空数组、边界、正常定位 |
| `encoding_test.cj` | 10 | GBK 解码、BOM 嗅探、UTF-16 报错、fallbackGbk 参数 |
| `encoding_output_test.cj` | 20 | 输出编码、字节级序列化、SRT 样式保留（v0.6.0 新增） |
| `encoding_input_test.cj` | 29 | 自动编码检测、UTF-16LE/BE（含无 BOM）、Big5/Shift_JIS 输入、autoDetect 联动（v0.7.0 新增） |
| `parser_smi_ttml_test.cj` | 15 | SMI/TTML 格式探测、时钟/偏移/帧时间、标记剥离、序列化拒绝（v0.8.0 新增） |
| `id3_test.cj` | 9 | ID3v2.2/2.3/2.4 USLT/ULT、四种文本编码、无标签容错（v0.8.0 新增） |
| `plugin_test.cj` | 9 | 解析器/序列化器注册与覆盖、扩展名映射、ToString（v0.9.0 新增） |
| `async_test.cj` | 4 | 异步文件/文本解析、批量并行与顺序保持（v0.9.0 新增） |
| `filename_test.cj` | 29 | 文件名兜底：parseFileName 切分、stripTrackNumber 剥离、bestTitle/bestArtist 懒推断 |
| `fixture_test.cj` | 11 | 真实样本端到端：UTF-8/GBK/BOM/CRLF/乱序/脏数据/SRT |
| `regression_test.cj` | 17 | 评审回归：offset 往返、增强前缀、indexAt、VTT 首块、UTF-16、Editor 副作用（v0.9.1 新增） |
| `v093_test.cj` | 10 | TTML 逐字/译文/amll:meta、LRC 毫秒、VTT 容错、ID3 unsync 与空帧、异步注册表注入（v0.9.3 新增） |
| `v0100_test.cj` | 20 | 行结束时间 end/durationMs、序列化回落、编辑器/Builder 维护 end、严格模式（v0.10.0 新增） |
| `v011_test.cj` | 7 | parse(path, strict) 文件入口、编码置信度 EncodingGuess（v0.11.0 新增） |
| `v012_test.cj` | 9 | ASS/SMI/TTML 流式、流式与批量一致、ID3 SYLT 解析（v0.12.0 新增） |

```bash
# 在 lrc4cj/ 目录下
cjpm test
```

预期输出包含 `success`，表示全部 338 例通过。

### 测试素材

测试素材位于 `testcase/`（29 个样本文件 + README.md），覆盖：

- 基础 UTF-8 / 中文 UTF-8 / 增强（逐字）/ 多标签 + 负 offset
- 时间标签变体 / 中文 GBK / BOM + CRLF / 纯文本
- 乱序时间戳 / SRT 样本 / 仅元数据 / 脏数据混合
- 真实歌词（`海底（Live）-凤凰传奇.lrc`，82 行）

> 测试通过 `src/test/helpers.cj` 自动定位 `testcase/` 目录，兼容从工程根目录或子目录运行。

### 持续集成

仓库带两套 CI 配置，提交到远端后自动执行：`cjpm build` → `cjpm test` → `cjlint`（仅报告，不阻塞）→ `examples` 下 `cjpm build`。

- `.gitcode/workflows/ci.yml`（GitCode）：Linux 托管机 + Windows self-hosted，假定 SDK 已预装。
- `.github/workflows/ci.yml`（GitHub Actions）：`ubuntu-latest` + `windows-latest` 矩阵，通过 [`Zxilly/setup-cangjie@v3`](https://github.com/Zxilly/setup-cangjie) 安装仓颉；1.1.0 属于 **sts** 通道（`channel: sts`），用 `lts` 会报 `Version '1.1.0' not found in any channel`。v0.11.0 起两平台均为绿色；v0.12.0 起增加 `cjlint -f src -o cjlint-report` 报告步骤（`continue-on-error: true`）。

本地复现 CI 等价于依次执行：

```bash
cjpm build
cjpm test
cd examples && cjpm build
```

---

## 三、构建并运行 CLI

CLI 演示程序位于 `examples/cli/`，以 `output-type = "executable"` 构建，链接 `lrc4cj` 动态库。

`examples/` 是一个 `[workspace]`（`examples/cjpm.toml`，成员 `api` + `cli`，共用 `target/`），其中两个示例都用**路径依赖** `lrc4cj = { path = "../.." }` 指向本仓库源码，因此示例始终跟随工作区里的最新代码一起构建。若想改为验证中心仓的发布版本，把该行换成 `lrc4cj = "0.9.0"` 即可（v0.5.0 及更早的提交曾长期使用这种写法，两种方式都支持）。

### 构建

```bash
# 在 examples/cli/ 目录下
cjpm build
```

构建时会自动先构建依赖的 `lrc4cj` 动态库并链接。产物位于 `target/release/lrc4cjcli`（Windows 为 `lrc4cjcli.exe`）。

### 运行

```bash
# 在 examples/cli/ 目录下
# 打印时间轴（默认）
cjpm run --run-args "../../testcase/sample.lrc"

# 播放模拟（1x 实时播放）
cjpm run --run-args "../../testcase/haidi_live.lrc --play"

# 播放模拟（10x 加速）
cjpm run --run-args "../../testcase/haidi_live.lrc --play --speed 10"

# 转 SRT 格式
cjpm run --run-args "../../testcase/sample.lrc --srt"

# 转 LRC 格式
cjpm run --run-args "../../testcase/sample.srt --lrc"

# 纯文本解析
cjpm run --run-args "../../testcase/plain_text.lrc --plain"

# 转 GBK 编码的 SRT（老车机 / 老播放器常用，v0.6.0）
cjpm run --run-args "../../testcase/sample.lrc --format srt --output-dir ./out --encoding gbk"

# 帮助
cjpm run --run-args "--help"
```

### CLI 参数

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

> `--encoding` 只在**写盘**路径（`--output-dir`，含 `--batch`）生效；只打印到终端或 `--play` 时不受影响。
> 输出**不含 BOM**；需要 UTF-16 带 BOM（如 Windows 记事本）时自行前置 `FF FE`。
>
> `--input-encoding` 只在**读盘**路径（单文件 / `--batch`）生效；`--stdin` 传入的已是文本，不受影响。
> 已知编码直接传名称（如 `--input-encoding utf-16le`）最可靠；`auto` 用启发式，平局优先 GB18030。
>
> `.mp3` 文件在格式探测之前先尝试 ID3v2 USLT/ULT 内嵌歌词提取（v0.8.0），无需 `--input-encoding`；
> `--batch` 扫描也已纳入 `.mp3`。

```bash
# 读取 UTF-16LE 文件（Windows 记事本另存为）并转 SRT
cjpm run --run-args "song-utf16.lrc --input-encoding auto --srt"
```

**`--play` 播放模拟说明**：
- 使用 `Lyrics.indexAt(timeMs)` 以 O(log n) 二分定位当前行
- 计时基准为真实单调时钟：`timeMs = realMs * speed`，每帧从真实时钟重新计算，误差不累积
- 固定帧间隔 50ms（约 20fps），与 speed 无关
- ANSI 转义序列原地刷新播放器界面（清屏 + 光标回左上角）
- 显示进度条 + 前一行 / ▶ 当前行 / 后一行
- 默认 1x 实时播放（`--speed 1`），可用 `--speed N` 指定加速比

---

## 四、构建并运行 API 示例

API 示例集位于 `examples/api/`，包含 9 个可运行示例，对应 [docs/API.md](API.md) 中的完整使用示例。

### 构建

```bash
# 在 examples/api/ 目录下
cjpm build
```

### 运行

```bash
# 在 examples/api/ 目录下
# 按编号运行
cjpm run --run-args "1"          # 示例 1：基本解析与时间轴打印
cjpm run --run-args "2"          # 示例 2：播放定位（热路径）
cjpm run --run-args "3"          # 示例 3：LRC ↔ SRT 互转
cjpm run --run-args "4"          # 示例 4：增强 LRC（逐字/卡拉OK）
cjpm run --run-args "5"          # 示例 5：plain 模式（纯文本歌词）
cjpm run --run-args "6"          # 示例 6：错误处理
cjpm run --run-args "7"          # 示例 7：offset 二次校准
cjpm run --run-args "8"          # 示例 8：编码探测
cjpm run --run-args "9"          # 示例 9：格式自动探测

# 或按名称运行
cjpm run --run-args "basic"
cjpm run --run-args "play"
cjpm run --run-args "convert"
# ... enhanced / plain / error / offset / encoding / detect

# 帮助
cjpm run --run-args "--help"
```

> 示例 2/3/6/7/8/9 需读取 `testcase/` 下的样本文件，路径已配置为 `../../testcase/`。

---

## 五、作为依赖引入你的工程

### 本地路径依赖

在你的工程的 `cjpm.toml` 中添加：

```toml
[dependencies]
  lrc4cj = { path = "../lrc4cj" }
```

然后正常使用：

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let lyrics = LrcParser().parse("song.lrc")
    for (line in lyrics.lines) {
        println("${formatLrcTime(line.start)}  ${line.text}")
    }
}
```

### 中心仓依赖

lrc4cj 已发布到仓颉中心仓，直接引用：

```toml
[dependencies]
  lrc4cj = "0.4.0"
```

---

## 六、常见问题

### Q1: 构建报 "expected '{' in unicode escape"

**原因**：仓颉 Unicode 转义必须用花括号形式 `\u{XXXX}`，不能用 `\uXXXX`。

**解决**：将 `\u001B` 改为 `\u{1B}`。本库代码已修正此问题。

### Q2: 运行时报 IllegalArgumentException: Invalid utf8 byte sequence（含中文路径）

**库本身完全支持中文路径**，限制仅在命令行参数传递层（Windows CRT argv 使用 ANSI 代码页）。

如遇此错误，请改用以下任一方式：
1. `Get-Content "中文.lrc" -Raw | lrc4cjcli --stdin`
2. `$env:LRC4CJ_FILE="..."; lrc4cjcli --path-env LRC4CJ_FILE`
3. 开启系统级 UTF-8（Beta 选项）后重启

注：`chcp 65001` 无效 —— 它只改控制台输出代码页，不影响 CRT argv。

### Q3: 解析报 EncodingError "无 BOM 且非合法 UTF-8"

**原因**：文件可能是 GBK / GB18030 编码，且未启用 GBK 回落。

**解决**：v0.2.0 起已集成 charset4cj，`LrcParser().parse(path)` 和 `SrtParser().parse(path)` 自动启用 GBK 回落。如使用底层 `decodeText(data)` API，需传 `fallbackGbk: true`。

### Q4: 解析报 EncodingError "检测到 UTF-16LE/BE BOM"

**原因**：文件为 UTF-16 编码，且使用的是**严格模式**（`decodeText` 默认，或 CLI 未传 `--input-encoding`）。

**解决**（v0.7.0 起无需转码）：

```bash
# CLI：自动检测或显式指定
lrc4cjcli song.lrc --input-encoding auto
lrc4cjcli song.lrc --input-encoding utf-16le
```

```cangjie
// 库 API：先解码再 parseText
let text = decodeText(bytes, autoDetect: true)          // 自动
let text = decodeWithCharset(bytes, charsetName: "utf-16le")  // 显式
let lyrics = LrcParser().parseText(text)
```

仍想用旧行为时无需改动：严格模式遇 UTF-16 BOM 继续报错。

### Q5: `cjpm run` 报 "no main function"

**原因**：`lrc4cj` 是动态库（`output-type = "dynamic"`），没有 `main` 入口。

**解决**：使用 CLI 程序 `examples/cli/` 或 API 示例 `examples/api/` 运行，或将 `lrc4cj` 的 `output-type` 改为 `"executable"` 并恢复 `main.cj`。

### Q6: 测试找不到 testcase 目录

**原因**：`cjpm test` 的工作目录与预期不符。

**解决**：确保在 `lrc4cj/` 工程根目录下执行 `cjpm test`。测试工具会逐级向上回退探测 `testcase` 目录。

### Q7: 动态库链接失败

**原因**：依赖的 `lrc4cj` 动态库未先构建，或路径配置错误。

**解决**：
1. 先在 `lrc4cj/` 下执行 `cjpm build`
2. 确认 `examples/cli/cjpm.toml` 中 `lrc4cj = { path = "../.." }` 指向的仓库根目录下有 `cjpm.toml`
3. 在 `examples/cli/` 下执行 `cjpm build`（会自动构建依赖）

### Q8: `String.fromUtf8` 抛 IllegalArgumentException 但 `checkUtf8Encoding` 返回 true

**原因**：仓颉 `String.checkUtf8Encoding` 与 `String.fromUtf8` 的 UTF-8 合法性判断标准不一致。

**解决**：本库已采用 `checkUtf8Encoding` 校验后以 `unsafe { String.fromUtf8Unchecked(data) }` 构造，避免二次校验。如果你的代码遇到同样问题，可参考 `src/encoding/encoding.cj` 的处理方式。