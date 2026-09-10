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

测试代码位于 `src/test/`（扁平结构，包名 `lrc4cj.test`），共 **41 个测试用例**：

| 测试文件 | 用例数 | 覆盖内容 |
|---|---|---|
| `timestamp_test.cj` | 10 | LRC/SRT 时间解析、厘秒/毫秒归一化、格式化 |
| `parser_lrc_test.cj` | 15 | LRC 解析：元数据、多标签、增强、offset、plain、容错 |
| `parser_srt_test.cj` | 10 | SRT 解析：序号容错、多行正文、时间行探测 |
| `locator_test.cj` | 6 | 二分定位：空数组、边界、正常定位 |

```bash
# 在 lrc4cj/ 目录下
cjpm test
```

预期输出包含 `success`，表示全部 41 例通过。

### 测试素材

测试素材位于 `testcase/`（28 个样本文件），覆盖：

- 基础 UTF-8 / 中文 UTF-8 / 增强（逐字）/ 多标签 + 负 offset
- 时间标签变体 / GBK（预期报错）/ BOM + CRLF / 纯文本
- 乱序时间戳 / SRT 样本 / 仅元数据 / 混合格式
- 真实歌词（`haidi_live.lrc`，82 行）

> 测试通过 `src/test/helpers.cj` 自动定位 `testcase/` 目录，兼容从工程根目录或子目录运行。

---

## 三、构建并运行 CLI

CLI 演示程序位于 `examples/cli/`，以 `output-type = "executable"` 构建，通过本地路径依赖链接 `lrc4cj` 动态库。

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

# 帮助
cjpm run --run-args "--help"
```

### CLI 参数

```
用法: lrc4cjcli <文件路径> [--srt|--lrc] [--plain] [--play] [--speed N] [--help]
  默认:         打印时间轴（一次性列出所有行）
  --play:       播放模拟（按时间推进，逐行高亮显示当前歌词）
  --speed N:    播放加速比，默认 1（实时播放），N=10 为 10x 加速
  --srt/-s:     输出 SRT 格式
  --lrc/-l:     输出 LRC 格式
  --plain/-p:   按纯文本解析（无时间轴）
```

**`--play` 播放模拟说明**：
- 使用 `Lyrics.indexAt(timeMs)` 以 O(log n) 二分定位当前行
- 使用 `MonoTime` 单调时钟精确补偿循环体耗时，确保加速比准确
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

### 中心仓依赖（待发布）

发布到仓颉中心仓后：

```toml
[dependencies]
  lrc4cj = "0.1.0"
```

> 发布前须将 `LICENSE` 替换为 MulanPSL-2.0 官方全文。

---

## 六、常见问题

### Q1: 构建报 "expected '{' in unicode escape"

**原因**：仓颉 Unicode 转义必须用花括号形式 `\u{XXXX}`，不能用 `\uXXXX`。

**解决**：将 `\u001B` 改为 `\u{1B}`。本库代码已修正此问题。

### Q2: 运行时报 IllegalArgumentException（含中文路径）

**原因**：仓颉 SDK 1.1.0 在 Windows 上对含中文的路径调用 `Path(path)` 会抛 `IllegalArgumentException`。这是 SDK 的已知限制，非本库 bug。

**解决**：使用英文路径的测试素材。本库 `testcase/` 已提供英文命名的等价样本（如 `haidi_live.lrc` 对应 `海底（Live） - 凤凰传奇.lrc`）。

### Q3: 解析报 EncodingError "无 BOM 且非合法 UTF-8"

**原因**：文件可能是 GBK / GB18030 编码。本库仅支持 UTF-8（带/不带 BOM）。

**解决**：
1. 将文件转码为 UTF-8 后重试
2. 或引入 `charset4cj` 扩展（需在中心仓确认包名与 API 后使用）

### Q4: 解析报 EncodingError "检测到 UTF-16LE/BE BOM"

**原因**：文件为 UTF-16 编码，本库不支持。

**解决**：将文件转码为 UTF-8 后重试。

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
2. 确认 `examples/cli/cjpm.toml` 中 `lrc4cj = { path = "../.." }` 路径正确
3. 在 `examples/cli/` 下执行 `cjpm build`（会自动构建依赖）

### Q8: `String.fromUtf8` 抛 IllegalArgumentException 但 `checkUtf8Encoding` 返回 true

**原因**：仓颉 `String.checkUtf8Encoding` 与 `String.fromUtf8` 的 UTF-8 合法性判断标准不一致。

**解决**：本库已采用 `checkUtf8Encoding` 校验后以 `unsafe { String.fromUtf8Unchecked(data) }` 构造，避免二次校验。如果你的代码遇到同样问题，可参考 `src/encoding/encoding.cj` 的处理方式。