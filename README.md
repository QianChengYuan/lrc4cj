# lrc4cj

> 仓颉语言（Cangjie）的 LRC / SRT 歌词与字幕解析库。

一个用最小格式代价跑通仓颉 **包组织、struct/enum/class、match 模式匹配、Option 错误处理、cjpm test 单元测试** 全链路的三方库。以**动态库**形态发布，附带 CLI 演示程序与 API 示例集（均位于 [`examples/`](examples)）。

## 特性

- 基础 LRC（行级时间轴）
- 增强 LRC（逐字时间轴 / 卡拉OK，`<mm:ss.xx>字` 标记）
- 元数据标签：`[ti]` `[ar]` `[al]` `[by]` `[offset]` `[length]`，其余写入 `extra`
- 无时间轴的纯文本歌词（plain 模式）
- SRT 字幕格式（读写）
- LRC ↔ SRT 互转（SRT 结束时间按"下一行起始"估算，末行默认 +3s）
- 播放器热路径二分定位 `Lyrics.indexAt(timeMs)`，O(log n)
- BOM 嗅探 + UTF-8 校验；GBK/GB18030/UTF-16 明确报错并给出转码指引

## 快速开始

作为本地依赖引入你的仓颉工程：

```toml
# 你的工程 cjpm.toml

# 方式一：本地路径依赖（开发期）
[dependencies]
  lrc4cj = { path = "../lrc4cj" }

# 方式二：中心仓依赖（发布后）
[dependencies]
  lrc4cj = "0.1.0"

# 方式三：git 依赖（直接引用 GitCode 仓库）
[dependencies]
  lrc4cj = { git = "https://gitcode.com/yuan_1992/lrc4cj.git", branch = "master" }

```

```cangjie
import lrc4cj.core.*
import lrc4cj.model.*

main() {
    let text = "[ti:示例]\n[ar:歌手]\n[00:12.46]第一行歌词\n[00:16.28]第二行歌词"
    let lyrics = LrcParser().parseText(text)
    println("歌名: ${lyrics.meta.title}")
    for (line in lyrics.lines) {
        println("${formatLrcTime(line.start)}  ${line.text}")
    }
    // 当前播放到 13s 时应高亮第几行
    match (lyrics.indexAt(13000)) {
        case Some(i) => println("当前行: ${i}")
        case None    => println("尚未开始")
    }
}
```

### 中心仓配置（发布到仓颉中心仓）

