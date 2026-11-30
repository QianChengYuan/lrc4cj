# lrc4cj ROADMAP

> 项目：lrc4cj —— 仓颉语言 LRC/SRT 歌词与字幕解析库
> 基线：Cangjie SDK 1.1.0 LTS
> 许可证：MulanPSL-2.0
> 当前版本：v0.12.0（已发布中心仓 v0.1.0 ～ v0.10.0；v0.11.0、v0.12.0 待发布）
> 文档目标：明确改进方向、优先级、版本规划与验收标准

---

## 0. 修订说明

本文档经两轮评审修订，以下记录关键决策的演进过程。

### v2 相对初稿

| 修订项 | 初稿 | v2 | 理由 |
|---|---|---|---|
| 流式解析内存要求 | O(1) | O(单行缓冲) | O(1) 与"输出有序"契约矛盾，详见 6.3 |
| KRC / QRC | P2 任务 | 移出，进非目标 | 维护成本高、格式不稳定，上游一变就得跟 |
| P0 数量 | 8 项大块头 | 6 项功能 + 1 项发布 | 0.x 阶段避免过度建设 |
| 文件名兜底元数据 | 缺失 | **新增 P0** | 真实 LRC 普遍无元数据标签 |
| `--stdin` | 隐含在 CLI 增强 | **提为 P0** | 最优雅的中文路径解法 |

### v3 相对 v2

根据评审意见修正 4 处硬错误、软化 1 处定性、补充 2 个缺口：

| # | 位置 | 问题 | 修正 |
|---|---|---|---|
| 1 | 0 节 / 5 节 | P0 数量表述与清单不一致 | 统一为「6 项功能 + 1 项发布」 |
| 2 | 6.1 | 文件名兜底方向写反（写成"歌手 - 歌名"） | 改为**歌名在前、歌手在后**；补充分隔符清单与全角括号策略 |
| 3 | 6.2 | `--stdin` "天然支持多文件"不成立 | 管道无法感知文件边界，改为"配合 shell 循环" |
| 4 | 6.3 / 7 节 | "O(活跃行数)"是调用方概念，非库契约 | 改为 **O(单行缓冲)** |
| 5 | 2.4 / 5 节 | KRC/QRC 定性过重（"法律风险"） | 改为维护成本与格式稳定性表述 |
| 6 | 8 节 | 缺依赖许可证兼容性 | **新增风险行**（硬门槛） |
| 7 | 4 节 | 缺 0.x semver 策略 | **新增 4.0 版本策略** |
| 8 | 8 节 | 依赖许可证兼容性 | ✅ **已确认解除**：charset4cj 采用 MulanPSL-2.0，与本项目一致，硬门槛解除 |

### v4（本版，定稿）

打磨级修订，1、2 为逻辑与命名问题，3、4 补说明，5 补入口约定：

| # | 位置 | 问题 | 处理 |
|---|---|---|---|
| 1 | 6.1 / 6.1.2 | "默认 TitleFirst"与"不做启发式猜测"表述冲突 | 明确区分**默认值**（固定约定）与**启发式**（运行时判断），并附对比表 |
| 2 | 6.1.2 | enum 第三值 `Auto` 名实相反（"自动"实为"不自动"） | 改名 **`NoSplit`**，并留改名说明 |
| 3 | 6.2 | `--stdin` 编码依赖未说明 | 补充：完整能力依赖 charset4cj 集成，落地前仅支持 UTF-8；Windows 二进制模式提示 |
| 4 | 6.1 | 目录名中的歌手信息未处理 | 补**已知限制**：不解析目录名，并说明边界划分理由 |
| 5 | 6.1.1 | `fileNameGuess` 数据流未说明 | 补充入口约定：`parseFileName` 为独立纯函数，`Lyrics` 懒解析 |

---

## 1. 背景与现状

### 1.1 已实现能力

- 基础 LRC 行级时间轴解析与序列化
- 增强 LRC 逐字时间轴
- 元数据标签 `[ti]` `[ar]` `[al]` `[by]` `[offset]` `[length]`
- plain 纯文本歌词
- SRT 字幕读写、LRC ↔ SRT 互转
- WebVTT 字幕读写、LRC ↔ WebVTT 互转（v0.3.0）
- 播放器热路径二分定位 `Lyrics.indexAt(timeMs)`
- BOM 嗅探与 UTF-8 校验
- GBK / GB18030 解码（charset4cj 集成，v0.2.0）
- 文件名兜底元数据 `parseFileName` / `bestTitle` / `bestArtist`（v0.2.0）
- 统一错误类型 `ParseError` + `ErrorPosition`（行号、字节偏移、转码指引，v0.2.0）
- 容错解析：缺失序号、时间重叠、乱序、负时间（v0.2.0）
- CLI `--stdin` 管道输入支持（v0.2.0）
- 歌词编辑 API `LyricsEditor`（增删改行、合并、拆分、偏移、缩放、排序、去重，v0.3.0）
- JSON / CSV / 纯文本导出（v0.3.0）
- Builder 模式 `LyricsBuilder`（链式构造，v0.3.0）
- 流式解析 `parseLrcStream` / `parseSrtStream` / `parseWebVttStream`（逐行回调，O(单行缓冲)，v0.3.0）
- CLI 演示程序与 API 示例集
- 自动编码检测（UTF-16 / Big5 / Shift_JIS）与输出编码指定（v0.6.0 / v0.7.0）
- SMI / TTML 解析、MP3 ID3 内嵌歌词（v0.8.0）
- 插件化注册表与异步解析（v0.9.0）
- TTML 逐字 / 译文 / amll:meta、LRC 毫秒无损、VTT 容错、ID3 unsynchronisation（v0.9.3）
- 行结束时间 `LyricLine.end` / `durationMs()` 与严格模式（v0.10.0）
- 338 个单元测试、`testcase/` 29 份样本

### 1.2 已完成的状态里程碑

