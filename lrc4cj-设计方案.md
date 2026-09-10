# lrc4cj 设计方案

> 仓颉语言的 LRC / SRT 歌词与字幕解析库
> 目标产物：一个可 `cjpm publish` 到仓颉中心仓的三方库 + 一个 CLI 演示程序
> 工作量预估：约 5 天

---

## 1. 项目定位

### 1.1 为什么先做这个项目

用最小的格式代价，把仓颉的 **包组织、`struct`/`enum`、`match` 模式匹配、`Option` 错误处理、`cjpm test` 单元测试** 这条链路完整跑通一遍。熟悉工具链之后，再去做更复杂的 EPUB 项目，就能专心对付格式本身，而不是一边查语法一边解析。

| 维度 | 说明 |
|---|---|
| 格式复杂度 | 低（纯文本 + 时间标签） |
| 外部依赖 | 近乎为零，仅需标准库 |
| 社区稀缺度 | 中（生态内确认无同类实现） |
| 预估工作量 | 3～5 天 |
| 主要价值 | 熟悉仓颉语法与集合库，产出可发布的三方库 |

### 1.2 生态调研：确认没有同类项目

调研范围：`Cangjie-TPC`、`Cangjie-SIG`、`SIGCANGJIE`（东北大学）、`CangjieCommunity/社区优质开源项目`、Awesome Cangjie、仓颉中心仓。

| 目标格式 | 仓颉实现是否存在 | 备注 |
|---|---|---|
| LRC / SRT / ASS | ❌ 无 | 搜到的 LDDC 是 Python 项目，非仓颉 |
| PDF / EPUB / MOBI / DOCX | ❌ 均无 | 详见 epub4cj 方案文档 |

**结论**：歌词与字幕解析在仓颉生态里是空白，且所需的解析能力标准库完全覆盖，是最合适的第一个项目。

### 1.3 做什么 / 不做什么

**做**：
- 基础 LRC（行级时间轴）
- 增强 LRC（逐字时间轴 / 卡拉OK）
- 元数据标签 `[ti]` `[ar]` `[al]` `[offset]` `[length]` 等
- 无时间轴的纯文本歌词（plain 模式）
- SRT 字幕格式（读写）
- LRC ↔ SRT 互转

**不做**：
- KRC / QRC / TRC（厂商私有加密格式，有法律风险）
- 歌词联网下载与匹配
- 音频解码与时间轴自动对齐

---

## 2. 技术基线

### 2.1 环境

```
仓颉 SDK      1.1.0 LTS（全程锁定，不追新）
构建工具      cjpm（SDK 自带）
测试框架      std.unittest + std.unittest.testmacro
依赖来源      仓颉中心仓 pkg.cangjie-lang.cn
```

**版本选择说明**：1.1.0 LTS 已支持中心仓客户端功能，因此**无需切换到 Nightly Builds** —— 开发、测试、发布全程用同一个 LTS 版本，避免版本切换带来的 breaking change 风险。

### 2.2 cjpm.toml

```toml
[package]
  cjc-version = "1.1.0"
  name = "lrc4cj"
  version = "0.1.0"
  description = "LRC/SRT 歌词与字幕解析库"
  output-type = "static"     # 库用 static；CLI demo 另建模块用 executable

[dependencies]
  # 本项目无必需外部依赖
  # 可选：
  # charset4cj = "x.y.z"    # GBK/GB18030 解码
  # chardet4cj = "x.y.z"    # 编码自动检测
```

### 2.3 依赖清单

| 能力 | 来源 | 必需性 |
|---|---|---|
| 文件读写 | `std.fs` / `std.io` | 必需 |
| 正则 | `std.regex` | 必需，但有约束（见 2.4） |
| 字符串/字符处理 | `std.unicode` | 必需 |
| 集合 | `std.collection` | 必需 |
| 排序 | `std.sort` | 必需（时间轴排序） |
| 编码**解码** | `charset4cj` | 建议 |
| 编码**检测** | `chardet4cj` | 建议 |

### 2.4 ⚠️ 关键约束：`std.regex` 仅支持 ASCII

官方文档明确说明 regex 包**仅支持 Ascii 编码字符串**。这直接影响设计：

- ✅ **可以用正则**：`[mm:ss.xx]` 时间标签、`[ar:xxx]` 元数据标签 —— 全是 ASCII 结构。
- ❌ **不能用正则**：中文歌词正文的切分、去标点、统计。

**对策（贯穿全项目）**：对纯 ASCII 的「结构」用正则，对「内容」用手写逐字符扫描（`std.unicode` 辅助）。

---

## 3. 格式要点

### 3.1 样本

```
[ti:歌名]
[ar:歌手]
[offset:500]                      ← 整体偏移，单位毫秒，可为负
[00:12.46]第一行歌词
[00:16.28]第二行歌词
[00:20.00][00:24.00]同一句重复两次   ← 多个时间标签并列
[00:24.30]<00:24.30>逐 <00:24.80>字 <00:25.10>高亮  ← 增强 LRC
```

### 3.2 必须处理的脏数据