> 官方文档：[制品包发布](https://pkgdocs.cangjie-lang.cn/docs/zh/1.0.0/central-repo/source_zh_cn/client/upload.html) ｜ [客户端配置](https://pkgdocs.cangjie-lang.cn/docs/zh/1.0.0/central-repo/source_zh_cn/client/config.html)

**1. 配置 `cangjie-repo.toml`（客户端认证）**

在 `~/.cjpm/cangjie-repo.toml`（Windows: `%USERPROFILE%\.cjpm\`）或项目根目录创建：

```toml
[repository.cache]
  path = ""                          # 本地缓存路径；留空则默认 ~/.cjpm

[repository.home]
  registry = "https://pkg.cangjie-lang.cn/registry"   # 中心仓地址（固定）
  token = "你的个人token"                              # 在中心仓网站获取
```

**2. 打包与发布**

```bash
cjpm bundle     # 编译检查 + 静态检查 + 测试 + 生成制品包（target/lrc4cj-0.1.0.cjp）
cjpm publish    # 发布到中心仓
```

### Git 配置（GitCode 仓库）

```bash
# 用户信息（首次配置）
git config --global user.name "yuan_1992"
git config --global user.email "你的邮箱"

# 关联远程仓库
git remote add origin https://gitcode.com/yuan_1992/lrc4cj.git

# 推送
git push -u origin master
```

Windows 凭据存储（免重复输入密码）：

```bash
git config --global credential.helper manager   # Git Credential Manager
```

## 支持的格式矩阵

| 格式 | 解析 | 序列化 | 备注 |
|---|---|---|---|
| LRC（行级） | ✅ | ✅ | 多标签并列展开为多行 |
| 增强 LRC（逐字） | ✅ | ✅ | `<mm:ss.xx>字` 标记 |
| SRT | ✅ | ✅ | 序号缺失/不连续容错；结束时间在解析侧丢弃，序列化时估算 |
| plain 文本 | ✅ | — | `LrcParser().parsePlain(text)`，时间轴置 0 |

## 编码支持

| 编码 | 支持 | 说明 |
|---|---|---|
| UTF-8（无 BOM） | ✅ | 默认 |
| UTF-8（带 BOM） | ✅ | 自动剥离 |
| UTF-16LE / UTF-16BE | ❌ | 检测到 BOM 即报 `EncodingError`，请先转码 |
| GBK / GB18030 | ❌ | UTF-8 校验失败即报 `EncodingError`；可引入 `charset4cj` 扩展（需在中心仓确认包名与 API） |

## API 概览

| 包 | 关键导出 |
|---|---|
| `lrc4cj.model` | `LyricWord` `LyricLine` `LyricMeta` `Lyrics` `ParseError` `LrcException` |
| `lrc4cj.encoding` | `BomKind` `detectBom` `decodeText` |
| `lrc4cj.core` | `parseTimestamp` `parseSrtTime` `formatLrcTime` `formatSrtTime` `detectFormat` `LyricFormat` `LrcParser` `SrtParser` `serializeLrc` `serializeSrt` `lrcToSrt` `srtToLrc` `DocumentParser` |
| `lrc4cj.sync` | `locateIndex` |

> 完整 API 签名与使用示例见 [docs/API.md](docs/API.md)。

## 时间解析的厘秒/毫秒陷阱

`[00:12.46]` 的 `.46` 是**厘秒**（460ms），`[00:12.460]` 的 `.460` 才是毫秒。本库对小数位做归一化：2 位 ×10、3 位 ×1、1 位 ×100。这是 LRC 解析最经典的 bug，已被单元测试锁定。

## offset 语义

- 解析时自动应用 `[offset:N]`（毫秒，可为负），所有时间戳 `+= offset`，负值截断为 0。
- `Lyrics.meta.offset` 保留原始 offset 值供校准。
- `Lyrics.applyOffset(deltaMs)` 返回对当前行再平移 `deltaMs` 的新列表（不修改原 `lines`，负值截断 0）。

## 项目结构

```
lrc4cj/                              # 动态库项目根目录
├── cjpm.toml                        # output-type = "dynamic" + 制品包元数据
├── LICENSE                          # MulanPSL-2.0
├── README.md                        # 项目说明
├── docs/                            # 文档
│   ├── API.md                       #   完整 API 参考 + 使用示例
│   └── BUILD.md                     #   构建运行指南 + FAQ
├── src/
│   ├── lib.cj                       # 根包占位（package lrc4cj）
│   ├── model/                       # 数据模型与错误定义
│   │   ├── types.cj                 #   LyricWord / LyricLine / LyricMeta / Lyrics
│   │   └── errors.cj                #   ParseError / LrcException
│   ├── encoding/                    # BOM 探测 + UTF-8 校验
│   │   └── encoding.cj              #   detectBom / decodeText
│   ├── core/                        # 时间解析 / 格式探测 / LRC / SRT 解析与序列化
│   │   ├── timestamp.cj             #   parseTimestamp / parseSrtTime / formatLrcTime / formatSrtTime
│   │   ├── detect.cj                #   detectFormat / LyricFormat / DocumentParser
│   │   ├── parser_lrc.cj            #   LrcParser
│   │   ├── parser_srt.cj            #   SrtParser
│   │   └── serializer.cj            #   serializeLrc / serializeSrt / lrcToSrt / srtToLrc
│   ├── sync/                        # 二分查找定位器
│   │   └── locator.cj               #   locateIndex
│   └── test/                        # 单元测试（package lrc4cj.test，扁平结构）
│       ├── helpers.cj               #   测试公共工具（定位 testcase 目录）
│       ├── timestamp_test.cj        #   时间解析测试（10 例）
│       ├── parser_lrc_test.cj       #   LRC 解析测试（15 例）
│       ├── parser_srt_test.cj       #   SRT 解析测试（10 例）
│       └── locator_test.cj          #   定位器测试（6 例）
├── testcase/                        # 测试素材（27 个样本文件 + README.md）
└── examples/                        # 示例 workspace（api 示例 + cli 程序）
    ├── cjpm.toml                    # [workspace] members = ["api", "cli"]
    ├── api/                         # API 使用示例集（9 个示例）
    │   ├── cjpm.toml                # executable，依赖 lrc4cj
    │   └── src/
    │       ├── main.cj              # 入口分发（按编号/名称选择示例）
    │       ├── basic_parse.cj       # 示例 1：基本解析
    │       ├── play_locate.cj       # 示例 2：播放定位
    │       ├── convert.cj           # 示例 3：LRC↔SRT 互转
    │       ├── enhanced.cj          # 示例 4：增强 LRC
    │       ├── plain.cj             # 示例 5：plain 模式
    │       ├── error_handle.cj      # 示例 6：错误处理
    │       ├── offset.cj            # 示例 7：offset 校准
    │       ├── encoding.cj          # 示例 8：编码探测
    │       └── detect.cj            # 示例 9：格式探测
    └── cli/                         # CLI 演示程序
        ├── cjpm.toml                # executable，依赖 lrc4cj
        └── src/
            └── main.cj              # CLI 入口（含 --play --speed 播放模拟）
```

## 构建 / 测试 / 运行

> 详细指南见 [docs/BUILD.md](docs/BUILD.md)。

```bash
# 1. 构建动态库
cjpm build                       # 在 lrc4cj/ 下，生成 target/release/*.dll

# 2. 运行单元测试（41 例）
cjpm test                        # 在 lrc4cj/ 下

# 3. 构建并运行 CLI（在 examples/cli/ 下）
cjpm build                       # 链接 lrc4cj 动态库
cjpm run --run-args "../../testcase/sample.lrc"               # 打印时间轴
cjpm run --run-args "../../testcase/sample.lrc --play"        # 播放模拟（1x 实时）
cjpm run --run-args "../../testcase/sample.lrc --play --speed 10"  # 10x 加速播放
cjpm run --run-args "../../testcase/sample.lrc --srt"         # 转 SRT
cjpm run --run-args "../../testcase/sample.srt --lrc"         # 转 LRC

# 4. 构建并运行 API 示例（在 examples/api/ 下）
cjpm build
cjpm run --run-args "1"          # 示例 1：基本解析
cjpm run --run-args "2"          # 示例 2：播放定位
cjpm run --run-args "3"          # 示例 3：LRC↔SRT 互转
# ... 或用名称：basic / play / convert / enhanced / plain / error / offset / encoding / detect
```

## CLI 用法

```
用法: lrc4cjcli <文件路径> [选项]
      lrc4cjcli --path-env <环境变量名> [选项]
  默认:         打印时间轴（一次性列出所有行）
  --play:       播放模拟（按时间推进，逐行高亮显示当前歌词）
  --speed N:    播放加速比，默认 1（实时播放），N=10 为 10x 加速
  --srt/-s:     输出 SRT 格式
  --lrc/-l:     输出 LRC 格式
  --plain/-p:   按纯文本解析（无时间轴）
  --path-env:   从环境变量读取文件路径（Windows 中文路径 workaround）
```

## Windows 中文路径注意事项

> 仓颉 SDK 1.1.0 在 Windows 上，命令行参数（`argv`）使用系统 ANSI 代码页（GBK/CP936）编码，
> 而 SDK 内部按 UTF-8 解析字符串。当文件路径包含中文字符时，GBK 字节序列不是合法 UTF-8，
> 会导致 `IllegalArgumentException: Invalid utf8 byte sequence`。
>
> **注意**：`chcp 65001` 不能解决此问题——它只改变控制台代码页，不改变 CRT `argv` 的编码方式。
> 库层面 `Path` / `File.readFrom` 对中文路径完全正常，问题仅出在命令行参数传递。

**Workaround：使用 `--path-env` 从环境变量读取路径**

环境变量在 Windows 上通过宽字符 API（`GetEnvironmentVariableW`）传递，仓颉 SDK 能正确获取 UTF-8 路径：

```bash
# PowerShell
$env:LRC4CJ_FILE = "C:\音乐\海底（Live）-凤凰传奇.lrc"
cjpm run --run-args "--path-env LRC4CJ_FILE"

# CMD
set LRC4CJ_FILE=C:\音乐\海底（Live）-凤凰传奇.lrc
cjpm run --run-args "--path-env LRC4CJ_FILE"
```

**替代方案：启用 Windows 系统级 UTF-8 支持**

Windows 10 1903+ 支持将系统 ANSI 代码页设为 UTF-8：

> 设置 → 时间和语言 → 语言和区域 → 管理语言设置 → 更改系统区域设置 →
> 勾选 **"Beta 版：使用 Unicode UTF-8 提供全球语言支持"** → 重启

启用后所有程序的 `argv` 均为 UTF-8 编码，可直接传中文路径，无需 `--path-env`。

## 许可证

MulanPSL-2.0（见 [LICENSE](LICENSE) 全文，协议规范见 https://license.coscl.org.cn/MulanPSL2/）。

## 仓颉版本基线

Cangjie SDK 1.1.0 LTS（本机已验证一致）。
