// 库根包占位文件。
// lrc4cj 作为动态库发布，所有公共 API 位于子包：
//   lrc4cj.model    — 数据模型（Lyrics / LyricLine / LyricMeta / LyricWord / ParseError / LrcException）
//   lrc4cj.encoding — 编码探测与解码（detectBom / decodeText）
//   lrc4cj.core     — 解析器与序列化器（LrcParser / SrtParser / serializeLrc / serializeSrt / lrcToSrt / srtToLrc）
//   lrc4cj.sync     — 二分定位器（locateIndex）
//   lrc4cj.id3      — MP3 ID3v2 内嵌歌词读取（parseId3Lyrics / parseId3LyricsBytes）
//   lrc4cj.plugin   — 解析器/序列化器注册表（ParserRegistry / SerializerRegistry）
//   lrc4cj.async    — 异步解析（parseAsync / parseTextAsync / parseBatchAsync）
//
// CLI 演示程序已移至 src/main.cj.bak（executable 形态时恢复使用）。
package lrc4cj
