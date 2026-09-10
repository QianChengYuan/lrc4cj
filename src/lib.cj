// 库根包占位文件。
// lrc4cj 作为动态库发布，所有公共 API 位于子包：
//   lrc4cj.model    — 数据模型（Lyrics / LyricLine / LyricMeta / LyricWord / ParseError / LrcException）
//   lrc4cj.encoding — 编码探测与解码（detectBom / decodeText）
//   lrc4cj.core     — 解析器与序列化器（LrcParser / SrtParser / serializeLrc / serializeSrt / lrcToSrt / srtToLrc）
//   lrc4cj.sync     — 二分定位器（locateIndex）
//
// CLI 演示程序已移至 src/main.cj.bak（executable 形态时恢复使用）。
package lrc4cj
