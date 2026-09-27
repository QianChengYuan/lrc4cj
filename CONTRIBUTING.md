# 贡献指南

感谢对 lrc4cj 的关注！本文档说明如何参与项目开发。

## 开发环境

- **仓颉 SDK**：1.1.0 LTS（cjnative）
- **构建工具**：cjpm（随 SDK 提供）
- **平台**：Windows / Linux（macOS 待仓颉支持成熟）
- **依赖**：charset4cj（中心仓自动拉取，无需手动安装）

## 快速上手

```bash
# 克隆仓库
git clone https://gitcode.com/yuan_1992/lrc4cj.git
cd lrc4cj

# 构建
cjpm build

# 运行测试（188+ 例）
cjpm test

# 格式化（可选）
cjfmt -d src/ -c cangjie-format.toml
```

## 项目结构

```
src/
├── model/     数据模型、错误、编辑器、Builder、逐字定位、同步器、双语配对
├── encoding/  BOM 探测、UTF-8/GBK 解码
├── core/      解析器（LRC/SRT/WebVTT/ASS）、序列化器、导出器、流式解析
├── sync/      二分查找定位器
└── test/      单元测试（扁平结构，包名 lrc4cj.test）
```

## 代码规范

### 语言与风格

- 源文件使用 `.cj` 扩展名
- `main` 作为程序入口时不加 `func` 修饰符
- 不可变优先：优先用 `let`，必要时再用 `var`
- 空值使用 `Option<T>`，优先用 `match` 或 `if-let` 安全解包
- 字符串插值用 `"${x}"`

### 命名约定

| 类别 | 规则 | 示例 |
|------|------|------|
| 类型/struct/class/enum/interface | 大驼峰 | `Lyrics`, `LyricLine` |
| 函数/变量 | 小驼峰 | `parseText`, `bestTitle` |
| 常量 | 全大写下划线 | `DEFAULT_LAST_DURATION_MS` |
| 包名 | 小写点分层 | `lrc4cj.model` |

### 其他

- 缩进 4 空格
- 控制流复杂时用 `match`
- `try-catch` 不吞错
- 注释使用简体中文

## 提交规范

使用 [Conventional Commits](https://www.conventionalcommits.org/) 格式：

```
<type>(<scope>): <subject>

<body>
```

### type 列表

| type | 说明 |
|------|------|
| `feat` | 新功能 |
| `fix` | 修复缺陷 |
| `docs` | 文档变更 |
| `refactor` | 重构（不改功能） |
| `test` | 测试相关 |
| `chore` | 构建/工具/依赖等杂项 |

### 示例

```
feat(core): 新增 ASS/SSA 解析器

- AssParser 类，支持 [Events] 区段 Dialogue 行解析
- LyricFormat.Ass 枚举成员
- parseAssTime 时间解析（H:MM:SS.cc → 毫秒）
- 10 个测试用例
```

## PR 流程

1. **Fork** 仓库并创建分支：`git checkout -b feat/your-feature`
2. **编码**：遵循上述代码规范
3. **测试**：确保 `cjpm test` 全部通过
4. **格式化**（可选）：`cjfmt -d src/ -c cangjie-format.toml`
5. **提交**：遵循 Conventional Commits 格式
6. **推送** 并创建 Pull Request

### PR 要求

- [ ] 单元测试通过（`cjpm test`）
- [ ] 新功能附带测试用例
- [ ] 文档更新（API.md / README.md / CHANGELOG.md）
- [ ] 提交信息符合 Conventional Commits

## Issue 标签

| 标签 | 说明 |
|------|------|
| `good first issue` | 适合新贡献者的入门任务 |
| `help wanted` | 需要社区帮助 |
| `P0` / `P1` / `P2` | 优先级（见 [ROADMAP](docs/lrc4cj-ROADMAP.md)） |

## 版本策略

- **0.x 阶段**：minor 版本号允许包含 breaking change
- 每个版本提供 CHANGELOG，breaking change 单独列出并附迁移说明
- README 显著位置标注 `⚠️ 0.x 阶段 minor 版本可能包含 breaking change`

## 许可证

贡献的代码将遵循 [MulanPSL-2.0](LICENSE) 许可证。