| 事项 | 状态 |
|---|---|
| `cjpm publish` 发布中心仓 v0.1.0 | ✅ 成功 |
| `cjpm publish` 发布中心仓 v0.2.0 | ✅ 成功 |
| 下游安装验证（模拟用户 `cjpm build`） | ✅ 通过 |
| 播放时间轴偏差（CLI 时间 ×100） | ✅ 已修复 |
| 倍速精度（整数除法截断 + 自累加时钟） | ✅ 已修复，改用 MonoTime 真实时钟驱动 |
| Windows 中文路径（`--path-env`） | ✅ 已验证可行，暂用此方案 |
| charset4cj 集成（GBK / GB18030 解码） | ✅ v0.2.0 完成 |
| 文件名兜底元数据 | ✅ v0.2.0 完成 |
| 统一错误类型（ParseError + ErrorPosition） | ✅ v0.2.0 完成 |
| CLI `--stdin` 管道输入 | ✅ v0.2.0 完成 |
| WebVTT 解析与序列化 | ✅ v0.3.0 完成 |
| 歌词编辑 API（LyricsEditor） | ✅ v0.3.0 完成 |
| JSON / CSV / 纯文本导出 | ✅ v0.3.0 完成 |
| Builder 模式（LyricsBuilder） | ✅ v0.3.0 完成 |
| 流式解析（LRC / SRT / WebVTT / ASS / SMI / TTML） | ✅ v0.3.0 起，v0.12.0 补齐 ASS/SMI/TTML |
| 单元测试 188 个全绿 | ✅ v0.4.0 完成 |
| 输出编码与字节级序列化 | ✅ v0.6.0 完成 |
| 自动编码检测与 UTF-16/Big5/Shift_JIS 输入 | ✅ v0.7.0 完成 |
| 多平台 CI（Linux 托管 + Windows 自托管） | ✅ v0.7.0 完成 |
| 单元测试 237 个全绿 | ✅ v0.7.0 完成 |
| 单元测试 274 个全绿、插件注册表 / 异步解析 | ✅ v0.9.0 完成 |
| 评审修复（offset 往返、增强行前缀、缓存、VTT 首块、编码一致性、编辑器副作用），测试 291 | ✅ v0.9.1 完成 |
| TTML 裸秒 begin（Apple Music / AMLL），测试 292 | ✅ v0.9.2 完成 |
| TTML 逐字 / 译文 / 元数据、LRC 毫秒、VTT 容错、ID3 unsync、异步注册表注入，测试 302 | ✅ v0.9.3 完成 |
| 行结束时间 + 严格模式，测试 322 | ✅ v0.10.0 完成 |

### 1.3 主要短板

- ~~**编码支持有限**：仅 UTF-8，GBK / GB18030 / UTF-16 直接报错~~ ✅ v0.7.0 已解除：UTF-16 / Big5 / Shift_JIS 输入与自动检测均已落地
- **大文件内存优化**：流式解析已有，但内存池复用与 `ByteBuffer` 仍未做（v0.8.0 评估）
- **元数据获取不完整**：真实 LRC 普遍缺少元数据标签，信息在文件名里，当前无法提取
- **字幕格式单一**：仅 LRC / SRT，缺 WebVTT、ASS/SSA
- **错误信息粗糙**：缺少行号、字节偏移、转码指引
- **中文路径依赖 workaround**：`--path-env` 是权宜之计，`--stdin` 才是正解
- **工具链与生态较薄**：CLI 能力有限，无多平台 CI

---

## 2. 改进目标

### 2.1 短期目标（v0.2.0）

- 补齐 GBK / GB18030 解码能力
- **文件名兜底元数据**与 **`--stdin`**，彻底解决中文路径与元数据缺失
- 错误信息提供行号、字节偏移与转码指引
- 建立真实样本测试集

### 2.2 中期目标（v0.3.0 ~ v0.4.0）

- 扩展字幕格式：WebVTT、ASS/SSA
- 歌词编辑 API 与 JSON / CSV 导出
- Builder 模式与统一错误类型
- 流式解析与大文件优化
- 播放器集成组件与事件回调

### 2.3 长期目标（v1.0.0）

- 中心仓稳定版，语义化版本
- API 冻结
- 成为仓颉生态中通用的歌词 / 字幕处理基础设施

> **v1.0.0 前置条件**：API 冻结不应基于猜测。建议满足以下任一条件后再冻结：
> ① 至少 3 个外部用户实际使用；② 累计处理 10 个以上真实 issue。

### 2.4 非目标

- 不做完整 ASS 样式渲染
- 不做音频解码与播放
- 不做云端歌词服务
- **不实现 KRC / QRC 等厂商私有格式** —— 出于维护成本与格式稳定性考虑：私有格式无公开规范，上游一变就得跟随，且不保证向后兼容
- **不解析任何 DRM / 加密内容**

---

## 3. 改进方向

### 3.1 编码与国际化

| 任务 | 说明 | 优先级 |
|---|---|---|
| 集成 charset4cj | 支持 GBK / GB18030（GB18030 为 GBK 超集，实现其一即可覆盖）。**已确认 MulanPSL-2.0，许可证无阻塞** | **P0** |
| 错误信息增强 | 报错含行号、字节偏移、疑似编码、转码示例 | **P0** |
| 编码测试集 | 覆盖 UTF-8 / GBK / BOM / 混合编码边界样本 | **P0** |
| ✅ 自动编码检测 | v0.7.0 落地：BOM + UTF-8 校验 + UTF-16 NUL 特征 + 替换符统计打分；未引入 `chardet4cj`，误判样本积累后再评估 | P1 |
| ✅ 输出编码指定 | v0.6.0 落地：`encodeText` / `serializeBytes` / CLI `--encoding`，直通 charset4cj 注册表 | P1 |
| ✅ UTF-16LE/BE | 输入侧 v0.7.0 完成（`decodeWithCharset`），输出侧 v0.6.0 完成（`encodeText`）；解析器路径入口直接接受 UTF-16 字节仍待评估 | P2 |
| ✅ Big5 / Shift_JIS | 输入/输出两侧分别于 v0.7.0 / v0.6.0 完成，charset4cj 1.0.5 已注册 | P2 |

### 3.2 格式与功能拓展

| 任务 | 说明 | 优先级 |
|---|---|---|
| **文件名兜底元数据** | 从 `海底（Live） - 凤凰传奇.lrc` 提取 title / artist | **P0** |
| ✅ 增强 LRC | 双语 / 翻译行、罗马音、更多元数据标签（双语配对 v0.4.0 完成） | P1 |
| ✅ WebVTT | 解析与序列化 | P1 |
| SRT 增强 | 保留粗体、斜体、颜色、位置（`<b>`/`<i>`/`<u>`/`<font>` 原样保留，不渲染，与 ASS 策略一致）。**建议 v0.6.0** | P1 |
| ✅ 歌词编辑 API | 增删改行、合并、拆分、偏移、缩放、排序、去重 | P1 |
| ✅ 导出格式 | JSON、CSV、纯文本 | P1 |
| ✅ 流式解析 | 大文件逐行回调 | P1 |
| ✅ ASS/SSA | 基础解析，保留样式标签 | P2 |
| ✅ SMI / TTML | v0.8.0 已完成：`SmiParser` / `TtmlParser`，解析-only | P2 |
| ✅ 音频元数据 ID3 | v0.8.0 已完成：`lrc4cj.id3`，自实现无新依赖；v0.9.3 补 unsynchronisation | P2 |
| ✅ 行结束时间 | v0.10.0：`LyricLine.end` + `durationMs()`，六解析器填充 | P1 |

