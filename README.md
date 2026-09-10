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
[dependencies]
  lrc4cj = { path = "../lrc4cj" }   # 或发布到中心仓后用 lrc4cj = "0.1.0"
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
lrc4cj/                          # 动态库项目
├── cjpm.toml                    # output-type = "dynamic"
├── src/
│   ├── lib.cj                   # 根包占位（package lrc4cj）
│   ├── main.cj.bak              # 原 CLI 入口（备份；恢复 executable 时启用）
│   ├── model/                   # 数据模型与错误定义
│   │   ├── types.cj             #   LyricWord / LyricLine / LyricMeta / Lyrics
│   │   └── errors.cj            #   ParseError / LrcException
│   ├── encoding/                # BOM 探测 + UTF-8 校验（可复用子包）
│   │   └── encoding.cj          #   detectBom / decodeText
│   ├── core/                    # 时间解析 / 格式探测 / LRC / SRT 解析与序列化
│   │   ├── timestamp.cj         #   parseTimestamp / parseSrtTime / formatLrcTime / formatSrtTime
│   │   ├── detect.cj            #   detectFormat / LyricFormat / DocumentParser
│   │   ├── parser_lrc.cj        #   LrcParser
│   │   ├── parser_srt.cj        #   SrtParser
│   │   └── serializer.cj        #   serializeLrc / serializeSrt / lrcToSrt / srtToLrc
│   ├── sync/                    # 二分查找定位器
│   │   └── locator.cj           #   locateIndex
│   └── test/                    # 单元测试（package lrc4cj.test，扁平结构）
│       ├── helpers.cj           #   测试公共工具（定位 testcase 目录）
│       ├── timestamp_test.cj    #   时间解析测试（10 例）
│       ├── parser_lrc_test.cj   #   LRC 解析测试（15 例）
│       ├── parser_srt_test.cj   #   SRT 解析测试（10 例）
│       └── locator_test.cj      #   定位器测试（6 例）
└── testcase/                    # 测试素材（28 个样本文件）

examples/                        # 示例 workspace（api 示例 + cli 程序）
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
        └── main.cj              # CLI 入口（package lrc4cjcli）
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
用法: lrc4cjcli <文件路径> [--srt|--lrc] [--plain] [--play] [--speed N] [--help]
  默认:         打印时间轴（一次性列出所有行）
  --play:       播放模拟（按时间推进，逐行高亮显示当前歌词）
  --speed N:    播放加速比，默认 1（实时播放），N=10 为 10x 加速
  --srt/-s:     输出 SRT 格式
  --lrc/-l:     输出 LRC 格式
  --plain/-p:   按纯文本解析（无时间轴）
```

## 配置方法

### 一、中心仓配置（发布到仓颉中心仓）

> 官方文档：[制品包发布](https://pkgdocs.cangjie-lang.cn/docs/zh/1.0.0/central-repo/source_zh_cn/client/upload.html) ｜ [客户端配置](https://pkgdocs.cangjie-lang.cn/docs/zh/1.0.0/central-repo/source_zh_cn/client/config.html)

发布到仓颉中心仓（`pkg.cangjie-lang.cn`）需要完成以下三步配置：

#### 1. 配置 `cangjie-repo.toml`（客户端认证）

在以下任一位置创建 `cangjie-repo.toml`（cjpm 按顺序搜索）：

| 搜索顺序 | 位置 | 说明 |
|---|---|---|
| 1 | 项目根目录（与 `cjpm.toml` 同级） | 仅当前项目生效 |
| 2 | `~/.cjpm/cangjie-repo.toml`（Windows: `%USERPROFILE%\.cjpm\`） | 当前用户全局生效 |
| 3 | SDK `tools/config/cangjie-repo.toml` | SDK 默认配置（兜底） |

配置内容：

```toml
[repository.cache]
  path = ""                          # 本地缓存路径；留空则默认 ~/.cjpm（Windows: %USERPROFILE%\.cjpm）

[repository.home]
  registry = "https://pkg.cangjie-lang.cn/registry"   # 中心仓地址（固定）
  token = "你的个人token"                              # 在中心仓网站获取
