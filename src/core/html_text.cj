// SMI / TTML 共用的标记文本工具。
// 两者都是 XML/HTML 系标记语言，正文中的 <br> 与实体结构一致，集中处理避免重复实现。
package lrc4cj.core

import std.regex.*
import std.unicode.*

// <br> / <br/> / <BR> 统一换行；其余标签剥离；实体还原。
// 不做样式渲染，与 SRT/ASS 的「样式标签原样保留」策略不同：
// SMI/TTML 的样式信息在 <STYLE>/<styling> 区段，行内标签只是结构标记。
func stripMarkup(raw: String): String {
    let br = Regex(#"<[Bb][Rr]\s*/?>"#)
    let tags = Regex(#"<[^>]*>"#)
    let withoutBr = br.replaceAll(raw, "\n")
    return unescapeEntities(tags.replaceAll(withoutBr, ""))
}

// 还原常见实体。&amp; 最后处理，避免 &amp;lt; 被二次还原成 '<'。
func unescapeEntities(text: String): String {
    return text.replace("&nbsp;", " ")
        .replace("&quot;", "\"")
        .replace("&apos;", "'")
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&amp;", "&")
}

// 从标签文本中读取属性值（大小写不敏感）。
// name 仅接受 ASCII 标识符，由调用方保证；返回值保留原始大小写。
func attributeValue(tag: String, name: String): ?String {
    let pattern = name.toLower() + #"\s*=\s*["']?([^"'\s>]+)["']?"#
    match (Regex(pattern).find(tag.toLower(), group: true)) {
        case Some(md) => Some(md.matchString(1))
        case None => None
    }
}