> **已移除**：KRC / QRC（见 2.4 非目标）

### 3.3 API 与架构

| 任务 | 说明 | 优先级 |
|---|---|---|
| 统一错误类型 | 含位置信息（行、列、字节偏移） | **P0** |
| ✅ Builder 模式 | LyricsBuilder / 流式 API | P1 |
| 不可变 / 可变 Lyrics | 提供安全编辑接口（`LyricsEditor` 已部分覆盖，此处指 frozen/immutable 变体）。**建议 v0.5.0 评估** | P1 |
| ✅ 插件化架构 | v0.9.0 完成：`lrc4cj.plugin` 注册表（解析器/序列化器/扩展名），编码器注册暂未做 | P2 |
| ✅ 异步 IO | v0.9.0 已完成：`lrc4cj.async` 基于 `spawn` + `Future`；v0.9.3 支持注入注册表 | P2 |
| ✅ 严格模式 | v0.10.0：六解析器 opt-in，坏行不再静默跳过 | P1 |
| ✅ TTML 逐字 / 译文 / 元数据 | v0.9.3：`<span begin>` → `LyricWord`、`x-translation`、`amll:meta` | P2 |

### 3.4 性能与健壮性

| 任务 | 说明 | 优先级 |
|---|---|---|
| 容错解析 | 非标准时间、缺失序号、重叠、乱序、负时间 | **P0** |
| ✅ 逐字定位 | 在 `indexAt` 基础上增加逐字时间轴定位 | P1 |
| ✅ 模糊测试 | 随机输入与边界输入 | P1 |
| ✅ 属性测试 | 解析 / 序列化往返一致性 | P1 |
| 覆盖率报告 | `cjpm build --coverage` + `cjcov` 生成 HTML 报告，目标 >80%。**建议 v0.5.0** | P1 |
| 大文件优化 | 流式解析已有（v0.3.0），此处指内存池复用、ByteBuffer 替代 String 拼接。**建议 v0.7.0** | P1 |
| 多平台 CI | **先 Windows + Linux**，macOS 待仓颉支持成熟。**建议 v0.7.0** | P1 |

### 3.5 工具链与生态

| 任务 | 说明 | 优先级 |
|---|---|---|
| **`--stdin`** | 从标准输入读取，彻底规避路径编码问题 | **P0** |
| 中心仓版本迭代 | 语义化版本，稳定发布节奏 | **P0** |
| CLI 增强 | 批量转换、目录处理、编码指定、进度显示（`--output-dir` / `--format` / 递归扫描）。**建议 v0.5.0** | P1 |
| ✅ `output-type` 评估 | v0.5.0 评估结论：**维持 `dynamic`**。理由：① 库体积小，DLL 携带成本可忽略；② 多工程依赖时 dynamic 避免重复内联；③ 中心仓发布流程已适配；④ 改 static 增大下游产物且需重新验证发布 | P1 |
| ✅ 播放器集成 | 同步器、事件回调 `onLineChange`（v0.4.0 完成） | P1 |
| 文档完善 | BUILD.md 补 Windows 中文路径说明（✅ 已完成）、英文文档、路线图。**建议 v0.5.0** | P1 |
| 社区建设 | 贡献指南、问题模板、good first issue。**建议 v0.5.0** | P1 |
| WASM 版本 | Web 端歌词解析；仓颉 WASM 工具链尚不成熟，作为实验特性不进主线。**建议 v1.0.0+** | P2 |

---

## 4. 版本规划

### 4.0 版本策略（0.x 阶段）

0.x 阶段按 semver 约定 **minor 版本号允许包含 breaking change**，v0.2.0 引入统一错误类型、v0.3.0 引入 Builder 模式都可能改动现有 API。为降低用户踩坑成本，明确以下约定：

- **README 显著位置标注**：`⚠️ 0.x 阶段 minor 版本可能包含 breaking change，生产环境请锁定精确版本`
- **每个版本提供 CHANGELOG**，breaking change 单独列出
- **breaking change 必须附迁移说明**（旧写法 → 新写法的最小 diff 示例）
- 中心仓发布时，版本号遵循 `MAJOR.MINOR.PATCH` 语义化规范

### v0.2.0 — 补齐真实高频需求 ✅ 已完成并发布中心仓

- ✅ 集成 charset4cj，支持 GBK / GB18030
- ✅ **文件名兜底元数据**（`parseFileName` → title / artist）
- ✅ **CLI 支持 `--stdin`**
- ✅ 错误信息增强（行号、字节偏移、转码指引）
- ✅ 真实样本测试集（覆盖现有 `testcase/` 13 份样本，含凤凰传奇真实样本）
- ✅ BUILD.md 补 Windows 中文路径说明

> 本版特征：**小、快、高频**。不做新格式，专注填真实使用中已暴露的坑。

### v0.3.0 — 格式与 API ✅ 已完成并发布中心仓

- ✅ WebVTT 解析与序列化
- ✅ 歌词编辑 API
- ✅ JSON / CSV 导出
- ✅ Builder 模式
- ✅ 统一错误类型（v0.2.0 提前完成）
- ✅ 流式解析

### v0.4.0 — 性能与生态 ✅ 已完成并发布中心仓

- ✅ ASS/SSA 基础解析
- ✅ 逐字定位
- ✅ 模糊测试与属性测试
- ✅ 播放器集成组件（LyricsSynchronizer）
- ✅ 双语歌词配对
- ☐ 多平台 CI（Windows + Linux）— 移至 v0.7.0

### v0.5.0 — 工具链与文档完善 ✅ 已完成并发布中心仓

- ✅ CLI 批量转换、目录处理（`--batch` / `--output-dir` / `--format`）
- ✅ 覆盖率报告（cjcov：行 ~77%，分支 ~94%，函数 ~87%）
- ✅ 英文文档与贡献指南（README.en.md / CONTRIBUTING.md）
- ✅ `output-type` 评估（结论：维持 dynamic）

### v0.6.0 — 格式增强与编码（P1 ✅ 已完成）