真实世界的 LRC 远比规范脏，这些是**必须**处理的：

- BOM 头（`\uFEFF`）
- CRLF 与 LF 混用
- 时间格式不统一：`[00:12.46]` 两位小数 / `[00:12.460]` 三位
- 冒号分隔变体：`[00:12:46]`
- 分钟超过 99（长音频）
- 空行、无标签行、行尾空白
- `[offset:-200]` 负数
- GBK / GB18030 编码的老文件

### 3.3 ⚠️ 厘秒 vs 毫秒的 10 倍陷阱

`[00:12.46]` 的 `.46` 是**厘秒**（46 × 10 = 460ms），三位小数 `[00:12.460]` 才是毫秒。

**必须做小数位归一化**，否则整首歌的时间轴会快 10 倍。这是 LRC 解析最经典的 bug，务必写进单测。

---

## 4. 包结构

```
lrc4cj/
├── cjpm.toml
├── README.md
├── LICENSE
└── src/
    ├── main.cj                    # CLI demo 入口
    ├── model/
    │   ├── types.cj               # LyricLine / LyricWord / LyricMeta / Lyrics
    │   └── errors.cj              # ParseError 定义
    ├── core/
    │   ├── detect.cj              # 格式探测 + BOM/编码处理
    │   ├── timestamp.cj           # 时间标签解析（毫秒转换）
    │   ├── parser_lrc.cj          # LRC 解析
    │   ├── parser_srt.cj          # SRT 解析
    │   └── serializer.cj          # 导出 LRC / SRT
    ├── sync/
    │   └── locator.cj             # 二分查找当前行
    └── test/
        ├── timestamp_test.cj
        ├── parser_lrc_test.cj
        ├── parser_srt_test.cj
        └── locator_test.cj
```

**另建共享子包**（为将来的 `docparser4cj` / `epub4cj` 预留，见第 9 节）：
- `encoding`：BOM 探测、UTF-8 校验、GBK 回落
- `pathutil`：相对路径归一化、URL 解码
- `error`：统一的 `ParseError` 枚举

---

## 5. 核心数据模型

```cj
package lrc4cj.model

import std.collection.ArrayList

// 逐字时间轴（增强 LRC）
public struct LyricWord {
    public let start: Int64      // 毫秒
    public let text: String
    public init(start: Int64, text: String) {
        this.start = start
        this.text = text
    }
}

// 一行歌词
public struct LyricLine {
    public let start: Int64                  // 毫秒
    public let text: String
    public let words: ArrayList<LyricWord>   // 空数组表示非增强格式
    public init(start: Int64, text: String, words: ArrayList<LyricWord>) {
        this.start = start
        this.text = text
        this.words = words
    }
    // 是否为增强（逐字）格式
    public func isEnhanced(): Bool { !this.words.isEmpty() }
}

// 元数据
public struct LyricMeta {
    public var title: String = ""
    public var artist: String = ""
    public var album: String = ""
    public var offset: Int64 = 0             // 毫秒
    public var extra: HashMap<String, String> = HashMap()
}

// 解析结果
public class Lyrics {
    public let meta: LyricMeta
    public let lines: ArrayList<LyricLine>   // 保证按 start 升序
    public let enhanced: Bool

    // 给定播放位置，返回当前行索引；无匹配返回 None
    public func indexAt(timeMs: Int64): ?Int64
    // 应用 offset 校正
    public func applyOffset(): ArrayList<LyricLine>
}
```

**设计要点**：`lines` 在构造时就排序并保持升序，`locator` 才能用二分查找。这是播放器场景每秒调用数十次的热路径，不能用线性扫描。

---

## 6. 解析流程

```
读取字节 → 探测编码/BOM → 解码为 String
    ↓
按行切分（统一 \r\n → \n）
    ↓
逐行处理：
    ├─ 以 [ 开头且匹配元数据正则  → 写入 LyricMeta
    ├─ 提取所有 [mm:ss.xx] 标签    → 得到 N 个时间戳
    │   ├─ N == 0 → 跳过（或归入 plain 文本）
    │   ├─ N == 1 → 生成一行
    │   └─ N > 1  → 同一文本生成 N 行（复用文本）
    └─ 剩余文本含 <mm:ss.xx> → 解析为增强词序列
    ↓
按 start 排序
    ↓
应用 offset（不等于 0 时，所有时间戳 += offset，允许负数，负值截断为 0）
    ↓
构造 Lyrics
```

### 6.1 时间解析实现要点

```cj
// [mm:ss.xx] → 毫秒；失败返回 None
func parseTimestamp(s: String): ?Int64 {
    // 1. 正则粗匹配（ASCII 结构，可用 std.regex）
    //    ^(\d{1,3}):(\d{1,2})[.:](\d{1,3})$
    // 2. 小数位归一化：2 位 → ×10，3 位 → ×1
    // 3. ms = min*60000 + sec*1000 + frac
    // 4. 防御：sec >= 60 时按容错处理（不直接判失败）
}
```

### 6.2 LRC → SRT 的结束时间问题