```

> **token 获取**：登录 [仓颉中心仓](https://pkg.cangjie-lang.cn) → 个人设置 → 生成个人访问令牌（Personal Access Token）。

#### 2. 配置 `cjpm.toml` 制品包字段

本项目的 `cjpm.toml` 已配置制品包元数据字段：

```toml
[package]
  cjc-version = "1.1.0"
  name = "lrc4cj"
  version = "0.1.0"
  description = "LRC/SRT 歌词与字幕解析库（仓颉语言）"
  output-type = "dynamic"

  # —— 制品包元数据 ——
  authors = ["yuan_1992"]                                          # 作者 ID 列表
  repository = "https://gitcode.com/yuan_1992/lrc4cj"              # 制品代码仓 URL
  license = ["MulanPSL-2.0"]                                       # SPDX 协议标识
  tag = ["lrc", "srt", "lyrics", "subtitle", "parser"]            # 制品标签
  include = ["src", "testcase", "docs", "examples", "LICENSE", "lrc4cj-设计方案.md"]
  exclude = ["*.bak", "*.cjo", "*.dll", "*.so", "*.dylib"]
```

各字段说明：

| 字段 | 必填 | 说明 |
|---|---|---|
| `cjc-version` | 是 | 仓颉 SDK 最低版本号 |
| `name` | 是 | 模块名，与根包名一致 |
| `version` | 是 | 模块版本号 |
| `output-type` | 是 | 编译产物类型：`static` / `dynamic` / `executable` |
| `description` | 是（打包时） | 描述信息 |
| `organization` | 否 | 组织名，为空则为无组织模块 |
| `authors` | 否 | 作者 ID 列表 |
| `repository` | 否 | 制品代码仓 URL |
| `homepage` | 否 | 制品主页 URL |
| `documentation` | 否 | 制品文档页 URL |
| `tag` | 否 | 制品标签 |
| `category` | 否 | 官方制品分类 |
| `license` | 否 | SPDX 协议列表 |
| `include` | 否 | 打包范围（gitignore 格式匹配规则） |
| `exclude` | 否 | 打包排除范围 |

#### 3. 打包与发布

```bash
# 1. 打包（编译检查 + 静态检查 + 测试 + 生成制品包）
cjpm bundle
# 产物：target/lrc4cj-0.1.0.cjp（tar.gz 格式源码包）+ target/meta-data.json

# 跳过测试和静态检查（不推荐）：
# cjpm bundle --skip-test --skip-lint

# 2. 发布到中心仓
cjpm publish
# cjpm 会自动检查 .cjp 和 meta-data.json 是否存在且匹配，不存在则重新 bundle
```

**发布成功条件**：
1. `cangjie-repo.toml` 中已配置有效 token
2. 制品包唯一（组织名 + 制品名 + 版本号不重复）
3. 若隶属组织，token 对应用户须为组织成员
4. 通过中心仓安全扫描

---

### 二、Git 配置（GitCode 仓库）

> 本项目托管于 [GitCode](https://gitcode.com/yuan_1992/lrc4cj.git)。

#### 1. 用户信息配置

```bash
# 全局配置（对所有仓库生效）
git config --global user.name "yuan_1992"
git config --global user.email "你的邮箱"

# 或仅对当前仓库配置
git config user.name "yuan_1992"
git config user.email "你的邮箱"
```

#### 2. 初始化仓库并关联远程

```bash
# 初始化本地仓库（首次）
git init

# 关联 GitCode 远程仓库
git remote add origin https://gitcode.com/yuan_1992/lrc4cj.git

# 验证远程配置
git remote -v
```

#### 3. 推送与拉取

```bash
# 首次推送（建立跟踪关系）
git push -u origin master

# 后续推送
git push

# 拉取远程更新
git pull
```

#### 4. HTTPS 认证

GitCode HTTPS 推送时需要认证，有两种方式：

**方式 A：用户名 + 密码 / Token（交互式）**

首次 `git push` 时 Git 会提示输入用户名和密码，可直接使用 GitCode 账号密码或个人访问令牌。

**方式 B：凭据存储（免重复输入）**

```bash
# Windows：使用 Git Credential Manager（通常随 Git for Windows 安装，默认启用）
git config --global credential.helper manager

# 或使用 wincred
git config --global credential.helper wincred
```

#### 5. SSH 配置（可选，替代 HTTPS）

```bash
# 1. 生成 SSH 密钥（若尚未生成）
ssh-keygen -t ed25519 -C "你的邮箱"
# 密钥默认位于 ~/.ssh/id_ed25519（Windows: %USERPROFILE%\.ssh\）

# 2. 将公钥 (~/.ssh/id_ed25519.pub) 添加到 GitCode：
#    GitCode → 设置 → SSH 公钥 → 添加

# 3. 切换远程地址为 SSH
git remote set-url origin git@gitcode.com:yuan_1992/lrc4cj.git

# 4. 验证 SSH 连接
ssh -T git@gitcode.com
```

---

## 许可证

MulanPSL-2.0（见 [LICENSE](LICENSE) 全文，协议规范见 https://license.coscl.org.cn/MulanPSL2/）。

## 仓颉版本基线

Cangjie SDK 1.1.0 LTS（本机已验证一致）。