- ✅ SRT 样式保留（`<b>`/`<i>`/`<u>`/`<font>` 原样保留，不渲染）—— 实测**解析与序列化两侧本就原样保留**，本版补的是回归测试 `SrtStylePreservationTests`（解析保留 / 序列化保留 / 二次往返稳定）
- ✅ 输出编码指定 —— 实现为 `encodeText(text, charsetName!)` + `serializeBytes(lyrics, format!, outputEncoding!)`，可选任意 charset4cj 编码（不止 gbk/gb18030）；CLI 同步新增 `--encoding`
- ✅ 自动编码检测 —— v0.7.0 以 BOM + UTF-8 校验 + UTF-16 NUL 特征 + 替换符统计打分落地（未引入 chardet4cj，避免新依赖）

> 落点（v0.6.0，2026-10-16）：`lrc4cj.encoding.encodeText`、`lrc4cj.core.serializeBytes`、CLI `--encoding <名称>`；单测 188 → **208 例**（新增 `src/test/encoding_output_test.cj`，含 GBK 字节锚定 `D6 D0 CE C4`、UTF-16LE 字节锚定 `41 00 2D 4E`、Big5/Shift_JIS 回读、未知编码名与 ASS 序列化的报错路径）。

### v0.7.0 — 编码输入与生态（P1 ✅ 已完成，2026-11-28）

- ✅ 自动编码检测：`DetectedEncoding` / `detectEncoding` / `detectedEncodingName`，统计打分平局优先 GB18030（未引入 chardet4cj）
- ✅ 输入侧通用解码：`decodeWithCharset`，UTF-16LE/BE（自动剥 BOM）、Big5、Shift_JIS、GBK 等 charset4cj 注册编码
- ✅ `decodeText(data, autoDetect: true)`：默认 false，严格模式行为与 v0.6.0 完全一致
- ✅ CLI `--input-encoding <名称|auto>`：单文件与 `--batch` 均支持；`detectFormat` 联动支持新编码
- ✅ 多平台 CI：`.gitcode/workflows/ci.yml`（Linux 托管池 + Windows 自托管 Runner，Runner 需预装 Cangjie SDK）
- ⏳ 大文件优化（内存池复用、ByteBuffer 替代 String 拼接）—— 移至 v0.8.0 评估，流式解析已覆盖主要场景

> 落点（v0.7.0，2026-11-28）：`lrc4cj.encoding.detectEncoding` / `decodeWithCharset`、`decodeText` 新增 `autoDetect` 命名参数；单测 208 → **237 例**（新增 `src/test/encoding_input_test.cj` 29 例）。本地 Windows / SDK 1.2.0 全绿，CLI 实测 UTF-16LE 文件读取正常。

### v0.8.0 — 编码与格式扩展（P2 部分完成）

- ✅ UTF-16LE/BE 与 Big5 / Shift_JIS —— 输入侧 v0.7.0 已完成（`decodeWithCharset` / `detectEncoding`），输出侧 v0.6.0 已完成（`encodeText`）
- ✅ SMI / TTML 格式解析 —— v0.8.0 完成：`SmiParser` / `TtmlParser`，`begin` 支持时钟/偏移/帧；`detectFormat` 与 CLI `--batch` 联动，解析-only
- ✅ 音频元数据 ID3（读取 MP3 内嵌歌词）—— `lrc4cj.id3.parseId3Lyrics` / `parseId3LyricsBytes`，v2.2/2.3/2.4 USLT/ULT，CLI `.mp3` 自动提取，**未引入新依赖**
- ⏳ 大文件优化（由 v0.7.0 顺延）—— 本版做了低风险部分：`normalizeLineEndings` 对 LF-only 输入零拷贝；内存池复用与 `ByteBuffer` 替代 `String` 暂缓（见下方评估）

> 落点（v0.8.0，2026-11-28）：`lrc4cj.core.SmiParser` / `TtmlParser` / `LyricFormat.Smi` / `.Ttml`、`lrc4cj.id3`；单测 237 → **261 例**（`parser_smi_ttml_test.cj` 15 例 + `id3_test.cj` 9 例）。TTML `1500ms` 误判为 `1500m` 已修复。

> **大文件优化评估结论**：现有序列化器已用 `StringBuilder`，解析器逐行处理，`Lyrics` 构造一次排序（v0.9.1 起不再缓存时间戳数组，`indexAt` 直接对 `lines` 二分）；
> 主要可优化点是 `normalizeLineEndings` 的两次全量 `replace`，已在本版以 LF-only 快路径消除。
> 内存池复用 `LyricLine` 与 `ByteBuffer` 替代 `String` 属于架构级改动，收益需真实大文件基准数据支撑，暂不投入。

### v0.9.0 — 架构与异步（P2 ✅ 已完成）

- ✅ 插件化架构（解析器/序列化器注册 + 扩展名映射）—— `lrc4cj.plugin.ParserRegistry` / `SerializerRegistry`
- ✅ 异步 IO —— `lrc4cj.async.parseAsync` / `parseTextAsync` / `parseBatchAsync` / `waitAll`（`spawn` + `Future`）

> 落点（v0.9.0，2026-11-28）：单测 261 → **274 例**（`plugin_test.cj` 9 例 + `async_test.cj` 4 例）；
> `LyricFormat` 实现 `ToString`；注册表读写由 `Mutex` 保护。

### v0.9.1 — 评审修复（2026-11-29 ✅ 已发布）

- ✅ LRC `[offset]` 往返不再二次平移；增强行序列化保留文本前缀
- ✅ 删除 `starts` 缓存，`indexAt` 直接二分；构造防御性拷贝
- ✅ WebVTT 头与首 cue 同块可解析；六解析器 `parse` 启用自动编码检测
- ✅ `LyricsEditor` 深拷贝 meta、继承 fileName；同步器跨行字回调修复
- ✅ Builder.offset 与解析语义对齐；exportJson 补 extra/words；扩展名白名单
- ✅ 新增 `regression_test.cj` 17 例，274 → 291

### v0.9.2 — TTML 裸秒（2026-11-29 ✅ 已发布）

- ✅ Apple Music / AMLL TTML 的裸秒 `begin="1.278"` 解析（真实样本行数 6/18 → 18/18、53/78 → 78/78）
- ✅ 真实文件验证：SRT / ASS / VTT / SMI / LRC / ID3 共 12 个网络真实样本

### v0.9.3 — 格式与体验增强（2026-11-29 ✅ 已发布）