LRC 只记录开始时间，SRT 要求每条字幕都有开始和结束。转换时必须**估算结束时间**：取下一行的开始时间作为本行结束，最后一行给一个默认时长（如 3 秒）。这是两个格式间的不对称，需要显式处理。

---

## 7. 难点与对策

| 难点 | 对策 |
|---|---|
| 编码混杂（UTF-8 / GBK / BOM） | 先嗅探 BOM，无 BOM 时尝试 UTF-8 校验，失败回落 GBK；`charset4cj` 兜底 |
| 正则不支持中文 | 结构与内容分离：标签用正则，正文用字符扫描 |
| 厘秒/毫秒混淆 | 小数位归一化，并写入单测锁定行为 |
| 一首歌多个时间标签 | 展开为多行，排序后自然正确 |
| 大文件（长播客字幕） | 流式按行读取，不整体 `readToEnd` |
| offset 负值导致前几行时间为负 | 截断为 0，保留原值供用户校准 |

---

## 8. 测试用例设计

```
timestamp_test：
  ✓ [00:12.46] → 12460
  ✓ [00:12.460] → 12460（三位小数等价）
  ✓ [00:12:46] → 12460（冒号分隔）
  ✓ [01:00.00] → 60000
  ✓ [99:59.99] → 不溢出
  ✓ [xx:yy.zz] → None

parser_lrc_test：
  ✓ 元数据提取（ti/ar/al）
  ✓ offset 生效
  ✓ 多标签行展开
  ✓ 增强 LRC 逐字解析
  ✓ 乱序输入 → 输出有序
  ✓ BOM + CRLF 文件
  ✓ GBK 编码文件
  ✓ 空文件 / 只有元数据 → 空 lines

parser_srt_test：
  ✓ 标准 SRT 解析
  ✓ 序号不连续 / 缺失序号容错
  ✓ LRC → SRT 转换后时间格式正确（HH:MM:SS,mmm）
  ✓ 末行结束时间的估算

locator_test：
  ✓ 边界：0、首行前、末行后、正好命中
  ✓ 单调性：时间递增，索引不回退
```

---

## 9. 与 epub4cj 的共享设计

两个项目先后推进，建议**从本项目就预留统一抽象**，这样 `epub4cj` 完成时天然可以合并成 `docparser4cj`：

```cj
public interface DocumentParser<T> {
    func parse(path: String): T                    // 可能抛异常
    func detect(content: Array<UInt8>): Bool       // 格式嗅探
}
```

**共享子模块**（本项目就单独成包，后续项目直接复用）：
- `encoding`：BOM 探测、UTF-8 校验、GBK 回落
- `pathutil`：相对路径归一化、URL 解码、fragment 去除
- `error`：统一的 `ParseError` 枚举

这三个模块在 `lrc4cj` 里用到的主要是 `encoding` 和 `error`，`pathutil` 留给 EPUB。

---

## 10. 里程碑

| 阶段 | 产出 | 预估 |
|---|---|---|
| M1 | 环境跑通 + 时间解析 + 单测 | 0.5 天 |
| M2 | LRC 完整解析（含增强模式） | 1.5 天 |
| M3 | 编码探测 + CLI demo（打印时间轴） | 1 天 |
| M4 | SRT 解析 + LRC↔SRT 互转 | 1 天 |
| M5 | 打磨文档、README、`cjpm publish` | 1 天 |

**合计约 5 天。**

---

## 11. 发布到中心仓

```bash
# 1. 配置 token（SDK 内 tools/config/cangjie-repo.toml）
# 2. 打包
cjpm bundle
# 3. 发布
cjpm publish
```

**发布前检查清单**：
- [ ] `cjpm test` 全绿
- [ ] README 含：一句话简介、安装方式、最小示例、支持的格式矩阵
- [ ] 每个 public API 有文档注释
- [ ] LICENSE（建议 MulanPSL-2.0 或 Apache-2.0，与 Cangjie-TPC 主流一致）
- [ ] 版本号从 `0.1.0` 起

---

## 12. 风险表

| 风险 | 影响 | 缓解 |
|---|---|---|
| 正则是 ASCII-only | 解析逻辑受限 | 结构与内容分离原则（见 2.4） |
| 仓颉 SDK 版本间 breaking change | 项目中断 | 全程锁定 1.1.0 LTS，不追新、不切 Nightly |
| GBK 老文件解码失败 | 中文乱码 | 先自行实现 UTF-8 校验 + 回落，必要时引入 `charset4cj` |
| 仓颉语法细节与本文档示例有出入 | 返工 | 本文档代码为**设计意图示意**，实现时以官方 API 手册为准 |

---

## 13. 立刻可以做的事

1. **搭骨架**：`cjpm init --name lrc4cj --type=static`，按第 4 节建目录。
2. **先实现 `timestamp.cj` 和它的单测** —— 这是整个项目的地基，厘秒/毫秒归一化的坑必须先锁死。
3. **准备测试素材**：找 3～5 份真实 LRC（含增强格式、GBK 编码的），放进 `testcase/`。
