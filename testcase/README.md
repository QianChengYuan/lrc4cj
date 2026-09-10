# lrc4cj 测试素材

用于 `lrc4cj` 解析器的测试用例。歌词内容均取自**公有领域**（古典诗词、传统民谣、莎士比亚十四行诗），可自由使用。

## 文件清单

| 文件 | 测试点 | 预期行为 |
|---|---|---|
| `01-basic-utf8.lrc` | 基础 LRC，UTF-8，LF | 正常解析，4 行 → 12 行歌词 |
| `02-chinese-utf8.lrc` | 中文歌词，UTF-8 | 中文不乱码，标签正则（ASCII）与内容分离 |
| `03-enhanced-word-level.lrc` | 增强 LRC（逐字 `<mm:ss.xx>`） | 解析出 `words` 数组，`isEnhanced() == true` |
| `04-multi-tag-and-negative-offset.lrc` | 多时间标签并列 + 负 offset | 一文本展开为多行；offset −250ms 后不出现负时间 |
| `05-timestamp-variants.lrc` | 时间格式变体 | 两位小数 ×10、三位小数 ×1、冒号分隔、分钟 > 99 全部正确 |
| `06-chinese-gbk.lrc` | **GBK 编码** | 编码检测 + 转码，中文正确显示 |
| `07-bom-crlf.lrc` | **带 BOM + CRLF** | BOM 剥离，CRLF 归一化 |
| `08-plain-text-no-timestamp.lrc` | 无时间轴的纯文本 | 走 plain 模式，`lines` 为空但文本可读取 |
| `09-unsorted-timestamps.lrc` | 时间轴乱序 | 输出必须按 `start` 升序 |
| `10-sample.srt` | SRT 字幕 | 序号 + `HH:MM:SS,mmm --> HH:MM:SS,mmm` 正确解析 |
| `11-metadata-only.lrc` | 只有元数据无歌词 | `lines` 为空，不报错 |
| `12-dirty-mixed.lrc` | 脏数据大杂烩 | **不崩溃**，非法内容跳过 |

## 关键测试点对照

### 厘秒 vs 毫秒（10 倍陷阱）
`05-timestamp-variants.lrc` 段 1 用两位小数（如 `[00:03.12]`），段 2 用三位小数（`[00:03.120]`）。
二者语义不同：`.12` 是厘秒 = 120ms，`.120` 是毫秒 = 120ms。
**解析后必须都是 3120ms**（0 分 3 秒 120 毫秒）—— 若段 1 被当成毫秒就会变成 3012ms，整首歌时间轴错位。

### 时间格式变体
| 写法 | 出现文件 | 归一化结果 |
|---|---|---|
| `[mm:ss.xx]` 两位小数 | 01、02 | ×10 |
| `[mm:ss.xxx]` 三位小数 | 05 段 2 | ×1 |
| `[mm:ss:xxx]` 冒号分隔 | 05 段 3 | 视作小数部分 |
| `[101:23.45]` 分钟超 99 | 05 段 4 | 不溢出 |

### 编码与换行
- `06` 是 GBK：字节流不是合法 UTF-8，需回落 GBK 解码
- `07` 字节流以 `EF BB BF` 开头（BOM），且行尾是 `0D 0A`

验证命令：
```bash
file 06-chinese-gbk.lrc        # 可能误报 ISO-8859，属正常
xxd 07-bom-crlf.lrc | head -1  # 应看到 efbbbf
```

### 增强 LRC 结构
`03` 中每行形如：
```
[00:00.00]<00:00.05>Oh <00:00.42>Danny <00:00.98>boy, ...
```
方括号是**行**开始时间，尖括号是**每个词**的开始时间。解析后：
- `LyricLine.start` = 行时间
- `LyricLine.words` = 词数组，非空即 `isEnhanced() == true`

### 脏数据（12）
包含注释行 `;`、空行、无标签行、非法标签 `[xx:yy.zz]`、行首/行尾空白、秒数 99 越界、多标签并列。
**唯一要求：不抛异常。** 其余各行按容错策略处理。

## 使用方式

```cj
// 建议：先跑 01、02 这类干净文件打通主流程
// 再用 05、06、07 验证兼容性
// 最后用 12 做健壮性验证
```

放入项目 `testcase/` 目录，配合 `src/test/*.cj` 使用。