- ✅ TTML `<span begin>` 逐字、`x-translation` 译文、`amll:meta` 元数据
- ✅ LRC 序列化毫秒无损（非整十毫秒输出三位）
- ✅ WebVTT 容错：块内多条时间行、缺空行、正文含 `-->`
- ✅ ID3 unsynchronisation（标签级 + v2.4 帧级）与空帧跳过
- ✅ 异步 `parseAsyncWith` / `parseBatchAsyncWith` 注入自定义注册表
- ✅ `v093_test.cj` 10 例，292 → 302

### v0.10.0 — 行结束时间与严格模式（2026-11-29 ✅ 已发布）

- ✅ `LyricLine.end` + `durationMs()`；SRT/VTT/ASS/SMI/TTML 解析填充
- ✅ SRT/VTT 序列化优先真实时长；编辑器 / Builder / exportJson 同步维护
- ✅ 六解析器 `parseText(..., strict: true)` 抛 `LrcException`（LRC 带行号/字节偏移）
- ✅ ASS 三位小数按毫秒解析（修复 10× 放大）
- ✅ `v0100_test.cj` 20 例，302 → 322

> **0.10.0 破坏性变更**：`LyricLine` 新增 `end` 字段；使用位置参数构造的下游代码需改用命名参数 `end:` 或保持默认。
### v1.0.0 — 稳定版

- API 冻结（需满足 2.3 前置条件）
- 中心仓正式发布
- 文档完善
- 生态示例与教程
- WASM 版本（视仓颉工具链成熟度决定）

> 0.x 阶段坚持**小步快跑**，每个版本都能发、都能用。避免攒大版本导致中途失去动力。

---

## 5. 任务清单（可转 Issue）

### P0 ✅ 全部完成

共 **6 项功能 + 1 项发布**（发布项为收尾动作，非独立功能）。

- [x] 集成 charset4cj，支持 GBK / GB18030
- [x] 文件名兜底元数据：从 `歌名 - 歌手.lrc` 提取 title / artist（**歌名在前**，详见 6.1）
- [x] CLI 增加 `--stdin`，支持管道输入
- [x] 错误信息包含行号、字节偏移、转码指引
- [x] 容错解析：缺失序号、时间重叠、乱序
- [x] 真实样本测试集（UTF-8 / GBK / BOM / CRLF / 脏数据）
- [x] 中心仓发布 v0.2.0 ← 发布项

### P1

> 以下为 v0.3.0 规划视角的清单；截至 v0.10.0，其中核心项均已完成（新增项见 5.4）。
共 **19 项**（v0.3.0 规划时；核心项已完成）。

#### 已完成 ✅

- [x] WebVTT 解析与序列化（v0.3.0）
- [x] 增强 LRC 双语 / 翻译行（v0.4.0，`pairBilingual` / `extractTranslations`）
- [x] 流式解析（v0.3.0，`parseLrcStream` / `parseSrtStream` / `parseWebVttStream`）
- [x] 歌词编辑 API（v0.3.0，`LyricsEditor`）
- [x] JSON / CSV 导出（v0.3.0，`exportJson` / `exportCsv` / `exportPlainText`）
- [x] Builder 模式（v0.3.0，`LyricsBuilder`）
- [x] 统一错误类型（v0.2.0，`ParseError` + `ErrorPosition`）
- [x] 逐字定位（v0.4.0，`locateWord` / `currentWord` / `WordPosition`）
- [x] 模糊测试与属性测试（v0.4.0，`fuzz_test.cj` 10 例）
- [x] 播放器集成组件（v0.4.0，`LyricsSynchronizer`）

#### 待完成（按建议版本分组）

**v0.5.0 — 工具链与文档完善 ✅ 已完成**

| 任务 | 说明 | 难度 | 依赖 |
|---|---|---|---|
| ✅ CLI 批量转换、目录处理 | `lrc4cjcli` 支持目录递归扫描 `*.lrc`/`*.srt`，批量转换输出到指定目录；`--output-dir` / `--format` 参数 | M | 无 |
| ✅ 覆盖率报告 | `cjpm build --coverage` + `cjcov` 生成 HTML 报告，行 ~77%，分支 ~94%，函数 ~87% | S | cjcov 工具 |
| ✅ 英文文档与贡献指南 | 英文 README.en.md；CONTRIBUTING.md + Issue 标签 | M | 无 |
| ✅ `output-type` 评估 | 结论：维持 `dynamic`（库体积小，DLL 成本可忽略；多工程共享避免重复内联） | S | 无 |

**v0.6.0 — 格式增强与编码**

| 任务 | 说明 | 难度 | 依赖 |
|---|---|---|---|
| ✅ SRT 样式保留 | **已确认并回归锁定（v0.6.0）**：SRT 的 `<b>`/`<i>`/`<u>`/`<font>` 标签原样保留到 `text`（与 ASS 样式标签策略一致），不渲染。解析侧 `parser_srt.cj` 本就按原文追加，本版补 `SrtStylePreservationTests` 固定行为 | S | 无 |
| ✅ 输出编码指定 | **已落地（v0.6.0）**：`encodeText(text, charsetName!)` + `serializeBytes(lyrics, format!, outputEncoding!)`，编码名直通 charset4cj 注册表（gbk/gb18030/utf-16le/big5/shift_jis…）；CLI 新增 `--encoding`。实现比原计划更宽——不只 gbk/gb18030 | S | charset4cj（已有） |
| ✅ 自动编码检测 | **已落地（v0.7.0）**：BOM + UTF-8 校验 + UTF-16 NUL 特征 + 替换符统计打分，未引入 chardet4cj（避免新依赖）；平局优先 GB18030，显式 `decodeWithCharset` 可作兜底 | M | 无新依赖 |

**v0.7.0 — 编码输入与生态 ✅ 已完成**

| 任务 | 说明 | 难度 | 依赖 |
|---|---|---|---|
| ✅ 输入侧编码扩展 | `decodeWithCharset` 支持 UTF-16LE/BE（自动剥 BOM）、Big5、Shift_JIS、GBK 等；`decodeText(autoDetect: true)` 与 CLI `--input-encoding` 联动 | M | charset4cj（已有） |
| ✅ 多平台 CI | `.gitcode/workflows/ci.yml`：Linux 托管池 + Windows 自托管 Runner；macOS 待仓颉支持成熟 | M | GitCode CI |
| ⏳ 大文件优化 | 流式解析已有（v0.3.0），此处指内存池复用 `LyricLine` 缓冲、`ByteBuffer` 替代 `String` 中间拼接 —— 移至 v0.8.0 评估 | L | 流式解析（已完成） |

> **难度说明**：S = 数十行/半天内，M = 数百行/1-2 天，L = 需架构调整/3+ 天

### P2

共 **8 项**（已完成 7 项，待完成 1 项）。

#### 已完成 ✅

- [x] ASS/SSA 基础解析（v0.4.0，`AssParser` + `LyricFormat.Ass`）
- [x] UTF-16LE/BE 与 Big5 / Shift_JIS（v0.6.0 输出侧 + v0.7.0 输入侧）
- [x] SMI / TTML 基础解析（v0.8.0，`SmiParser` / `TtmlParser`）
- [x] MP3 内嵌歌词读取（v0.8.0，`lrc4cj.id3`）
- [x] 异步 IO（v0.9.0，`lrc4cj.async`）
- [x] 插件化架构（v0.9.0，`lrc4cj.plugin`）

#### 待完成（按主题分组）

**编码扩展（v0.8.0）**

| 任务 | 说明 | 难度 | 依赖 |
|---|---|---|---|
| ✅ UTF-16LE/BE | 输入侧 v0.7.0 完成（`decodeWithCharset` 自动剥 BOM + 无 BOM NUL 启发式）；输出侧 v0.6.0 已可用（`encodeText`）。仍缺：解析器路径入口直接接受 UTF-16 文件字节（当前需先 `decodeText(autoDetect: true)` 再 `parseText`） | M | charset4cj（已有） |
| ✅ Big5 / Shift_JIS | 输入侧 v0.7.0 完成（`decodeWithCharset` + 自动检测统计打分）；输出侧 v0.6.0 已可用。charset4cj 1.0.5 已注册 BIG5 / SHIFT_JIS，无需新依赖 | M | charset4cj（已有） |

**格式扩展（v0.8.0）**

| 任务 | 说明 | 难度 | 依赖 |
|---|---|---|---|
| ✅ SMI / TTML | v0.8.0 完成：`SmiParser` / `TtmlParser`，TTML begin 支持时钟/偏移/帧；解析-only，CLI `--batch` 支持 | M | 无 |
| ✅ 音频元数据 ID3 | v0.8.0 完成：自实现 ID3v2.2/2.3/2.4 USLT/ULT 帧读取，未引入新依赖；写入暂不做 | L | 无新依赖 |

**架构与异步（v0.9.0）**

| 任务 | 说明 | 难度 | 依赖 |
|---|---|---|---|
| ✅ 异步 IO | v0.9.0 完成：`lrc4cj.async`，`spawn` + `Future<Lyrics>` 包装同步解析；std.io 本身仍同步 | L | std.sync.Future（已有） |
| ✅ 插件化架构 | v0.9.0 完成：`ParserRegistry` / `SerializerRegistry`，内置实现默认注册；编码器注册暂未做 | M | 无 |

**平台扩展（v1.0.0+）**

| 任务 | 说明 | 难度 | 依赖 |
|---|---|---|---|
| WASM 版本 | Web 端歌词解析；仓颉 WASM 工具链尚不成熟，作为实验特性不进主线 | L | 仓颉 WASM 工具链 |

> **难度说明**：S = 数十行/半天内，M = 数百行/1-2 天，L = 需架构调整/3+ 天
>
> **P2 定位**：远期需求，非主线路径。P1 全部完成后按用户反馈决定是否启动 P2，避免过早投入低频需求。

### 5.4 后续计划（v0.11+ 候选）

| 任务 | 说明 | 优先级 |
|---|---|---|
| ✅ `parse(path, strict!)` | v0.11.0 已将严格模式暴露到文件入口 | P1 |
| ✅ 编码置信度 | v0.11.0：`analyzeEncoding` 返回 `EncodingGuess`（编码 + 置信度 + 候选） | P1 |
| ✅ SMI / TTML / ASS 流式 | v0.12.0：`parseAssStream` / `parseSmiStream` / `parseTtmlStream` | P1 |
| CI 加强 | cjlint 失败即阻断、`--coverage` 门禁、SDK 1.1/1.2 矩阵 | P1 |
| ✅ ID3 SYLT | v0.12.0：`parseId3Sylt` / `parseId3SyltBytes`（SYLT/SLT） | P2 |
| 不可变 `Lyrics` 变体 | frozen 视图，避免外部改 `lines` 破坏二分假设 | P2 |
| 覆盖率 > 80% | 当前行覆盖约 77%，补异常路径与边界样本 | P2 |

### 已移除

- ~~KRC / QRC 解析~~ —— 厂商私有格式，维护成本高、格式不稳定，已列入非目标（见 2.4）

---

## 6. 关键设计要点

### 6.1 文件名兜底元数据

真实世界的中文 LRC（网易云、QQ音乐导出）**普遍不含 `[ti]` `[ar]` 标签**，歌名与歌手全在文件名中。

**切分方向默认为「歌名在前、歌手在后」**（覆盖网易云 / QQ音乐主流格式）。

> ⚠️ 措辞澄清：这是**固定约定**（编译时确定、可预期、可被 `order` 覆盖），**不是运行时启发式猜测**。库内不存在"根据内容动态判断哪个是歌名"的逻辑 —— 详见 6.1.2。

```
海底（Live） - 凤凰传奇.lrc
   ↓ parseFileName()
title  = "海底（Live）"     ← 分隔符左侧
artist = "凤凰传奇"         ← 分隔符右侧
```

**分隔符清单**（不唯一，需全部覆盖）：

| 形态 | Unicode | 说明 |
|---|---|---|
| `" - "` | space + U+002D + space | 标准形式，前后各一空格（最常见） |
| `"–"` / `"—"` | U+2013 / U+2014 | en dash / em dash |
| `"－"` | U+FF0D | **全角连字符**，中文输入法下极易打出，实际文件名中会碰到 |
| `"-"` | U+002D | 裸连字符（最宽松，最后尝试） |

**匹配优先级**：从最具体到最宽松依次尝试 —— `" - "` → `"–"` / `"—"` → `"－"` → `"-"`。这样可避免把歌名本身的连字符误判为分隔符（如 `A-B` 这类英文名）。

**⚠️ 保守规则：分隔符出现多次时不切分**

优先级只解决"用哪个字符切"，解决不了"多个分隔符时切哪个位置"：

```
A - B - C.lrc
   → A / "B - C"？  还是 "A - B" / C？
```

网易云/QQ音乐格式下歌名含连字符的概率高于歌手名，取第一个匹配位切分看似合理 —— 但**这仍是不可靠信号**。猜错的代价（歌名或歌手字段错误且难以察觉）远大于不切分的代价。

因此采用保守策略：

| 分隔符出现次数 | 行为 |
|---|---|
| 0 次 | 整体作为 `title`，`artist` 留空 |
| **1 次** | 正常切分（最常见情况，覆盖绝大多数真实文件） |
| **≥2 次** | **不切分**，整体作为 `title`，`artist` 留空 |

**全角括号策略：保留**。

`（）`、`【】`、`[]` 中的内容属于标题语义的一部分（`海底（Live）` 表示现场版），去除会丢失信息，因此**不做去除，原样保留在 title 中**。只有 `.lrc` 扩展名被剥离。

其他要点：
- 提供 `Lyrics.bestTitle()` 与 `Lyrics.bestArtist()`，**两者均优先取 `meta` 字段、回落文件名推断**，保持 API 对称（见 6.1.1）
- 顺序由调用方通过 `order` 参数覆盖；**库内不做启发式猜测**（见 6.1.2）

**已知限制：不解析目录名。**

真实音乐库常见结构 `凤凰传奇/海底（Live）.lrc` —— 歌手信息在目录名中，文件名只有歌名。当前 `parseFileName` 只处理文件名部分，目录中的歌手信息**不会提取**。

这是有意的边界划分：解析目录名会引入平台路径差异（分隔符、`..`、UNC 路径等），且与库"解析给定文本"的定位不符。若后续确有需求，可另提供 `parsePath()`，但需单独评估平台兼容性。

> 成本约数十行，但直接决定"用户拿到 Lyrics 对象能否知道歌名"。

#### 6.1.1 `bestTitle()` / `bestArtist()` 对称性

两者必须成对提供，否则 API 不对称会让用户困惑（"为什么 title 有兜底 artist 没有"）。行为一致：

```cj
// 伪代码：两者逻辑对称
func bestTitle(): String {
    if (!meta.title.isEmpty())  { return meta.title }
    return fileNameGuess.title       // 可能为空
}
func bestArtist(): String {
    if (!meta.artist.isEmpty()) { return meta.artist }
    return fileNameGuess.artist      // 可能为空
}
```

**注意**：两者都可能返回空串 —— 当文件名为 `A - B - C.lrc`（保守规则不切分）且无元数据标签时。这是**预期行为**，不是 bug，文档需明确说明。

**数据流（入口约定）**：

```cj
// parseFileName 为独立纯函数，不依附于 Lyrics
public func parseFileName(path: String, order: FileNameOrder): FileNameGuess

public struct FileNameGuess {
    public let title: String    // 可能为 ""
    public let artist: String   // 可能为 ""
}
```

- `parseFileName` 是**独立函数**，可单独测试、单独使用（不解析文件也能推断元数据）
- `Lyrics` **持有可选的文件名字段**（构造时注入，或由解析入口从路径捕获）
- `bestTitle()` / `bestArtist()` 在调用时才做推断（懒解析），避免构造时无谓开销

#### 6.1.2 `order` 参数：enum 而非 bool

不同来源命名习惯不统一（国内主流歌名在前，部分日韩/欧美场景可能相反）。库做启发式猜测的问题是：猜对了用户无感知，猜错了用户要花时间定位。因此让调用方**显式指定**。

```cj
public enum FileNameOrder {
    | TitleFirst    // 默认：歌名在前，歌手在后（固定约定，覆盖网易云/QQ音乐主流格式）
    | ArtistFirst   // 歌手在前，歌名在后（固定约定，顺序相反）
    | NoSplit       // 显式禁用切分：整体作为 title，artist 留空
}
```

> **关于命名**：第三值初稿写作 `Auto`，但 `Auto` 的常规语义是"自动判断"，而此处行为恰恰是"不自动判断"，名实相反。故改用 **`NoSplit`** —— 直述行为，无歧义。

**为什么用三值 enum 而不是 bool**：

- 语义自解释 —— `TitleFirst` 比 `true` 可读得多，调用处不需要查文档
- `NoSplit` 作为**显式选项**存在，比"参数缺失即不切分"更清晰；调用方能明确表达"我知道这里可能有歧义，但我不在乎"
- 便于将来扩展而不破坏 API

**默认值 vs 启发式的边界**（回应 6.1 的措辞问题）：

| 概念 | 定义 | 本设计是否包含 |
|---|---|---|
| **默认值** | 编译时确定的固定约定，行为可预期、可被参数覆盖 | ✅ `TitleFirst` 是默认值 |
| **启发式** | 运行时根据输入内容动态判断（如"这个词像歌名"） | ❌ **明确不做** |

`TitleFirst` 作为默认，属于前者而非后者 —— "不做启发式猜测"的承诺针对的是后者。

`NoSplit` 与"≥2 次分隔符不切分"的保守规则是**两个独立层次**：`NoSplit` 是调用方主动选择禁用，保守规则是库对歧义输入的默认防御。

### 6.2 `--stdin`：中文路径的最优解

`--path-env` 已验证可行，但 `--stdin` 更彻底 —— **完全不传路径，问题从根上消失**：

```powershell
Get-Content "海底（Live）-凤凰传奇.lrc" -Raw | lrc4cjcli --stdin
```

**注意：`--stdin` 本身不支持多文件**。管道会把多个文件内容连接成一个字节流，程序无法感知文件边界。多文件场景需**配合 shell 循环逐个调用**：

```powershell
Get-ChildItem *.lrc | ForEach-Object {
    Get-Content $_.FullName -Raw | lrc4cjcli --stdin
}
```

实现成本极低（约 10 行），建议优先于播放列表方案。

**⚠️ 编码依赖（前置条件）**

`--stdin` 只解决"路径如何传入"，**不解决"字节是什么编码"**。管道进来的若为 GBK 编码的 LRC，现有 UTF-8 校验仍会直接报错。因此：

> **`--stdin` 的完整能力依赖 v0.2.0 的 charset4cj 集成**。在编码转换落地前，`--stdin` 仅支持 UTF-8，覆盖面和 `--path-env` 一样窄。

**实施顺序**：charset4cj 的**许可证障碍已解除**（MulanPSL-2.0，与本项目一致，见 8 节），因此 v0.2.0 内建议按「先 charset4cj → 再 `--stdin`」的顺序推进，让 `--stdin` 一次到位支持 GBK，避免做两遍。

Windows 下另有实现细节需注意：stdin 默认为**文本模式**，可能涉及 `_setmode(_O_BINARY)` 之类的二进制模式切换，且控制台输入编码同样受 ACP 影响。因此「约 10 行」是乐观估计，实现时建议预留调试时间。

> 补充一：批量场景若需保留文件归属信息，播放列表方案（ASCII 列表文件 + 中文内容）仍是更合适的选择，两者不冲突。
> 补充二：GUI 播放器通过文件对话框 / 拖放获取路径时走系统 UTF-16 API，**不经过 argv，此问题不存在**。

### 6.3 流式解析的内存契约（修正 O(1) 表述）

初稿"内存占用 O(1)"与现有设计矛盾：LRC 解析需**按时间排序**，排序必须持有全部行，内存必然 O(n)。而 `indexAt` 的二分查找依赖"输出有序"这一契约。

**修正后的契约**：

| 模式 | 有序性 | 库的持有 | 内存 |
|---|---|---|---|
| 常规解析（默认） | 保证全局有序 | 持有全部行 | O(n) |
| 流式回调 | 不保证全局有序 | **不持有全部行** | **O(单行缓冲)** |

关键区分：**"活跃行数"是调用方的概念，不是库的契约**。流式模式下库只维护单行缓冲，是否聚合、聚合多少由调用方决定 —— 库不为调用方的聚合行为负责。

验收标准相应表述为：**流式模式下库不持有全部行，内存为 O(单行缓冲)；是否聚合由调用方决定。**

---

## 7. 验收标准

| 维度 | 标准 |
|---|---|
| 编码 | 支持 UTF-8、GBK、GB18030，测试覆盖常见样本 |
| 元数据 | 无标签的真实 LRC 能从文件名提取 title / artist |
| 中文路径 | `--stdin` 可正常处理中文文件，无需 `--path-env` |
| 格式 | LRC、SRT 解析 / 序列化往返一致；v0.3.0 起含 WebVTT；v0.4.0 起含 ASS/SSA |
| API | v0.3.0 提供 Builder、编辑 API、统一错误类型；v0.4.0 提供逐字定位、同步器、双语配对 |
| 性能 | 流式模式下库不持有全部行，内存 O(单行缓冲)；是否聚合由调用方决定 |
| 测试 | 单元测试 + 模糊测试 + 属性测试，覆盖率 >80% |
| CI | Windows + Linux 自动通过 |
| 文档 | README、API.md、BUILD.md、ROADMAP.md 完整；README 标注 0.x breaking change 提示 |
| 发布 | 中心仓可安装，语义化版本；每版附 CHANGELOG 与迁移说明 |

---

## 8. 风险与依赖

| 风险 | 类型 | 说明 | 状态 / 缓解 |
|---|---|---|---|
| 依赖许可证兼容性 | ~~硬门槛~~ **已解除** | charset4cj 采用 **MulanPSL-2.0**，与本项目许可证一致，可直接集成 | ✅ **已确认兼容**，无阻塞 |
| charset4cj API 未稳定 | 软风险 | 包名与接口可能变化 | 抽象编码接口，隔离依赖 |
| ASS 样式复杂 | 软风险 | 完整支持成本高 | 先做基础解析，保留标签 |
| WASM 仓颉支持有限 | 软风险 | 工具链不成熟 | 作为实验特性，不进主线 |
| Windows argv 编码 | 软风险 | ANSI 代码页导致中文路径异常 | `--stdin` + `--path-env` 双保险，**不依赖 SDK 修复** |
| `output-type = dynamic` | ~~软风险~~ **已评估** | 下游需携带 DLL | ✅ v0.5.0 评估结论：维持 dynamic（库体积小，DLL 成本可忽略；多工程共享避免重复内联） |
| 中心仓审核 | 软风险 | 发布流程不确定 | 提前准备制品与元数据 |
| v1.0.0 过早冻结 | 软风险 | 缺乏真实用户反馈 | 按 2.3 前置条件 gate |
| 0.x breaking change | 软风险 | minor 版本改 API 会打断用户 | 按 4.0 版本策略：README 标注 + CHANGELOG + 迁移说明 |

---

## 9. 贡献指南建议

- **模块划分**：`encoding`、`format`、`api`、`cli`、`test`
- **Issue 标签**：`good first issue`、`help wanted`、`P0`、`P1`、`P2`
- **PR 要求**：单元测试、文档更新、CI 通过
- **代码风格**：遵循仓颉官方规范
- **提交信息**：Conventional Commits

---

## 10. 附录

- 项目仓库：https://gitcode.com/yuan_1992/lrc4cj
- 仓颉 SDK：1.1.0 LTS
- 许可证：MulanPSL-2.0
- 相关依赖：
  - **`charset4cj`**（Cangjie-TPC）—— 编码**转换**，支持 GB18030（GBK 超集）。MulanPSL-2.0，与本项目一致。**✅ 已选定**
  - **`chardet4cj`**（Cangjie-TPC）—— 编码**检测**。对应 P1「自动编码检测」，v0.2.0 暂不引入（现有 BOM + UTF-8 校验 + GBK 回落已够用）
  - ~~`text_encoding4cj`~~ —— **已排除**。与 charset4cj 功能重叠（同为编码转换），且其 GBK 仅"部分支持"，弱于 charset4cj 的 GB18030；唯一优势 BOM 处理本项目已自行实现
  - `encoding4cj`（社区）—— **备选，暂不用**。encoding_rs 的仓颉移植，40 种编码、内置 BOM sniffing、`decode()` 返回 `hadErrors` 标记，覆盖率 89.93%，质量最优。但依赖 C FFI 且**官方称 Windows 构建路径未在真实硬件验证**，本项目开发环境为 Windows，风险较高。待其 Windows 支持被验证后再评估
- 测试素材：`testcase/` 共 29 份（含 GBK、BOM、UTF-16、畸形时间、无时间轴、SMI/TTML 等真实与边界样本）
- 单元测试：329 个（v0.11.0 现状）

### 已解决的历史问题（留档）

| 问题 | 现象 | 根因 | 解法 |
|---|---|---|---|
| 播放偏快 | 时间轴推进快于真实 | CLI 层误将时间 ×100 | 修正单位换算 |
| 倍速偏差 | speed=3/6/7/9 时漂移 | `stepMs / speed` 整数截断 + `timeMs` 自累加 | 改用 `MonoTime` 真实时钟驱动 |
| 中文路径异常 | `Invalid utf8 byte sequence` | Windows argv 走 ANSI 代码页 | `--path-env`（已验证）→ `--stdin`（v0.2.0） |
